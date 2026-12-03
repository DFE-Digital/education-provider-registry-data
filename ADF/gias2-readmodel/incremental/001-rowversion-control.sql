-- Create incremental run tracking and bookmarks so only verified loads advance the saved source position.
BEGIN;
DO $$ BEGIN
    IF current_database() <> COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'GIAS2TestdB') THEN
        RAISE EXCEPTION 'Connected to %, expected %', current_database(),
            COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'GIAS2TestdB');
    END IF;
END $$;

CREATE TABLE IF NOT EXISTS etl.bau_incremental_cursor (
    source_name text PRIMARY KEY,
    next_rowversion bytea NOT NULL DEFAULT decode('0000000000000000','hex')
        CHECK (octet_length(next_rowversion)=8),
    reference_fingerprint text,
    mapping_version text,
    reference_batch_id text,
    last_run_id uuid,
    completed_at timestamptz
);

CREATE TABLE IF NOT EXISTS etl.bau_incremental_run (
    run_id uuid PRIMARY KEY,
    source_name text NOT NULL REFERENCES etl.bau_incremental_cursor,
    expected_cursor bytea NOT NULL CHECK (octet_length(expected_cursor)=8),
    lower_inclusive bytea NOT NULL CHECK (octet_length(lower_inclusive)=8),
    upper_exclusive bytea NOT NULL CHECK (octet_length(upper_exclusive)=8),
    force_full boolean NOT NULL,
    reference_fingerprint text NOT NULL,
    mapping_version text NOT NULL,
    reference_batch_id text NOT NULL,
    status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','complete','failed')),
    copied_rows integer CHECK (copied_rows>=0),
    started_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    finished_at timestamptz,
    error_message text,
    CHECK (lower_inclusive<=upper_exclusive AND expected_cursor<=upper_exclusive)
);
CREATE UNIQUE INDEX IF NOT EXISTS one_open_bau_incremental_run
    ON etl.bau_incremental_run(source_name) WHERE status='open';

CREATE OR REPLACE FUNCTION etl.begin_bau_incremental_run(
    p_run_id uuid, p_source_name text, p_upper_hex text,
    p_reference_fingerprint text, p_mapping_version text
) RETURNS TABLE (
    run_id uuid, lower_inclusive text, upper_exclusive text,
    force_full boolean, reference_batch_id text
)
LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE
    cursor_state etl.bau_incremental_cursor%ROWTYPE;
    saved etl.bau_incremental_run%ROWTYPE;
    upper_bound bytea;
    full_refresh boolean;
BEGIN
    IF p_run_id IS NULL OR nullif(btrim(p_source_name),'') IS NULL
       OR p_upper_hex IS NULL OR p_upper_hex !~ '^0x[0-9A-Fa-f]{16}$'
       OR p_reference_fingerprint IS NULL OR p_reference_fingerprint !~ '^[0-9A-Fa-f]{64}$'
       OR nullif(btrim(p_mapping_version),'') IS NULL THEN
        RAISE EXCEPTION 'Invalid source, run, rowversion, reference fingerprint or mapping version';
    END IF;
    PERFORM etl.assert_bau_load_lock(p_run_id, 'incremental');
    upper_bound=decode(substr(p_upper_hex,3),'hex');
    INSERT INTO etl.bau_incremental_cursor(source_name) VALUES (p_source_name)
    ON CONFLICT DO NOTHING;
    SELECT * INTO STRICT cursor_state FROM etl.bau_incremental_cursor c
    WHERE c.source_name=p_source_name FOR UPDATE;
    SELECT * INTO saved FROM etl.bau_incremental_run r WHERE r.run_id=p_run_id;
    IF FOUND THEN
        IF saved.source_name<>p_source_name OR saved.upper_exclusive<>upper_bound
           OR saved.reference_fingerprint<>lower(p_reference_fingerprint)
           OR saved.mapping_version<>p_mapping_version OR saved.status='failed' THEN
            RAISE EXCEPTION 'Run already exists with different inputs or has failed; use a new run ID';
        END IF;
    ELSE
        IF upper_bound<cursor_state.next_rowversion THEN
            RAISE EXCEPTION 'Source rowversion regressed; investigate restore or source replacement before rebasing';
        END IF;
        IF EXISTS(SELECT FROM etl.bau_incremental_run r WHERE r.source_name=p_source_name AND r.status='open') THEN
            RAISE EXCEPTION 'An incremental run is already open; complete or explicitly fail it first';
        END IF;
        full_refresh=cursor_state.last_run_id IS NULL
            OR cursor_state.reference_fingerprint IS DISTINCT FROM lower(p_reference_fingerprint)
            OR cursor_state.mapping_version IS DISTINCT FROM p_mapping_version;
        INSERT INTO etl.bau_incremental_run(
            run_id,source_name,expected_cursor,lower_inclusive,upper_exclusive,force_full,
            reference_fingerprint,mapping_version,reference_batch_id
        ) VALUES (
            p_run_id,p_source_name,cursor_state.next_rowversion,
            CASE WHEN full_refresh THEN decode('0000000000000000','hex') ELSE cursor_state.next_rowversion END,
            upper_bound,full_refresh,lower(p_reference_fingerprint),p_mapping_version,
            CASE WHEN full_refresh THEN p_run_id::text ELSE cursor_state.reference_batch_id END
        ) RETURNING * INTO saved;
    END IF;
    RETURN QUERY SELECT saved.run_id,'0x'||encode(saved.lower_inclusive,'hex'),
        '0x'||encode(saved.upper_exclusive,'hex'),saved.force_full,saved.reference_batch_id;
END $$;

CREATE OR REPLACE FUNCTION etl.complete_bau_incremental_run(
    p_run_id uuid, p_copied_rows integer, p_reference_rows integer, p_read_model_verified boolean
) RETURNS text
LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE
    saved etl.bau_incremental_run%ROWTYPE;
    cursor_state etl.bau_incremental_cursor%ROWTYPE;
    staged integer;
    references_staged integer;
BEGIN
    SELECT * INTO STRICT saved FROM etl.bau_incremental_run r WHERE r.run_id=p_run_id;
    IF saved.status='complete' THEN RETURN 'already_complete'; END IF;
    PERFORM etl.assert_bau_load_lock(p_run_id, 'incremental');
    SELECT * INTO STRICT cursor_state FROM etl.bau_incremental_cursor c
    WHERE c.source_name=saved.source_name FOR UPDATE;
    SELECT * INTO STRICT saved FROM etl.bau_incremental_run r WHERE r.run_id=p_run_id FOR UPDATE;
    IF saved.status='complete' THEN RETURN 'already_complete'; END IF;
    IF saved.status<>'open' OR cursor_state.next_rowversion<>saved.expected_cursor THEN
        RAISE EXCEPTION 'Run is failed or its saved position is stale';
    END IF;
    IF p_read_model_verified IS DISTINCT FROM true OR NOT EXISTS(
        SELECT FROM replication.checkpoint WHERE run_id=p_run_id
    ) THEN
        RAISE EXCEPTION 'ADF must confirm the replicated checkpoint and read-model validation before completion';
    END IF;
    IF NOT EXISTS(SELECT FROM etl.bau_inventory_run i WHERE i.run_id=p_run_id AND i.source_name=saved.source_name) THEN
        RAISE EXCEPTION 'Source inventory has not been reconciled';
    END IF;
    SELECT count(*) INTO staged FROM etl.establishment_snapshot_stage s WHERE s.batch_id=p_run_id::text;
    SELECT count(*) INTO references_staged FROM etl.establishment_reference_stage s
    WHERE s.batch_id=saved.reference_batch_id;
    IF p_copied_rows IS NULL OR p_copied_rows<0 OR staged<>p_copied_rows
       OR p_reference_rows IS NULL OR p_reference_rows<=0 OR references_staged<>p_reference_rows THEN
        RAISE EXCEPTION 'Staged rows or reference cache do not match the recorded copy';
    END IF;
    IF saved.force_full AND staged=0 THEN
        RAISE EXCEPTION 'An empty initial or reference-refresh load cannot establish a baseline';
    END IF;
    IF staged>0 AND NOT EXISTS(
        SELECT FROM etl.establishment_snapshot_run_summary s
        WHERE s.batch_id=p_run_id::text AND s.verification_run_id=p_run_id::text
          AND s.staged_rows=staged AND s.validation_passed
    ) THEN
        RAISE EXCEPTION 'Primary batch has not passed value verification';
    END IF;
    IF saved.force_full AND NOT EXISTS(SELECT FROM etl.establishment_snapshot_run_summary s
        WHERE s.batch_id=p_run_id::text AND s.verification_run_id=p_run_id::text AND s.accepted_rows>0) THEN
        RAISE EXCEPTION 'A full baseline requires at least one accepted establishment';
    END IF;
    UPDATE etl.bau_incremental_run SET status='complete',copied_rows=staged,
        finished_at=clock_timestamp() WHERE run_id=p_run_id;
    UPDATE etl.bau_incremental_cursor SET next_rowversion=saved.upper_exclusive,
        reference_fingerprint=saved.reference_fingerprint,mapping_version=saved.mapping_version,
        reference_batch_id=saved.reference_batch_id,last_run_id=p_run_id,completed_at=clock_timestamp()
    WHERE source_name=saved.source_name;
    PERFORM etl.release_bau_load_lock(p_run_id);
    RETURN 'complete';
END $$;

CREATE OR REPLACE FUNCTION etl.fail_bau_incremental_run(p_run_id uuid, p_message text)
RETURNS void
LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN
    PERFORM pg_advisory_xact_lock(hashtextextended('establishment-snapshot', 0));
    UPDATE etl.bau_incremental_run SET status='failed',finished_at=clock_timestamp(),
        error_message=left(p_message,1000) WHERE run_id=p_run_id AND status='open';
    PERFORM etl.release_bau_load_lock(p_run_id);
END $$;
COMMIT;
