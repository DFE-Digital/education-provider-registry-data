-- Enable an empty subscriber or backfill existing data after synchronisation, then report activation and validation status.
BEGIN;
SET LOCAL statement_timeout='5min';
LOCK TABLE establishment.establishment,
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
    establishment.sixth_form_provision IN SHARE ROW EXCLUSIVE MODE;
DO $$ BEGIN
    IF current_database() <> COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'ReadReplicaTestFullE2E') THEN
        RAISE EXCEPTION 'Connected to %, expected %', current_database(),
            COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'ReadReplicaTestFullE2E');
    END IF;
    IF (SELECT count(*) FROM pg_subscription_rel r JOIN pg_subscription s ON s.oid=r.srsubid
        WHERE s.subname='epr_gias2_read_model' AND r.srsubstate='r')<>20 THEN
        RAISE EXCEPTION 'Initial synchronisation is not complete';
    END IF;
    IF EXISTS(SELECT FROM establishment.establishment) THEN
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
