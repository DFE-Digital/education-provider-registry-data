-- Create ADF staging and batch functions to track, validate and apply tactical read-model loads.
BEGIN;

CREATE TABLE IF NOT EXISTS etl.adf_establishment_stage (
    batch_id text NOT NULL,
    row_number integer NOT NULL CHECK (row_number > 0),
    payload text NOT NULL,
    PRIMARY KEY (batch_id, row_number)
);

CREATE OR REPLACE FUNCTION etl.assert_tactical_target()
RETURNS void LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
    IF to_regclass('projection.settings') IS NOT NULL
       OR to_regclass('replication.checkpoint') IS NOT NULL
       OR EXISTS(SELECT FROM pg_subscription WHERE subdbid=(SELECT oid FROM pg_database WHERE datname=current_database())) THEN
        RAISE EXCEPTION 'Tactical loads cannot write to an E2E subscriber or projection database';
    END IF;
END $$;

CREATE OR REPLACE FUNCTION etl.start_adf_run(p_batch_id text)
RETURNS TABLE(run_id text, status text)
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
    PERFORM etl.assert_tactical_target();
    INSERT INTO etl.load_run(run_id, status)
    VALUES (p_batch_id::uuid, 'extracting')
    ON CONFLICT DO NOTHING;

    RETURN QUERY SELECT r.run_id::text, r.status
    FROM etl.load_run r WHERE r.run_id = p_batch_id::uuid;
END;
$$;

CREATE OR REPLACE FUNCTION etl.apply_adf_establishment_batch(
    p_batch_id text, p_expected_rows integer, p_copied_rows integer
)
RETURNS TABLE (
    run_id text, status text, staged_rows integer, accepted_rows integer, rejected_rows integer,
    inserted_rows integer, updated_rows integer, unchanged_rows integer,
    search_inserted_rows integer, search_updated_rows integer, search_unchanged_rows integer,
    validation_passed_flag integer
)
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE
    actual_rows integer;
    result record;
BEGIN
    PERFORM etl.assert_tactical_target();
    IF p_expected_rows IS NULL OR p_expected_rows <= 0
       OR p_copied_rows IS DISTINCT FROM p_expected_rows THEN
        RAISE EXCEPTION 'Source and copied counts must match and be positive';
    END IF;

    PERFORM pg_advisory_xact_lock(hashtextextended('read-model-establishment-load', 0));
    LOCK TABLE etl.adf_establishment_stage IN SHARE MODE;
    SELECT count(*)::integer INTO actual_rows
    FROM etl.adf_establishment_stage s WHERE s.batch_id = p_batch_id;

    IF actual_rows <> p_expected_rows THEN
        RAISE EXCEPTION 'ADF staged % rows, expected %', actual_rows, p_expected_rows;
    END IF;
    IF EXISTS (
        SELECT 1 FROM etl.adf_establishment_stage s
        WHERE s.batch_id = p_batch_id AND jsonb_typeof(s.payload::jsonb) <> 'object'
    ) THEN
        RAISE EXCEPTION 'Every staged payload must be a JSON object';
    END IF;

    DELETE FROM etl.establishment_stage s WHERE s.run_id = p_batch_id::uuid;
    INSERT INTO etl.establishment_stage(run_id, row_number, payload)
    SELECT p_batch_id::uuid, s.row_number, s.payload::jsonb
    FROM etl.adf_establishment_stage s WHERE s.batch_id = p_batch_id;

    SELECT * INTO result FROM etl.apply_establishment_batch(p_batch_id::uuid, p_expected_rows);
    IF result.validation_passed IS DISTINCT FROM true
       OR result.accepted_rows + result.rejected_rows <> p_expected_rows
       OR result.inserted_rows + result.updated_rows + result.unchanged_rows <> result.accepted_rows
       OR result.search_inserted_rows + result.search_updated_rows + result.search_unchanged_rows <> result.accepted_rows THEN
        RAISE EXCEPTION 'Read-model batch validation failed';
    END IF;

    RETURN QUERY SELECT result.run_id::text, result.status, result.staged_rows,
        result.accepted_rows, result.rejected_rows, result.inserted_rows, result.updated_rows,
        result.unchanged_rows, result.search_inserted_rows, result.search_updated_rows,
        result.search_unchanged_rows, result.validation_passed::integer;
END;
$$;

CREATE OR REPLACE FUNCTION etl.fail_adf_run(p_batch_id text, p_error text)
RETURNS TABLE(run_id text, status text)
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
    UPDATE etl.load_run r
    SET status = 'failed',
        staged_rows = (SELECT count(*) FROM etl.adf_establishment_stage s WHERE s.batch_id = p_batch_id),
        error_message = p_error,
        finished_at = clock_timestamp()
    WHERE r.run_id = p_batch_id::uuid AND r.status <> 'applied';

    RETURN QUERY SELECT r.run_id::text, r.status
    FROM etl.load_run r WHERE r.run_id = p_batch_id::uuid;
END;
$$;

COMMIT;
