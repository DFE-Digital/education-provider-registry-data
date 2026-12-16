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
GRANT USAGE ON SCHEMA education_provider TO epr_gias2_replication;
GRANT SELECT ON TABLE
    education_provider.provider,
    education_provider.provider_type,
    education_provider.provider_type_category,
    education_provider.academy_route,
    education_provider.further_education_type,
    education_provider.section_41_approval_status,
    education_provider.religious_character,
    education_provider.religious_ethos,
    education_provider.diocese,
    education_provider.education_phase,
    education_provider.provider_lifecycle,
    education_provider.provider_status,
    education_provider.provider_contact,
    education_provider.provider_geography,
    education_provider.local_authority_area,
    education_provider.education_admissions_and_provision,
    education_provider.gender_of_entry_type,
    education_provider.statutory_age_range,
    education_provider.provider_to_site,
    education_provider.site,
    education_provider.address,
    education_provider.capacity_and_pupil_measures,
    education_provider.admissions_policy,
    education_provider.boarding_provision,
    education_provider.nursery_provision,
    education_provider.sixth_form_provision
TO epr_gias2_replication;
GRANT USAGE ON SCHEMA replication TO epr_gias2_replication;
GRANT SELECT ON replication.checkpoint TO epr_gias2_replication;
CREATE PUBLICATION epr_gias2_read_model FOR TABLE
    education_provider.provider,
    education_provider.provider_type,
    education_provider.provider_type_category,
    education_provider.academy_route,
    education_provider.further_education_type,
    education_provider.section_41_approval_status,
    education_provider.religious_character,
    education_provider.religious_ethos,
    education_provider.diocese,
    education_provider.education_phase,
    education_provider.provider_lifecycle,
    education_provider.provider_status,
    education_provider.provider_contact,
    education_provider.provider_geography,
    education_provider.local_authority_area,
    education_provider.education_admissions_and_provision,
    education_provider.gender_of_entry_type,
    education_provider.statutory_age_range,
    education_provider.provider_to_site,
    education_provider.site,
    education_provider.address,
    education_provider.capacity_and_pupil_measures,
    education_provider.admissions_policy,
    education_provider.boarding_provision,
    education_provider.nursery_provision,
    education_provider.sixth_form_provision,
    replication.checkpoint;
COMMIT;
