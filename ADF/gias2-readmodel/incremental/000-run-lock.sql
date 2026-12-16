-- Keep one E2E load active per primary database so older snapshots cannot overwrite newer runs.
BEGIN;
DO $$ BEGIN
    IF current_database() <> COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'GIAS2TestdB') THEN
        RAISE EXCEPTION 'Connected to an unexpected primary database';
    END IF;
END $$;

CREATE SCHEMA IF NOT EXISTS etl;

CREATE TABLE IF NOT EXISTS etl.bau_load_lock (
    singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
    run_id uuid NOT NULL,
    route text NOT NULL CHECK (route IN ('incremental', 'full')),
    acquired_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE OR REPLACE FUNCTION etl.acquire_bau_load_lock(p_run_id uuid, p_route text)
RETURNS void LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE owner etl.bau_load_lock%ROWTYPE;
BEGIN
    IF p_run_id IS NULL OR p_route IS NULL OR p_route NOT IN ('incremental', 'full') THEN
        RAISE EXCEPTION 'A run ID and valid route are required';
    END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended('establishment-snapshot', 0));
    INSERT INTO etl.bau_load_lock(singleton, run_id, route) VALUES(true, p_run_id, p_route)
    ON CONFLICT(singleton) DO NOTHING;
    SELECT * INTO STRICT owner FROM etl.bau_load_lock WHERE singleton FOR UPDATE;
    IF owner.run_id <> p_run_id OR owner.route <> p_route THEN
        RAISE EXCEPTION 'E2E load % (%) already owns this primary; finish or recover it before starting another',
            owner.run_id, owner.route;
    END IF;
END $$;

CREATE OR REPLACE FUNCTION etl.assert_bau_load_lock(p_run_id uuid, p_route text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
    PERFORM pg_advisory_xact_lock(hashtextextended('establishment-snapshot', 0));
    PERFORM 1 FROM etl.bau_load_lock
    WHERE singleton AND run_id=p_run_id AND (p_route IS NULL OR route=p_route) FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Run % does not own the E2E load lock; restart from the parent with a new run ID', p_run_id;
    END IF;
END $$;

CREATE OR REPLACE FUNCTION etl.release_bau_load_lock(p_run_id uuid)
RETURNS boolean LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
    PERFORM pg_advisory_xact_lock(hashtextextended('establishment-snapshot', 0));
    DELETE FROM etl.bau_load_lock WHERE singleton AND run_id=p_run_id;
    RETURN FOUND;
END $$;
COMMIT;
