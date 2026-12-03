-- Create inventory reconciliation and a quarantine register to report missing BAU establishments without deleting them.
BEGIN;
CREATE TABLE IF NOT EXISTS etl.bau_inventory_stage (
    run_id text NOT NULL,
    urn integer NOT NULL,
    source_rows bigint NOT NULL CHECK (source_rows>0),
    PRIMARY KEY(run_id,urn)
);
CREATE TABLE IF NOT EXISTS etl.bau_inventory_run (
    run_id uuid PRIMARY KEY,
    source_name text NOT NULL,
    source_rows integer NOT NULL,
    inventory_digest text NOT NULL,
    quarantined_rows integer NOT NULL,
    newly_quarantined_rows integer NOT NULL,
    restored_rows integer NOT NULL,
    checked_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE IF NOT EXISTS etl.bau_missing_establishment (
    source_name text NOT NULL,
    urn integer NOT NULL,
    establishment_id uuid NOT NULL,
    retained_establishment jsonb NOT NULL,
    status text NOT NULL CHECK(status IN ('quarantined','restored')),
    first_missing_run uuid NOT NULL,
    last_missing_run uuid NOT NULL,
    first_missing_at timestamptz NOT NULL,
    last_missing_at timestamptz NOT NULL,
    restored_run uuid,
    restored_at timestamptz,
    PRIMARY KEY(source_name,urn)
);

CREATE OR REPLACE FUNCTION etl.reconcile_bau_inventory(p_run_id uuid,p_expected_rows integer)
RETURNS SETOF etl.bau_inventory_run
LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE
    incremental_run etl.bau_incremental_run%ROWTYPE;
    saved etl.bau_inventory_run%ROWTYPE;
    staged integer;
    min_source_rows bigint;
    max_source_rows bigint;
    digest text;
    missing integer;
    master_rows integer;
    newly_missing integer;
    restored integer;
BEGIN
    PERFORM pg_advisory_xact_lock(hashtextextended('establishment-snapshot',0));
    SELECT * INTO STRICT incremental_run FROM etl.bau_incremental_run WHERE run_id=p_run_id;
    SELECT count(*),min(source_rows),max(source_rows),md5(string_agg(urn::text,',' ORDER BY urn))
    INTO staged,min_source_rows,max_source_rows,digest
    FROM etl.bau_inventory_stage WHERE run_id=p_run_id::text;
    IF p_expected_rows IS NULL OR p_expected_rows<=0 OR staged<>p_expected_rows
       OR min_source_rows<>staged OR max_source_rows<>staged THEN
        RAISE EXCEPTION 'Source inventory is empty, incomplete or has inconsistent snapshot counts';
    END IF;
    SELECT * INTO saved FROM etl.bau_inventory_run WHERE run_id=p_run_id;
    IF FOUND THEN
        IF saved.inventory_digest<>digest THEN RAISE EXCEPTION 'Reconciled inventory changed'; END IF;
        RETURN NEXT saved;
        RETURN;
    END IF;
    IF incremental_run.status<>'open' THEN RAISE EXCEPTION 'Incremental run is not open'; END IF;
    PERFORM etl.assert_bau_load_lock(p_run_id, 'incremental');
    SELECT count(*) INTO master_rows FROM establishment.establishment e
    JOIN etl.establishment_snapshot_state imported USING(urn);
    SELECT count(*) INTO missing FROM establishment.establishment e
    JOIN etl.establishment_snapshot_state imported USING(urn)
    WHERE NOT EXISTS(SELECT FROM etl.bau_inventory_stage s WHERE s.run_id=p_run_id::text AND s.urn=e.urn);
    IF missing>greatest(10,master_rows*0.05) THEN
        RAISE EXCEPTION 'More than five percent of the primary is missing from BAU; investigate the source before quarantining';
    END IF;
    SELECT count(*) INTO newly_missing FROM establishment.establishment e
    JOIN etl.establishment_snapshot_state imported USING(urn)
    WHERE NOT EXISTS(SELECT FROM etl.bau_inventory_stage s WHERE s.run_id=p_run_id::text AND s.urn=e.urn)
      AND NOT EXISTS(SELECT FROM etl.bau_missing_establishment q WHERE q.source_name=incremental_run.source_name
                     AND q.urn=e.urn AND q.status='quarantined');
    INSERT INTO etl.bau_missing_establishment(
        source_name,urn,establishment_id,retained_establishment,status,first_missing_run,
        last_missing_run,first_missing_at,last_missing_at
    )
    SELECT incremental_run.source_name,e.urn,e.establishment_id,to_jsonb(e),'quarantined',
        p_run_id,p_run_id,clock_timestamp(),clock_timestamp()
    FROM establishment.establishment e
    JOIN etl.establishment_snapshot_state imported USING(urn)
    WHERE NOT EXISTS(SELECT FROM etl.bau_inventory_stage s WHERE s.run_id=p_run_id::text AND s.urn=e.urn)
    ON CONFLICT(source_name,urn) DO UPDATE SET status='quarantined',last_missing_run=p_run_id,
        last_missing_at=EXCLUDED.last_missing_at,restored_run=NULL,restored_at=NULL;
    UPDATE etl.bau_missing_establishment q SET status='restored',restored_run=p_run_id,
        restored_at=clock_timestamp()
    WHERE q.source_name=incremental_run.source_name AND q.status='quarantined'
      AND EXISTS(SELECT FROM etl.bau_inventory_stage s WHERE s.run_id=p_run_id::text AND s.urn=q.urn);
    GET DIAGNOSTICS restored=ROW_COUNT;
    INSERT INTO etl.bau_inventory_run(run_id,source_name,source_rows,inventory_digest,
        quarantined_rows,newly_quarantined_rows,restored_rows)
    VALUES(p_run_id,incremental_run.source_name,staged,digest,missing,newly_missing,restored)
    RETURNING * INTO saved;
    RETURN NEXT saved;
END $$;
COMMIT;
