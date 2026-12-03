-- Create shared staging, audit tables and apply functions to validate and upsert establishment and search aggregates.
CREATE SCHEMA IF NOT EXISTS etl;

CREATE TABLE IF NOT EXISTS etl.load_run (
    run_id uuid PRIMARY KEY,
    status text NOT NULL CHECK (status IN ('extracting', 'applied', 'failed')),
    started_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    finished_at timestamptz,
    staged_rows integer,
    accepted_rows integer,
    rejected_rows integer,
    inserted_rows integer,
    updated_rows integer,
    unchanged_rows integer,
    search_inserted_rows integer,
    search_updated_rows integer,
    search_unchanged_rows integer,
    validation_passed boolean,
    payload_digest text,
    error_message text
);

CREATE TABLE IF NOT EXISTS etl.establishment_stage (
    run_id uuid NOT NULL REFERENCES etl.load_run(run_id),
    row_number integer NOT NULL,
    payload jsonb NOT NULL,
    PRIMARY KEY (run_id, row_number)
);

CREATE TABLE IF NOT EXISTS etl.rejection (
    run_id uuid NOT NULL REFERENCES etl.load_run(run_id),
    row_number integer NOT NULL,
    urn text,
    reasons text[] NOT NULL,
    PRIMARY KEY (run_id, row_number)
);

CREATE OR REPLACE FUNCTION etl.establishment_search_payload(p_payload jsonb)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $$
    SELECT jsonb_build_object(
        'status_code', p_payload->'status_code',
        'status_name', p_payload->'status_name',
        'education_phase', p_payload->'education_phase_name',
        'further_education_type', p_payload->'further_education_type',
        'admissions', p_payload->'admissions',
        'boarding', p_payload->'boarding',
        'nursery', p_payload->'nursery',
        'gender', p_payload->'gender',
        'age_low', p_payload->'statutory_low_age',
        'age_high', p_payload->'statutory_high_age',
        'opened_date', p_payload->'opened_date',
        'closed_date', p_payload->'closed_date',
        'group_type', p_payload->'group_type_name',
        'sen', p_payload->'sen',
        'diocese', p_payload->'diocese',
        'religious_character', p_payload->'religious_character',
        'religious_ethos', p_payload->'religious_ethos',
        'sixth_form', p_payload->'sixth_form',
        'section_41', p_payload->'section_41',
        'special_class', p_payload->'special_class',
        'provider_id', p_payload->'urn',
        'provider_name', p_payload->'name',
        'la_estab', p_payload->'la_estab',
        'dfe_number', p_payload->'dfe_number',
        'provider_type_name', p_payload->'establishment_type_name',
        'provider_type_id', p_payload->'provider_type_id',
        'provider_address', nullif(concat_ws(', ',
            nullif(btrim(p_payload->>'address_line_1'), ''),
            nullif(btrim(p_payload->>'address_line_2'), ''),
            nullif(btrim(p_payload->>'town'), ''),
            nullif(btrim(p_payload->>'county'), ''),
            nullif(btrim(p_payload->>'postcode'), '')), ''),
        'companies_house_number', p_payload->'companies_house_number',
        'uk_provider_reference_number', p_payload->'ukprn',
        'postcode', p_payload->'postcode',
        'county', p_payload->'county',
        'town', p_payload->'town',
        'local_authority_name', p_payload->'local_authority_name'
    ) || jsonb_build_object(
        'establishment_status', p_payload->'status_code',
        'group_name', p_payload->'group_name',
        'group_id', NULL,
        'group_uid', p_payload->>'group_uid',
        'group_status', NULL,
        'academy_counts', NULL,
        'provider_category', 'Establishment'
    );
$$;

CREATE OR REPLACE FUNCTION etl.apply_establishment_batch(p_run_id uuid, p_expected_rows integer)
RETURNS TABLE (
    run_id uuid, status text, staged_rows integer, accepted_rows integer, rejected_rows integer,
    inserted_rows integer, updated_rows integer, unchanged_rows integer,
    search_inserted_rows integer, search_updated_rows integer, search_unchanged_rows integer,
    validation_passed boolean
)
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE
    saved etl.load_run%ROWTYPE;
    digest text;
    staged integer;
    accepted integer;
    rejected integer;
    inserted integer;
    updated integer;
    unchanged integer;
    search_inserted integer;
    search_updated integer;
    search_unchanged integer;
    search_columns text;
    search_values text;
    search_assignments text;
BEGIN
    IF p_expected_rows IS NULL OR p_expected_rows <= 0 THEN
        RAISE EXCEPTION 'A positive expected row count is required';
    END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended('read-model-establishment-load', 0));
    LOCK TABLE etl.establishment_stage IN SHARE MODE;
    LOCK TABLE core.establishment_aggregate, core.search_aggregate IN SHARE ROW EXCLUSIVE MODE;
    SELECT * INTO STRICT saved FROM etl.load_run r WHERE r.run_id = p_run_id FOR UPDATE;
    SELECT count(*)::integer, md5(string_agg(md5(s.payload::text), '' ORDER BY s.row_number))
    INTO staged, digest
    FROM etl.establishment_stage s WHERE s.run_id = p_run_id;
    IF staged <> p_expected_rows THEN
        RAISE EXCEPTION 'Staged % rows, expected %', staged, p_expected_rows;
    END IF;
    IF saved.status = 'applied' THEN
        IF saved.payload_digest IS DISTINCT FROM digest THEN
            RAISE EXCEPTION 'Applied batch was changed; start a new run';
        END IF;
        RETURN QUERY SELECT p_run_id, 'already_applied'::text, saved.staged_rows,
            saved.accepted_rows, saved.rejected_rows, saved.inserted_rows, saved.updated_rows,
            saved.unchanged_rows, saved.search_inserted_rows, saved.search_updated_rows,
            saved.search_unchanged_rows, saved.validation_passed;
        RETURN;
    END IF;

    DROP TABLE IF EXISTS pg_temp.readmodel_incoming, pg_temp.readmodel_accepted,
        pg_temp.readmodel_core_changes, pg_temp.readmodel_search_expected, pg_temp.readmodel_search_changes;
    CREATE TEMP TABLE readmodel_incoming ON COMMIT DROP AS
    SELECT s.row_number,incoming.* FROM etl.establishment_stage s
    CROSS JOIN LATERAL jsonb_populate_record(NULL::core.establishment_aggregate,s.payload) incoming
    WHERE s.run_id=p_run_id;
    DELETE FROM etl.rejection r WHERE r.run_id = p_run_id;
    INSERT INTO etl.rejection
    SELECT p_run_id, s.row_number, s.urn, reasons.values
    FROM (
        SELECT incoming.*, count(*) OVER (PARTITION BY incoming.urn) AS urn_occurrences
        FROM readmodel_incoming incoming
    ) s
    CROSS JOIN LATERAL (
        SELECT array_remove(ARRAY[
            CASE WHEN nullif(btrim(s.urn), '') IS NULL THEN 'missing_urn' END,
            CASE WHEN s.urn IS NOT NULL AND s.urn !~ '^[0-9]{5,6}$' THEN 'invalid_urn' END,
            CASE WHEN nullif(btrim(s.name), '') IS NULL THEN 'missing_name' END,
            CASE WHEN s.urn_occurrences > 1 THEN 'duplicate_urn' END
        ], NULL) AS values
    ) reasons
    WHERE cardinality(reasons.values) > 0;
    GET DIAGNOSTICS rejected = ROW_COUNT;

    CREATE TEMP TABLE readmodel_accepted ON COMMIT DROP AS
    SELECT s.* FROM readmodel_incoming s
    WHERE NOT EXISTS (
        SELECT 1 FROM etl.rejection r WHERE r.run_id = p_run_id AND r.row_number = s.row_number
    );
    SELECT count(*)::integer INTO accepted FROM readmodel_accepted;
    IF accepted + rejected <> staged THEN
        RAISE EXCEPTION 'Accepted and rejected counts do not reconcile';
    END IF;

    CREATE TEMP TABLE readmodel_core_changes ON COMMIT DROP AS
    SELECT incoming.*, existing.establishment_aggregate_id IS NULL AS is_new,
        existing.establishment_aggregate_id IS NULL
        OR (to_jsonb(existing) - 'establishment_aggregate_id')
            IS DISTINCT FROM (to_jsonb(incoming) - 'establishment_aggregate_id' - 'row_number') AS changed
    FROM readmodel_accepted incoming
    LEFT JOIN core.establishment_aggregate existing USING (urn);
    SELECT count(*) FILTER (WHERE c.is_new), count(*) FILTER (WHERE NOT c.is_new AND c.changed),
        count(*) FILTER (WHERE NOT c.changed)
    INTO inserted, updated, unchanged FROM readmodel_core_changes c;

    INSERT INTO core.establishment_aggregate (
        urn,
        ukprn,
        establishment_number,
        name,
        status_code,
        status_date,
        establishment_type_name,
        education_phase_name,
        opened_date,
        closed_date,
        group_uid,
        group_code,
        group_name,
        group_type_name,
        group_open_date,
        site_name,
        address_line_1,
        address_line_2,
        town,
        county,
        postcode,
        local_authority_code,
        local_authority_name,
        statutory_low_age,
        statutory_high_age,
        gender,
        religious_character,
        ofsted_inspection_date,
        ofsted_report_url,
        headteacher_identifier,
        headteacher_name,
        sen_provision,
        website,
        religious_ethos,
        diocese,
        sen,
        number_of_pupils,
        number_of_boys,
        number_of_girls,
        fsm_percentage,
        fsm_number,
        telephone_number
    )
    SELECT
        urn,
        ukprn,
        establishment_number,
        name,
        status_code,
        status_date,
        establishment_type_name,
        education_phase_name,
        opened_date,
        closed_date,
        group_uid,
        group_code,
        group_name,
        group_type_name,
        group_open_date,
        site_name,
        address_line_1,
        address_line_2,
        town,
        county,
        postcode,
        local_authority_code,
        local_authority_name,
        statutory_low_age,
        statutory_high_age,
        gender,
        religious_character,
        ofsted_inspection_date,
        ofsted_report_url,
        headteacher_identifier,
        headteacher_name,
        sen_provision,
        website,
        religious_ethos,
        diocese,
        sen,
        number_of_pupils,
        number_of_boys,
        number_of_girls,
        fsm_percentage,
        fsm_number,
        telephone_number
    FROM readmodel_core_changes WHERE changed
    ON CONFLICT (urn) DO UPDATE SET
        ukprn = EXCLUDED.ukprn,
        establishment_number = EXCLUDED.establishment_number,
        name = EXCLUDED.name,
        status_code = EXCLUDED.status_code,
        status_date = EXCLUDED.status_date,
        establishment_type_name = EXCLUDED.establishment_type_name,
        education_phase_name = EXCLUDED.education_phase_name,
        opened_date = EXCLUDED.opened_date,
        closed_date = EXCLUDED.closed_date,
        group_uid = EXCLUDED.group_uid,
        group_code = EXCLUDED.group_code,
        group_name = EXCLUDED.group_name,
        group_type_name = EXCLUDED.group_type_name,
        group_open_date = EXCLUDED.group_open_date,
        site_name = EXCLUDED.site_name,
        address_line_1 = EXCLUDED.address_line_1,
        address_line_2 = EXCLUDED.address_line_2,
        town = EXCLUDED.town,
        county = EXCLUDED.county,
        postcode = EXCLUDED.postcode,
        local_authority_code = EXCLUDED.local_authority_code,
        local_authority_name = EXCLUDED.local_authority_name,
        statutory_low_age = EXCLUDED.statutory_low_age,
        statutory_high_age = EXCLUDED.statutory_high_age,
        gender = EXCLUDED.gender,
        religious_character = EXCLUDED.religious_character,
        ofsted_inspection_date = EXCLUDED.ofsted_inspection_date,
        ofsted_report_url = EXCLUDED.ofsted_report_url,
        headteacher_identifier = EXCLUDED.headteacher_identifier,
        headteacher_name = EXCLUDED.headteacher_name,
        sen_provision = EXCLUDED.sen_provision,
        website = EXCLUDED.website,
        religious_ethos = EXCLUDED.religious_ethos,
        diocese = EXCLUDED.diocese,
        sen = EXCLUDED.sen,
        number_of_pupils = EXCLUDED.number_of_pupils,
        number_of_boys = EXCLUDED.number_of_boys,
        number_of_girls = EXCLUDED.number_of_girls,
        fsm_percentage = EXCLUDED.fsm_percentage,
        fsm_number = EXCLUDED.fsm_number,
        telephone_number = EXCLUDED.telephone_number;

    CREATE TEMP TABLE readmodel_search_expected ON COMMIT DROP AS
    SELECT incoming.row_number,expected.*
    FROM readmodel_accepted incoming
    JOIN etl.establishment_stage s ON s.run_id=p_run_id AND s.row_number=incoming.row_number
    CROSS JOIN LATERAL jsonb_populate_record(NULL::core.search_aggregate,
        etl.establishment_search_payload(s.payload || (to_jsonb(incoming)-'row_number'))) expected;

    CREATE TEMP TABLE readmodel_search_changes ON COMMIT DROP AS
    SELECT incoming.*, existing.search_aggregate_id IS NULL AS is_new,
        existing.search_aggregate_id IS NULL
        OR (to_jsonb(existing) - 'search_aggregate_id')
            IS DISTINCT FROM (to_jsonb(incoming) - 'search_aggregate_id' - 'row_number') AS changed
    FROM readmodel_search_expected incoming
    LEFT JOIN core.search_aggregate existing USING (provider_id);
    SELECT count(*) FILTER (WHERE c.is_new), count(*) FILTER (WHERE NOT c.is_new AND c.changed),
        count(*) FILTER (WHERE NOT c.changed)
    INTO search_inserted, search_updated, search_unchanged FROM readmodel_search_changes c;

    SELECT string_agg(format('%I',a.attname),', ' ORDER BY a.attnum),
           string_agg(format('incoming.%I',a.attname),', ' ORDER BY a.attnum),
           string_agg(format('%1$I=EXCLUDED.%1$I',a.attname),', ' ORDER BY a.attnum)
    INTO search_columns,search_values,search_assignments
    FROM pg_attribute a WHERE a.attrelid='core.search_aggregate'::regclass
      AND a.attnum>0 AND NOT a.attisdropped AND a.attname<>'search_aggregate_id';
    EXECUTE format('INSERT INTO core.search_aggregate (%s)
        SELECT %s FROM pg_temp.readmodel_search_changes incoming WHERE changed
        ON CONFLICT(provider_id) DO UPDATE SET %s',
        search_columns,search_values,search_assignments);

    IF EXISTS (
        SELECT 1 FROM readmodel_accepted incoming
        LEFT JOIN core.establishment_aggregate actual USING (urn)
        WHERE (to_jsonb(actual) - 'establishment_aggregate_id')
            IS DISTINCT FROM (to_jsonb(incoming) - 'establishment_aggregate_id' - 'row_number')
    ) OR EXISTS (
        SELECT 1 FROM readmodel_search_expected incoming
        LEFT JOIN core.search_aggregate actual USING (provider_id)
        WHERE (to_jsonb(actual) - 'search_aggregate_id')
            IS DISTINCT FROM (to_jsonb(incoming) - 'search_aggregate_id' - 'row_number')
    ) THEN
        RAISE EXCEPTION 'Read-model values do not match the accepted batch';
    END IF;

    UPDATE etl.load_run r SET status = 'applied', finished_at = clock_timestamp(),
        staged_rows = staged, accepted_rows = accepted, rejected_rows = rejected,
        inserted_rows = inserted, updated_rows = updated, unchanged_rows = unchanged,
        search_inserted_rows = search_inserted, search_updated_rows = search_updated,
        search_unchanged_rows = search_unchanged, validation_passed = true,
        payload_digest = digest, error_message = NULL
    WHERE r.run_id = p_run_id;
    RETURN QUERY SELECT p_run_id, 'applied'::text, staged, accepted, rejected,
        inserted, updated, unchanged, search_inserted, search_updated, search_unchanged, true;
END;
$$;
