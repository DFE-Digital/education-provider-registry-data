-- Enable an empty subscriber or backfill existing data after synchronisation, then report activation and validation status.
BEGIN;
SET LOCAL statement_timeout='5min';
LOCK TABLE education_provider.provider,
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
    education_provider.sixth_form_provision IN SHARE ROW EXCLUSIVE MODE;
DO $$ BEGIN
    IF current_database() <> COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'ReadReplicaTestFullE2E') THEN
        RAISE EXCEPTION 'Connected to %, expected %', current_database(),
            COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'ReadReplicaTestFullE2E');
    END IF;
    IF (SELECT count(*) FROM pg_subscription_rel r JOIN pg_subscription s ON s.oid=r.srsubid
        WHERE s.subname='epr_gias2_read_model' AND r.srsubstate='r')<>27 THEN
        RAISE EXCEPTION 'Initial synchronisation is not complete';
    END IF;
    IF EXISTS(SELECT FROM education_provider.provider) THEN
        PERFORM projection.refresh();
    ELSIF EXISTS(SELECT FROM core.establishment_aggregate)
       OR EXISTS(SELECT FROM core.search_aggregate) THEN
        RAISE EXCEPTION 'Refusing to activate an empty source over populated app aggregates';
    END IF;
END $$;
UPDATE projection.settings SET enabled=true;
COMMIT;
SELECT row_to_json(result) FROM (
    SELECT v.*, v.validation_passed OR (
        v.normalised_rows=0 AND v.establishment_rows=0 AND v.search_rows=0
        AND v.projection_enabled AND v.ready_tables=v.expected_tables AND v.queued_rows=0
        AND EXISTS(SELECT FROM pg_stat_subscription WHERE subname='epr_gias2_read_model' AND pid IS NOT NULL)
    ) AS activation_ready
    FROM projection.validate() v
) result;
