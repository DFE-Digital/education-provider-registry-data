-- Create the replication role, checkpoint table and publication to expose the selected GIAS2 tables to the subscriber.
BEGIN;
DO $$ BEGIN
    IF current_database() <> COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'GIAS2TestdB') THEN
        RAISE EXCEPTION 'Connected to %, expected %', current_database(),
            COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'GIAS2TestdB');
    END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'epr_gias2_replication') THEN
        CREATE ROLE epr_gias2_replication LOGIN REPLICATION;
    END IF;
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO epr_gias2_replication', current_database());
END $$;
CREATE SCHEMA IF NOT EXISTS replication;
CREATE TABLE IF NOT EXISTS replication.checkpoint (
    run_id uuid PRIMARY KEY,
    recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
GRANT USAGE ON SCHEMA establishment TO epr_gias2_replication;
GRANT SELECT ON TABLE
    establishment.establishment,
    establishment.establishment_type,
    establishment.education_phase,
    establishment.establishment_lifecycle,
    establishment.establishment_status,
    establishment.establishment_contact,
    establishment.establishment_geography,
    establishment.local_authority,
    establishment.education_admissions_and_provision,
    establishment.gender_of_entry_type,
    establishment.statutory_age_range,
    establishment.establishment_to_site,
    establishment.site,
    establishment.address,
    establishment.capacity_and_pupil_measures,
    establishment.admissions_policy,
    establishment.boarding_provision,
    establishment.nursery_provision,
    establishment.sixth_form_provision
TO epr_gias2_replication;
GRANT USAGE ON SCHEMA replication TO epr_gias2_replication;
GRANT SELECT ON replication.checkpoint TO epr_gias2_replication;
CREATE PUBLICATION epr_gias2_read_model FOR TABLE
    establishment.establishment,
    establishment.establishment_type,
    establishment.education_phase,
    establishment.establishment_lifecycle,
    establishment.establishment_status,
    establishment.establishment_contact,
    establishment.establishment_geography,
    establishment.local_authority,
    establishment.education_admissions_and_provision,
    establishment.gender_of_entry_type,
    establishment.statutory_age_range,
    establishment.establishment_to_site,
    establishment.site,
    establishment.address,
    establishment.capacity_and_pupil_measures,
    establishment.admissions_policy,
    establishment.boarding_provision,
    establishment.nursery_provision,
    establishment.sixth_form_provision,
    replication.checkpoint;
COMMIT;
