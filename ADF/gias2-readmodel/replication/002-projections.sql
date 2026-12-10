-- Install subscriber triggers and refresh functions to project replicated GIAS2 changes into the app aggregates.
BEGIN;
DO $$ BEGIN
    IF current_database() <> COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'ReadReplicaTestFullE2E') THEN
        RAISE EXCEPTION 'Connected to %, expected %', current_database(),
            COALESCE(NULLIF(current_setting('epr.expected_database', true), ''), 'ReadReplicaTestFullE2E');
    END IF;
END $$;
CREATE SCHEMA IF NOT EXISTS replication;
CREATE TABLE IF NOT EXISTS replication.checkpoint (
    run_id uuid PRIMARY KEY,
    recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE SCHEMA IF NOT EXISTS projection;
CREATE TABLE IF NOT EXISTS projection.settings (
    singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
    enabled boolean NOT NULL DEFAULT false,
    refreshed_at timestamptz,
    refreshed_establishments integer
);
INSERT INTO projection.settings(singleton) VALUES (true) ON CONFLICT(singleton) DO NOTHING;
CREATE INDEX IF NOT EXISTS ix_projection_site_address ON education_provider.site(address_id);
CREATE INDEX IF NOT EXISTS ix_projection_link_site ON education_provider.provider_to_site(site_id);
CREATE TABLE IF NOT EXISTS projection.refresh_queue (
    transaction_id bigint NOT NULL,
    urn integer NOT NULL,
    PRIMARY KEY (transaction_id, urn)
);

CREATE OR REPLACE FUNCTION projection.search_payload(p_payload jsonb)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $$
    SELECT etl.establishment_search_payload(p_payload);
$$;

CREATE OR REPLACE FUNCTION projection.refresh(p_urns integer[] DEFAULT NULL)
RETURNS integer
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE
    relation regclass;
    identity_column text;
    conflict_column text;
    expected_table text;
    columns text;
    selections text;
    assignments text;
    projected integer;
BEGIN
    PERFORM pg_advisory_xact_lock(hashtextextended('read-model-establishment-load', 0));
    DROP TABLE IF EXISTS pg_temp.projection_incoming, pg_temp.projection_core_expected,
        pg_temp.projection_search_expected;
    CREATE TEMP TABLE projection_incoming ON COMMIT DROP AS
    SELECT v.urn, v.payload::jsonb AS payload
    FROM etl.gias2_establishment_read_model v
    WHERE p_urns IS NULL OR v.urn = ANY(p_urns);
    CREATE UNIQUE INDEX ON projection_incoming(urn);
    SELECT count(*) INTO projected FROM projection_incoming;
    IF p_urns IS NULL AND projected = 0 THEN
        RAISE EXCEPTION 'Refusing to rebuild from an empty normalised dataset';
    END IF;
    CREATE TEMP TABLE projection_core_expected ON COMMIT DROP AS
    SELECT expected.* FROM projection_incoming p
    CROSS JOIN LATERAL jsonb_populate_record(NULL::core.establishment_aggregate,p.payload) expected;
    CREATE TEMP TABLE projection_search_expected ON COMMIT DROP AS
    SELECT expected.* FROM projection_incoming p
    CROSS JOIN LATERAL jsonb_populate_record(NULL::core.search_aggregate,projection.search_payload(p.payload)) expected;

    FOR relation, identity_column, conflict_column, expected_table IN
        SELECT 'core.establishment_aggregate'::regclass, 'establishment_aggregate_id', 'urn', 'projection_core_expected'
        UNION ALL
        SELECT 'core.search_aggregate'::regclass, 'search_aggregate_id', 'provider_id', 'projection_search_expected'
    LOOP
        SELECT string_agg(format('%I', a.attname), ', ' ORDER BY a.attnum),
               string_agg(format('incoming.%I', a.attname), ', ' ORDER BY a.attnum),
               string_agg(format('%1$I = EXCLUDED.%1$I', a.attname), ', ' ORDER BY a.attnum)
        INTO columns, selections, assignments
        FROM pg_attribute a
        WHERE a.attrelid = relation AND a.attnum > 0 AND NOT a.attisdropped
          AND a.attname <> identity_column;
        EXECUTE format(
            'INSERT INTO %s (%s) SELECT %s FROM pg_temp.%I incoming
             LEFT JOIN %s existing ON existing.%I = incoming.%I
             WHERE existing.%I IS NULL OR (to_jsonb(existing) - %L) IS DISTINCT FROM (to_jsonb(incoming) - %L)
             ON CONFLICT (%I) DO UPDATE SET %s',
            relation, columns, selections, expected_table, relation, conflict_column, conflict_column,
            identity_column, identity_column, identity_column, conflict_column, assignments);
    END LOOP;
    DELETE FROM core.search_aggregate a
    WHERE a.provider_category = 'Establishment'
      AND (p_urns IS NULL OR a.provider_id = ANY(p_urns::text[]))
      AND NOT EXISTS (SELECT FROM etl.gias2_establishment_read_model v WHERE v.urn::text = a.provider_id);
    DELETE FROM core.establishment_aggregate a
    WHERE (p_urns IS NULL OR a.urn = ANY(p_urns::text[]))
      AND NOT EXISTS (SELECT FROM etl.gias2_establishment_read_model v WHERE v.urn::text = a.urn);
    UPDATE projection.settings SET refreshed_at = clock_timestamp(), refreshed_establishments = projected;
    RETURN projected;
END $$;

CREATE OR REPLACE FUNCTION projection.flush_queue()
RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE urns integer[];
BEGIN
    IF NOT EXISTS (SELECT FROM projection.refresh_queue q
        WHERE q.transaction_id = NEW.transaction_id AND q.urn = NEW.urn) THEN
        RETURN NULL;
    END IF;
    SELECT array_agg(q.urn) INTO urns FROM projection.refresh_queue q
    WHERE q.transaction_id = txid_current();
    IF urns IS NOT NULL THEN
        PERFORM projection.refresh(urns);
        DELETE FROM projection.refresh_queue WHERE transaction_id = txid_current();
    END IF;
    RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS project_committed_changes ON projection.refresh_queue;
CREATE CONSTRAINT TRIGGER project_committed_changes
AFTER INSERT ON projection.refresh_queue
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION projection.flush_queue();
ALTER TABLE projection.refresh_queue ENABLE ALWAYS TRIGGER project_committed_changes;

CREATE OR REPLACE FUNCTION projection.queue_change()
RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE
    old_row jsonb;
    new_row jsonb;
    row_data jsonb;
BEGIN
    IF NOT (SELECT enabled FROM projection.settings) THEN RETURN NULL; END IF;
    IF TG_OP = 'UPDATE' AND OLD IS NOT DISTINCT FROM NEW THEN RETURN NULL; END IF;
    IF TG_OP <> 'INSERT' THEN old_row = to_jsonb(OLD); END IF;
    IF TG_OP <> 'DELETE' THEN new_row = to_jsonb(NEW); END IF;
    FOR row_data IN SELECT value FROM jsonb_array_elements(jsonb_build_array(old_row, new_row))
                    WHERE value <> 'null'::jsonb
    LOOP
        IF TG_TABLE_NAME = 'provider' THEN
            INSERT INTO projection.refresh_queue VALUES (txid_current(), (row_data->>'urn')::integer)
            ON CONFLICT DO NOTHING;
        ELSIF row_data ? 'provider_id' THEN
            INSERT INTO projection.refresh_queue
            SELECT txid_current(), e.urn FROM education_provider.provider e
            WHERE e.provider_id = (row_data->>'provider_id')::uuid
            ON CONFLICT DO NOTHING;
        ELSIF TG_TABLE_NAME = 'statutory_age_range' THEN
            INSERT INTO projection.refresh_queue
            SELECT txid_current(), e.urn FROM education_provider.provider e
            JOIN education_provider.education_admissions_and_provision a USING (provider_id)
            WHERE a.education_admissions_and_provision_id = (row_data->>'education_admissions_and_provision_id')::uuid
            ON CONFLICT DO NOTHING;
        ELSIF TG_TABLE_NAME = 'site' THEN
            INSERT INTO projection.refresh_queue
            SELECT txid_current(), e.urn FROM education_provider.provider e
            WHERE e.provider_id = ANY(ARRAY(
                SELECT link.provider_id FROM education_provider.provider_to_site link
                WHERE link.site_id = (row_data->>'site_id')::uuid))
            ON CONFLICT DO NOTHING;
        ELSIF TG_TABLE_NAME = 'address' THEN
            INSERT INTO projection.refresh_queue
            SELECT txid_current(), e.urn FROM education_provider.provider e
            WHERE e.provider_id = ANY(ARRAY(
                SELECT link.provider_id FROM education_provider.provider_to_site link
                JOIN education_provider.site s USING (site_id)
                WHERE s.address_id = (row_data->>'address_id')::uuid))
            ON CONFLICT DO NOTHING;
        ELSE
            INSERT INTO projection.refresh_queue
            SELECT txid_current(), e.urn FROM education_provider.provider e
            LEFT JOIN education_provider.provider_lifecycle lifecycle USING (provider_id)
            LEFT JOIN education_provider.provider_geography geography USING (provider_id)
            LEFT JOIN education_provider.education_admissions_and_provision admissions USING (provider_id)
            WHERE (TG_TABLE_NAME = 'provider_type' AND e.provider_type_id = (row_data->>'provider_type_id')::integer)
               OR (TG_TABLE_NAME = 'education_phase' AND e.education_phase_id = (row_data->>'education_phase_id')::integer)
               OR (TG_TABLE_NAME = 'provider_status' AND lifecycle.provider_status_id = (row_data->>'provider_status_id')::integer)
               OR (TG_TABLE_NAME = 'local_authority_area' AND geography.local_authority_area_id = (row_data->>'local_authority_area_id')::uuid)
               OR (TG_TABLE_NAME = 'gender_of_entry_type' AND admissions.gender_of_entry_type_id = (row_data->>'gender_of_entry_type_id')::integer)
               OR (TG_TABLE_NAME = 'admissions_policy' AND admissions.admissions_policy_id = (row_data->>'admissions_policy_id')::integer)
               OR (TG_TABLE_NAME = 'boarding_provision' AND admissions.boarding_provision_id = (row_data->>'boarding_provision_id')::integer)
               OR (TG_TABLE_NAME = 'nursery_provision' AND admissions.nursery_provision_id = (row_data->>'nursery_provision_id')::integer)
               OR (TG_TABLE_NAME = 'sixth_form_provision' AND admissions.sixth_form_provision_id = (row_data->>'sixth_form_provision_id')::integer)
               OR (TG_TABLE_NAME = 'further_education_type' AND e.further_education_type_id = (row_data->>'further_education_type_id')::integer)
               OR (TG_TABLE_NAME = 'section_41_approval_status' AND e.section_41_approval_status_id = (row_data->>'section_41_approval_status_id')::integer)
               OR (TG_TABLE_NAME = 'religious_character' AND e.religious_character_id = (row_data->>'religious_character_id')::integer)
               OR (TG_TABLE_NAME = 'religious_ethos' AND e.religious_ethos_id = (row_data->>'religious_ethos_id')::integer)
               OR (TG_TABLE_NAME = 'diocese' AND e.diocese_id = (row_data->>'diocese_id')::uuid)
            ON CONFLICT DO NOTHING;
        END IF;
    END LOOP;
    RETURN NULL;
END $$;

DO $$
DECLARE table_name text;
BEGIN
    FOREACH table_name IN ARRAY ARRAY[
        'provider',
        'provider_type',
        'education_phase',
        'provider_lifecycle',
        'provider_status',
        'provider_contact',
        'provider_geography',
        'local_authority_area',
        'education_admissions_and_provision',
        'gender_of_entry_type',
        'statutory_age_range',
        'provider_to_site',
        'site',
        'address',
        'capacity_and_pupil_measures',
        'admissions_policy',
        'boarding_provision',
        'nursery_provision',
        'sixth_form_provision',
        'further_education_type',
        'section_41_approval_status',
        'religious_character',
        'religious_ethos',
        'diocese'
    ] LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS queue_read_model_refresh ON education_provider.%I',table_name);
        EXECUTE format('CREATE TRIGGER queue_read_model_refresh AFTER INSERT OR UPDATE OR DELETE ON education_provider.%I FOR EACH ROW EXECUTE FUNCTION projection.queue_change()', table_name);
        EXECUTE format('ALTER TABLE education_provider.%I ENABLE REPLICA TRIGGER queue_read_model_refresh', table_name);
    END LOOP;
END $$;
COMMIT;
