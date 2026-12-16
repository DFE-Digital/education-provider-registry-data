-- Rename ETL fields for the provider model while retaining activity, audit-table and function names.
BEGIN;
DO $$
DECLARE r record;
    names jsonb := '{
    "establishment_number": "provider_number",
    "source_establishment_status_code": "source_provider_status_code",
    "establishment_status": "provider_status",
    "source_reason_establishment_opened_code": "source_reason_provider_opened_code",
    "reason_establishment_opened": "reason_provider_opened",
    "source_reason_establishment_closed_code": "source_reason_provider_closed_code",
    "reason_establishment_closed": "reason_provider_closed",
    "source_establishment_type_code": "source_provider_type_code",
    "source_establishment_type": "source_provider_type",
    "source_establishment_type_category_code": "source_provider_type_category_code",
    "establishment_type": "provider_type",
    "establishment_type_id": "provider_type_id",
    "establishment_status_id": "provider_status_id",
    "reason_establishment_opened_id": "reason_provider_opened_id",
    "reason_establishment_closed_id": "reason_provider_closed_id",
    "establishment_id": "provider_id",
    "retained_establishment": "retained_provider"
}'::jsonb;
BEGIN
    IF nullif(current_setting('epr.expected_database',true),'') IS DISTINCT FROM current_database() THEN
        RAISE EXCEPTION 'Set epr.expected_database before running this migration';
    END IF;
    IF to_regclass('education_provider.provider') IS NULL THEN
        RAISE EXCEPTION 'Run the provider schema rename first';
    END IF;
    FOR r IN SELECT table_name,column_name FROM information_schema.columns
        WHERE table_schema='etl' AND names ? column_name
    LOOP
        EXECUTE format('ALTER TABLE etl.%I RENAME COLUMN %I TO %I',r.table_name,r.column_name,names->>r.column_name);
    END LOOP;
END $$;
COMMIT;
