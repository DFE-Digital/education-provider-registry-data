-- Create snapshot staging and apply functions to load mapped BAU data into the normalised GIAS2 tables.
BEGIN;
DO $$ BEGIN
    IF to_regclass('education_provider.local_authority_area') IS NULL OR NOT EXISTS(
        SELECT FROM information_schema.columns WHERE table_schema='education_provider'
        AND table_name='provider_type' AND column_name='code') THEN
        RAISE EXCEPTION 'Install the current upstream provider schema first. The previous model needs a reviewed migration or a fresh database pair; this loader does not upgrade it.';
    END IF;
END $$;
CREATE SCHEMA IF NOT EXISTS etl;
CREATE TABLE IF NOT EXISTS etl.establishment_snapshot_stage(
    staging_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    batch_id text NOT NULL CHECK(length(batch_id) BETWEEN 1 AND 128),
    urn integer,
    ukprn numeric,
    local_authority_code text,
    government_office_region_code text,
    district_administrative_code text,
    administrative_ward_code text,
    parliamentary_constituency_code text,
    lsoa_code text,
    msoa_code text,
    urban_rural_code text,
    provider_number integer,
    dfe_number text,
    name text,
    website text,
    telephone_number text,
    source_provider_status_code text,
    provider_status text,
    open_date date,
    close_date date,
    source_reason_provider_opened_code text,
    reason_provider_opened text,
    source_reason_provider_closed_code text,
    reason_provider_closed text,
    last_changed_date date,
    source_provider_type_code text,
    source_provider_type text,
    provider_type_id integer,
    provider_type text,
    source_education_phase_code text,
    source_education_phase text,
    education_phase_id integer,
    education_phase text,
    source_gender_code text,
    source_gender text,
    gender_of_entry_type_id integer,
    gender_of_entry text,
    source_admissions_policy_code text,
    source_admissions_policy text,
    admissions_policy_id integer,
    admissions_policy text,
    source_boarding_provision_code text,
    source_boarding_provision text,
    boarding_provision_id integer,
    boarding_provision text,
    source_nursery_provision_code text,
    source_nursery_provision text,
    nursery_provision_id integer,
    nursery_provision text,
    source_sixth_form_provision_code text,
    source_sixth_form_provision text,
    sixth_form_provision_id integer,
    sixth_form_provision text,
    school_capacity integer,
    pupil_count integer,
    free_school_meal_measure integer,
    source_free_school_meal_percentage numeric(5, 2),
    census_date date,
    source_specialist_provision_type_code text,
    source_specialist_provision_type text,
    specialist_provision_type_id integer,
    specialist_provision_type text,
    resourced_provision_capacity integer,
    resourced_provision_pupil_count integer,
    sen_unit_capacity integer,
    sen_unit_pupil_count integer,
    lower_statutory_age integer,
    upper_statutory_age integer,
    main_site_name text,
    address_line_1 text,
    address_line_2 text,
    address_line_3 text,
    address_town text,
    address_county text,
    address_postcode text,
    site_uprn bigint,
    source_provider_type_category_code text,
    further_education_type_id integer,
    section_41_approval_status_id integer,
    religious_character_id integer,
    religious_ethos_id integer,
    diocese_id uuid,
    source_diocese_id integer,
    ofsted_link text,
    source_special_classes_code text,
    has_special_classes boolean,
    source_observed_date date,
    reference_batch_id text,
    provider_status_id integer,
    reason_provider_opened_id integer,
    reason_provider_closed_id integer,
    source_further_education_type_code text,
    source_section_41_approval_status_code text,
    source_religious_character_code text,
    source_religious_ethos_code text,
    source_diocese_code text
);
CREATE INDEX IF NOT EXISTS ix_establishment_snapshot_batch ON etl.establishment_snapshot_stage(batch_id);
CREATE TABLE IF NOT EXISTS etl.establishment_site_stage(
    staging_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    batch_id text NOT NULL CHECK(length(batch_id) BETWEEN 1 AND 128),
    urn integer,
    record_number integer,
    site_name text,
    address_line_1 text,
    address_line_2 text,
    address_line_3 text,
    address_town text,
    address_county text,
    address_postcode text,
    site_uprn bigint,
    country_code text,
    easting integer,
    northing integer
);
CREATE INDEX IF NOT EXISTS ix_establishment_site_batch ON etl.establishment_site_stage(batch_id);
CREATE TABLE IF NOT EXISTS etl.establishment_reference_stage(
    batch_id text NOT NULL,
    kind text NOT NULL,
    code text NOT NULL,
    name text,
    jurisdiction_name text,
    archived text,
    group_code text
);
CREATE INDEX IF NOT EXISTS ix_establishment_reference_batch ON etl.establishment_reference_stage(batch_id);

CREATE OR REPLACE FUNCTION etl.source_reference_included(s etl.establishment_reference_stage)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $$
    SELECT CASE WHEN s.kind IN ('local_authority_area','government_office_region','district_administrative',
        'administrative_ward','parliamentary_constituency','lsoa','msoa','urban_rural') THEN
        nullif(btrim(s.name),'') IS NOT NULL
        AND s.name !~* '^(unknown|not applicable( \(.*\))?|does not apply|not known)$'
        AND (s.kind<>'local_authority_area' OR s.jurisdiction_name IN ('English','Welsh'))
        ELSE coalesce(nullif(s.archived,'')::integer,0)=0
  AND NOT(s.kind='sen' AND s.code='00')
  AND NOT (s.kind IN ('education_phase','gender_of_entry_type','admissions_policy','boarding_provision',
                             'nursery_provision','sixth_form_provision','specialist_provision_type') AND s.code IN ('0','9'))
  AND NOT (s.kind='admissions_policy' AND s.code='5')
  AND NOT (s.kind IN ('further_education_type','religious_character','religious_ethos','reason_provider_closed') AND s.code IN ('00','99'))
  AND NOT (s.kind='reason_provider_opened' AND s.code IN ('00','13','99'))
  AND NOT (s.kind='diocese' AND s.code IN ('0000','9999'))
  AND NOT (s.kind='section_41_approval_status' AND s.code='3')
  AND (s.name !~* '^(unknown|not applicable( \(.*\))?|does not apply|not known|not recorded|not collected)$')
  AND (s.kind<>'provider_status' OR s.code IN ('1','2','3','4'))
  AND (s.kind<>'local_authority_jurisdiction' OR s.code IN ('english','welsh')) END;
$$;

CREATE OR REPLACE FUNCTION etl.import_establishment_references(p_batch_id text)
RETURNS void LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE r record; code_sql text;
BEGIN
    IF EXISTS(SELECT FROM etl.establishment_reference_stage s WHERE batch_id=p_batch_id
        GROUP BY kind,code HAVING count(*)<>1) THEN RAISE EXCEPTION 'Duplicate source reference codes'; END IF;
    IF EXISTS(SELECT FROM (VALUES ('provider_type_category','provider_type_category_id','integer'),
        ('provider_type','provider_type_id','type'),
        ('provider_status','provider_status_id','integer'),
        ('reason_provider_opened','reason_provider_opened_id','text'),
        ('reason_provider_closed','reason_provider_closed_id','text'),
        ('education_phase','education_phase_id','integer'),
        ('gender_of_entry_type','gender_of_entry_type_id','integer'),
        ('admissions_policy','admissions_policy_id','integer'),
        ('boarding_provision','boarding_provision_id','integer'),
        ('diocese','diocese_id','uuid'),
        ('further_education_type','further_education_type_id','text'),
        ('nursery_provision','nursery_provision_id','integer'),
        ('sixth_form_provision','sixth_form_provision_id','integer'),
        ('section_41_approval_status','section_41_approval_status_id','text'),
        ('specialist_provision_type','specialist_provision_type_id','integer'),
        ('religious_character','religious_character_id','text'),
        ('religious_ethos','religious_ethos_id','text'),
        ('sen','sen_id','text'),
        ('local_authority_jurisdiction','local_authority_jurisdiction_id','text')) required(kind,key_column,key_kind)
        WHERE NOT EXISTS(SELECT FROM etl.establishment_reference_stage s WHERE batch_id=p_batch_id AND s.kind=required.kind)) THEN
        RAISE EXCEPTION 'Reference snapshot must contain all 19 source dictionaries';
    END IF;
    IF EXISTS(SELECT FROM etl.establishment_reference_stage s WHERE s.batch_id=p_batch_id
        AND s.kind NOT IN ('local_authority_area','government_office_region','district_administrative',
            'administrative_ward','parliamentary_constituency','lsoa','msoa','urban_rural')
        AND (s.name IS NULL OR btrim(s.name)='' OR btrim(s.code)='' OR s.code<>btrim(s.code)
             OR coalesce(s.archived,'0') NOT IN ('0','1'))) THEN
        RAISE EXCEPTION 'Invalid source dictionary label, code or archive flag';
    END IF;
    FOR r IN SELECT * FROM (VALUES ('provider_type_category','provider_type_category_id','integer'),
        ('provider_type','provider_type_id','type'),
        ('provider_status','provider_status_id','integer'),
        ('reason_provider_opened','reason_provider_opened_id','text'),
        ('reason_provider_closed','reason_provider_closed_id','text'),
        ('education_phase','education_phase_id','integer'),
        ('gender_of_entry_type','gender_of_entry_type_id','integer'),
        ('admissions_policy','admissions_policy_id','integer'),
        ('boarding_provision','boarding_provision_id','integer'),
        ('diocese','diocese_id','uuid'),
        ('further_education_type','further_education_type_id','text'),
        ('nursery_provision','nursery_provision_id','integer'),
        ('sixth_form_provision','sixth_form_provision_id','integer'),
        ('section_41_approval_status','section_41_approval_status_id','text'),
        ('specialist_provision_type','specialist_provision_type_id','integer'),
        ('religious_character','religious_character_id','text'),
        ('religious_ethos','religious_ethos_id','text'),
        ('sen','sen_id','text'),
        ('local_authority_jurisdiction','local_authority_jurisdiction_id','text')) targets(kind,key_column,key_kind) LOOP
        code_sql=CASE WHEN r.key_kind='integer' THEN 's.code::integer' ELSE 's.code' END;
        IF r.key_kind='type' THEN
            INSERT INTO education_provider.provider_type(code,name,provider_type_category_id,academy_route_id)
            SELECT s.code,s.name,c.provider_type_category_id,
                CASE WHEN s.code IN ('34','44','42','45') THEN 1 WHEN s.code IN ('28','33','43','46') THEN 2 END
            FROM etl.establishment_reference_stage s
            JOIN education_provider.provider_type_category c ON c.code=s.group_code::integer
            WHERE s.batch_id=p_batch_id AND s.kind=r.kind AND etl.source_reference_included(s)
            ON CONFLICT(code) DO UPDATE SET name=EXCLUDED.name,
                provider_type_category_id=EXCLUDED.provider_type_category_id,academy_route_id=EXCLUDED.academy_route_id;
        ELSE
            EXECUTE format('INSERT INTO education_provider.%I(code,name) SELECT %s,s.name
                FROM etl.establishment_reference_stage s WHERE s.batch_id=$1 AND s.kind=$2 AND etl.source_reference_included(s)
                ON CONFLICT(code) DO UPDATE SET name=EXCLUDED.name',r.kind,code_sql) USING p_batch_id,r.kind;
        END IF;
    END LOOP;
    INSERT INTO education_provider.local_authority_area(code,name,local_authority_jurisdiction_id)
    SELECT s.code::integer,s.name,j.local_authority_jurisdiction_id FROM etl.establishment_reference_stage s
    JOIN education_provider.local_authority_jurisdiction j ON j.name=s.jurisdiction_name
    WHERE s.batch_id=p_batch_id AND s.kind='local_authority_area' AND etl.source_reference_included(s)
    ON CONFLICT(code) DO UPDATE SET name=EXCLUDED.name,local_authority_jurisdiction_id=EXCLUDED.local_authority_jurisdiction_id;
    FOR r IN SELECT * FROM (VALUES ('government_office_region'),('district_administrative'),
        ('administrative_ward'),('parliamentary_constituency'),('lsoa'),('msoa'),('urban_rural')) targets(kind) LOOP
        IF r.kind='district_administrative' THEN
            INSERT INTO education_provider.district_administrative(code,name,archived)
            SELECT s.code,s.name,coalesce(s.archived::boolean,false) FROM etl.establishment_reference_stage s
            WHERE batch_id=p_batch_id AND kind=r.kind AND etl.source_reference_included(s)
            ON CONFLICT(code) DO UPDATE SET name=EXCLUDED.name,archived=EXCLUDED.archived;
        ELSE
            EXECUTE format('INSERT INTO education_provider.%I(code,name) SELECT s.code,s.name
                FROM etl.establishment_reference_stage s WHERE s.batch_id=$1 AND s.kind=$2 AND etl.source_reference_included(s)
                ON CONFLICT(code) DO UPDATE SET name=EXCLUDED.name',r.kind) USING p_batch_id,r.kind;
        END IF;
    END LOOP;
END $$;

CREATE TABLE IF NOT EXISTS etl.establishment_snapshot_load(
    batch_id text PRIMARY KEY,
    payload_digest text NOT NULL,
    staged_rows integer NOT NULL,
    additional_site_rows integer NOT NULL,
    reference_rows integer NOT NULL,
    inserted_rows integer NOT NULL,
    updated_rows integer NOT NULL,
    unchanged_rows integer NOT NULL,
    applied_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CHECK(staged_rows = inserted_rows + updated_rows + unchanged_rows)
);
CREATE TABLE IF NOT EXISTS etl.establishment_snapshot_state(
    urn integer PRIMARY KEY REFERENCES education_provider.provider(urn),
    source_digest text NOT NULL,
    target_digest text NOT NULL
);
CREATE TABLE IF NOT EXISTS etl.establishment_additional_site_key(
    urn integer NOT NULL REFERENCES education_provider.provider(urn),
    record_number integer NOT NULL CHECK(record_number > 0),
    site_id uuid NOT NULL UNIQUE REFERENCES education_provider.site(site_id),
    address_id uuid NOT NULL REFERENCES education_provider.address(address_id),
    PRIMARY KEY(urn, record_number)
);

CREATE OR REPLACE FUNCTION etl.establishment_snapshot_target_digest(p_urn integer)
RETURNS text LANGUAGE sql VOLATILE SET search_path = pg_catalog AS $digest$
SELECT md5(jsonb_build_object(
    'core', to_jsonb(e),
    'geography', (SELECT to_jsonb(x) FROM education_provider.provider_geography x WHERE x.provider_id = e.provider_id),
    'contact', (SELECT to_jsonb(x) FROM education_provider.provider_contact x WHERE x.provider_id = e.provider_id),
    'lifecycle', (SELECT to_jsonb(x) FROM education_provider.provider_lifecycle x WHERE x.provider_id = e.provider_id),
    'measures', (SELECT to_jsonb(x) FROM education_provider.capacity_and_pupil_measures x WHERE x.provider_id = e.provider_id),
    'admissions', (SELECT to_jsonb(x) FROM education_provider.education_admissions_and_provision x WHERE x.provider_id = e.provider_id),
    'ages', (SELECT to_jsonb(x) FROM education_provider.statutory_age_range x JOIN education_provider.education_admissions_and_provision a USING (education_admissions_and_provision_id) WHERE a.provider_id = e.provider_id),
    'specialist', (SELECT to_jsonb(x) FROM education_provider.specialist_provision x WHERE x.provider_id = e.provider_id),
    'resourced', (SELECT to_jsonb(x) FROM education_provider.resourced_provision x JOIN education_provider.specialist_provision sp USING (specialist_provision_id) WHERE sp.provider_id = e.provider_id),
    'sen', (SELECT to_jsonb(x) FROM education_provider.sen_unit_provision x JOIN education_provider.specialist_provision sp USING (specialist_provision_id) WHERE sp.provider_id = e.provider_id),
    'sites', (SELECT jsonb_agg(jsonb_build_object('link', to_jsonb(l),
        'site', to_jsonb(s), 'address', to_jsonb(a)) ORDER BY l.site_id)
              FROM education_provider.provider_to_site l JOIN education_provider.site s USING (site_id) JOIN education_provider.address a USING (address_id) WHERE l.provider_id = e.provider_id)
)::text)
FROM education_provider.provider e WHERE e.urn = p_urn;
$digest$;

CREATE OR REPLACE FUNCTION etl.apply_establishment_snapshot(
    p_batch_id text, p_expected_rows integer, p_expected_sites integer, p_expected_references integer
)
RETURNS TABLE (batch_id text, status text, staged_rows integer, additional_site_rows integer,
              reference_rows integer, inserted_rows integer, updated_rows integer, unchanged_rows integer)
LANGUAGE plpgsql SET search_path = pg_catalog AS $snapshot$
DECLARE
    n integer;
    ns integer;
    nr integer;
    ni integer;
    nu integer;
    nc integer;
    digest text;
    saved etl.establishment_snapshot_load % ROWTYPE;
    item record;
    missing boolean;
BEGIN
    IF p_batch_id IS NULL OR btrim(p_batch_id) = '' OR length(p_batch_id) > 128
       OR p_expected_rows IS NULL OR p_expected_rows <= 0
       OR p_expected_sites IS NULL OR p_expected_sites < 0
       OR p_expected_references IS NULL OR p_expected_references < 0 THEN
        RAISE EXCEPTION 'A batch ID and valid expected row counts are required';
    END IF;
    PERFORM etl.assert_bau_load_lock(regexp_replace(p_batch_id, ':valid$', '')::uuid);
    LOCK TABLE etl.establishment_snapshot_stage, etl.establishment_site_stage,
        etl.establishment_reference_stage IN SHARE MODE;
    SELECT count(*) INTO n FROM etl.establishment_snapshot_stage s WHERE s.batch_id = p_batch_id;
    SELECT count(*) INTO ns FROM etl.establishment_site_stage s WHERE s.batch_id = p_batch_id;
    SELECT count(*) INTO nr FROM etl.establishment_reference_stage s WHERE s.batch_id = p_batch_id;
    IF (n, ns, nr) IS DISTINCT FROM(p_expected_rows, p_expected_sites, p_expected_references) THEN
        RAISE EXCEPTION 'Snapshot counts (%,%,%) differ from expected (%,%,%)',
            n, ns, nr, p_expected_rows, p_expected_sites, p_expected_references;
    END IF;
    IF EXISTS (SELECT 1 FROM etl.establishment_snapshot_stage s WHERE s.batch_id = p_batch_id
        AND (s.urn IS NULL OR s.name IS NULL OR btrim(s.name) = ''))
       OR EXISTS (SELECT 1 FROM etl.establishment_snapshot_stage s WHERE s.batch_id = p_batch_id GROUP BY s.urn HAVING count(*) > 1) THEN
        RAISE EXCEPTION 'Snapshot contains missing URNs/names or duplicate URNs';
    END IF;
    IF EXISTS (SELECT 1 FROM etl.establishment_site_stage s WHERE s.batch_id = p_batch_id
        AND (s.urn IS NULL OR s.record_number IS NULL OR s.record_number <= 0))
       OR EXISTS (SELECT 1 FROM etl.establishment_site_stage s WHERE s.batch_id = p_batch_id GROUP BY s.urn,
           s.record_number HAVING count(*) > 1)
       OR EXISTS (SELECT 1 FROM etl.establishment_site_stage s WHERE s.batch_id = p_batch_id
           AND NOT EXISTS (SELECT 1 FROM etl.establishment_snapshot_stage e WHERE e.batch_id = p_batch_id
           AND e.urn = s.urn)) THEN
        RAISE EXCEPTION 'Additional sites contain invalid/duplicate keys or URNs outside this batch';
    END IF;
    SELECT md5(jsonb_build_array(
        (SELECT jsonb_agg(to_jsonb(s) - 'staging_id' - 'received_at' - 'batch_id' - 'source_observed_date' - 'reference_batch_id' ORDER BY s.urn) FROM etl.establishment_snapshot_stage s WHERE s.batch_id = p_batch_id),
        (SELECT jsonb_agg(to_jsonb(s) - 'staging_id' - 'received_at' - 'batch_id' - 'source_observed_date' - 'reference_batch_id' ORDER BY s.urn,
            s.record_number) FROM etl.establishment_site_stage s WHERE s.batch_id = p_batch_id),
        (SELECT jsonb_agg(to_jsonb(s) - 'batch_id' ORDER BY s.kind, s.code) FROM etl.establishment_reference_stage s WHERE s.batch_id = p_batch_id)
    )::text) INTO digest;
    SELECT l.* INTO saved FROM etl.establishment_snapshot_load l WHERE l.batch_id = p_batch_id;
    IF FOUND THEN
        IF saved.payload_digest <> digest THEN RAISE EXCEPTION 'Applied snapshot payload changed; use a new run ID';
        END IF;
        RETURN QUERY SELECT p_batch_id, 'already_applied'::text, n, ns, nr,
            saved.inserted_rows, saved.updated_rows, saved.unchanged_rows;
        RETURN;
    END IF;

    LOCK TABLE education_provider.provider, education_provider.provider_geography,
        education_provider.provider_contact,
        education_provider.provider_lifecycle, education_provider.address, education_provider.site,
            education_provider.provider_to_site,
        education_provider.capacity_and_pupil_measures, education_provider.education_admissions_and_provision,
            education_provider.statutory_age_range,
        education_provider.specialist_provision, education_provider.resourced_provision,
            education_provider.sen_unit_provision IN SHARE ROW EXCLUSIVE MODE;
    DROP TABLE IF EXISTS pg_temp.snapshot_changes, pg_temp.source_provider_fixture,
        pg_temp.source_main_site_fixture, pg_temp.snapshot_additional_sites;
    CREATE TEMP TABLE snapshot_changes ON COMMIT DROP AS
    SELECT q.*, e.provider_id IS NULL AS is_new,
           e.provider_id IS NULL OR st.source_digest IS DISTINCT FROM q.source_digest
           OR st.target_digest IS DISTINCT FROM etl.establishment_snapshot_target_digest(q.urn) AS changed
    FROM(
        SELECT s.urn, md5(jsonb_build_array(to_jsonb(s) - 'staging_id' - 'received_at' - 'batch_id' - 'source_observed_date' - 'reference_batch_id',
            (SELECT jsonb_agg(to_jsonb(a) - 'staging_id' - 'received_at' - 'batch_id' ORDER BY a.record_number)
             FROM etl.establishment_site_stage a WHERE a.batch_id = p_batch_id
                 AND a.urn = s.urn))::text) AS source_digest
        FROM etl.establishment_snapshot_stage s WHERE s.batch_id = p_batch_id
    ) q LEFT JOIN education_provider.provider e USING (urn) LEFT JOIN etl.establishment_snapshot_state st USING (urn);
    SELECT count(*) FILTER (WHERE is_new), count(*) FILTER (WHERE NOT is_new
        AND changed), count(*) FILTER (WHERE NOT changed)
    INTO ni, nu, nc FROM snapshot_changes;
    CREATE TEMP TABLE source_provider_fixture ON COMMIT DROP AS
    SELECT s.*,s.source_provider_status_code AS status_code,
        s.source_reason_provider_opened_code AS reason_opened_code,s.reason_provider_opened AS reason_opened_name,
        s.source_reason_provider_closed_code AS reason_closed_code,s.reason_provider_closed AS reason_closed_name,
        s.site_uprn::text AS address_uprn
    FROM etl.establishment_snapshot_stage s JOIN snapshot_changes c USING(urn)
    WHERE s.batch_id=p_batch_id AND c.changed;

    FOR item IN SELECT * FROM(VALUES
        ('local_authority_area', 'local_authority_code'), ('government_office_region', 'government_office_region_code'),
        ('district_administrative', 'district_administrative_code'), ('administrative_ward',
            'administrative_ward_code'),
        ('parliamentary_constituency', 'parliamentary_constituency_code'),
            ('lsoa', 'lsoa_code'), ('msoa', 'msoa_code'), ('urban_rural', 'urban_rural_code')) v(kind,
            col) LOOP
        EXECUTE format('SELECT EXISTS(SELECT 1 FROM source_provider_fixture s WHERE nullif(nullif(btrim(s.%I),''''),''0'') IS NOT NULL AND NOT EXISTS(SELECT 1 FROM education_provider.%I r WHERE r.code::text=btrim(s.%I)))',
            item.col, item.kind, item.col) INTO missing;
        IF missing THEN RAISE EXCEPTION 'Missing % reference for supplied source code', item.kind;
        END IF;
    END LOOP;
    IF EXISTS (SELECT 1 FROM source_provider_fixture s LEFT JOIN education_provider.provider_status r ON r.code = s.status_code::integer WHERE r.provider_status_id IS NULL) THEN
        RAISE EXCEPTION 'Missing provider status mapping';
    END IF;
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM source_provider_fixture AS s
        LEFT JOIN education_provider.government_office_region AS gor
          ON gor.code = NULLIF(BTRIM(s.government_office_region_code), '')
        WHERE NULLIF(BTRIM(s.government_office_region_code), '') IS NOT NULL
          AND BTRIM(s.government_office_region_code) <> '0'
          AND gor.government_office_region_id IS NULL
    ) THEN
        RAISE EXCEPTION 'Establishment fixture contains a GOR code absent from education_provider.government_office_region';
    END IF;
    IF EXISTS (
        SELECT 1
        FROM source_provider_fixture AS s
        LEFT JOIN education_provider.district_administrative AS d
          ON d.code = NULLIF(BTRIM(s.district_administrative_code), '')
        WHERE NULLIF(BTRIM(s.district_administrative_code), '') IS NOT NULL
          AND BTRIM(s.district_administrative_code) <> '0'
          AND d.id IS NULL
    ) THEN
        RAISE EXCEPTION 'Establishment fixture contains a District Administrative code absent from education_provider.district_administrative';
    END IF;
    IF EXISTS (
        SELECT 1
        FROM source_provider_fixture AS s
        LEFT JOIN education_provider.administrative_ward AS w
          ON w.code = NULLIF(BTRIM(s.administrative_ward_code), '')
        WHERE NULLIF(BTRIM(s.administrative_ward_code), '') IS NOT NULL
          AND BTRIM(s.administrative_ward_code) <> '0'
          AND w.id IS NULL
    ) THEN
        RAISE EXCEPTION 'Establishment fixture contains an Administrative Ward code absent from education_provider.administrative_ward';
    END IF;
    IF EXISTS (
        SELECT 1
        FROM source_provider_fixture AS s
        LEFT JOIN education_provider.parliamentary_constituency AS pc
          ON pc.code = NULLIF(BTRIM(s.parliamentary_constituency_code), '')
        WHERE NULLIF(BTRIM(s.parliamentary_constituency_code), '') IS NOT NULL
          AND BTRIM(s.parliamentary_constituency_code) <> '0'
          AND pc.id IS NULL
    ) THEN
        RAISE EXCEPTION 'Establishment fixture contains a Parliamentary Constituency code absent from education_provider.parliamentary_constituency';
    END IF;
    IF EXISTS (SELECT 1 FROM source_provider_fixture AS s LEFT JOIN education_provider.lsoa AS l ON l.code = NULLIF(BTRIM(s.lsoa_code),
        '') WHERE NULLIF(BTRIM(s.lsoa_code), '') IS NOT NULL AND BTRIM(s.lsoa_code) <> '0'
        AND l.id IS NULL) THEN
        RAISE EXCEPTION 'Establishment fixture contains an LSOA code absent from education_provider.lsoa';
    END IF;
    IF EXISTS (SELECT 1 FROM source_provider_fixture AS s LEFT JOIN education_provider.msoa AS m ON m.code = NULLIF(BTRIM(s.msoa_code),
        '') WHERE NULLIF(BTRIM(s.msoa_code), '') IS NOT NULL AND BTRIM(s.msoa_code) <> '0'
        AND m.id IS NULL) THEN
        RAISE EXCEPTION 'Establishment fixture contains an MSOA code absent from education_provider.msoa';
    END IF;
    IF EXISTS (SELECT 1 FROM source_provider_fixture AS s LEFT JOIN education_provider.urban_rural AS ur ON ur.code = NULLIF(BTRIM(s.urban_rural_code),
        '') WHERE NULLIF(BTRIM(s.urban_rural_code), '') IS NOT NULL
        AND BTRIM(s.urban_rural_code) <> '0' AND ur.id IS NULL) THEN
        RAISE EXCEPTION 'Establishment fixture contains an urban/rural code absent from education_provider.urban_rural';
    END IF;
END;
$$;

INSERT INTO education_provider.provider(
    urn, provider_number, ukprn, name,
    provider_type_id, education_phase_id, further_education_type_id, section_41_approval_status_id,
    religious_character_id,religious_ethos_id,diocese_id,ofsted_link
)
SELECT
    s.urn,
    s.provider_number,
    s.ukprn,
    s.name,
    s.provider_type_id,
    s.education_phase_id,s.further_education_type_id,s.section_41_approval_status_id,
    s.religious_character_id,s.religious_ethos_id,s.diocese_id,s.ofsted_link
FROM source_provider_fixture AS s
ON CONFLICT(urn) DO UPDATE SET
    provider_number = EXCLUDED.provider_number,
    ukprn = EXCLUDED.ukprn,
    name = EXCLUDED.name,
    provider_type_id = EXCLUDED.provider_type_id,
    education_phase_id = EXCLUDED.education_phase_id,
    further_education_type_id=EXCLUDED.further_education_type_id,section_41_approval_status_id=EXCLUDED.section_41_approval_status_id,
    religious_character_id=EXCLUDED.religious_character_id,religious_ethos_id=EXCLUDED.religious_ethos_id,
    diocese_id=EXCLUDED.diocese_id,ofsted_link=EXCLUDED.ofsted_link;

DELETE FROM education_provider.provider_geography AS eg
USING source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
WHERE eg.provider_id = e.provider_id;

INSERT INTO education_provider.provider_geography(
    provider_id, local_authority_area_id, government_office_region_id,
    district_administrative_id, administrative_ward_id,
    parliamentary_constituency_id, lsoa_id, msoa_id, urban_rural_id
)
SELECT e.provider_id,
       la.local_authority_area_id,
       gor.government_office_region_id,
       d.id,
       w.id,
       pc.id, l.id, m.id, ur.id
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
LEFT JOIN education_provider.local_authority_area AS la
  ON la.code = NULLIF(BTRIM(s.local_authority_code), '')::integer
LEFT JOIN education_provider.government_office_region AS gor
  ON gor.code = NULLIF(BTRIM(s.government_office_region_code), '')
LEFT JOIN education_provider.district_administrative AS d
  ON d.code = NULLIF(BTRIM(s.district_administrative_code), '')
LEFT JOIN education_provider.administrative_ward AS w
  ON w.code = NULLIF(BTRIM(s.administrative_ward_code), '')
LEFT JOIN education_provider.parliamentary_constituency AS pc
  ON pc.code = NULLIF(BTRIM(s.parliamentary_constituency_code), '')
LEFT JOIN education_provider.lsoa AS l
  ON l.code = NULLIF(BTRIM(s.lsoa_code), '')
LEFT JOIN education_provider.msoa AS m
  ON m.code = NULLIF(BTRIM(s.msoa_code), '')
LEFT JOIN education_provider.urban_rural AS ur
  ON ur.code = NULLIF(BTRIM(s.urban_rural_code), '')
WHERE(NULLIF(BTRIM(s.local_authority_code), '') IS NOT NULL
       AND NULLIF(BTRIM(s.local_authority_code), '')::integer <> 0)
   OR (NULLIF(BTRIM(s.government_office_region_code), '') IS NOT NULL
       AND BTRIM(s.government_office_region_code) <> '0')
   OR (NULLIF(BTRIM(s.district_administrative_code), '') IS NOT NULL
       AND BTRIM(s.district_administrative_code) <> '0')
   OR (NULLIF(BTRIM(s.administrative_ward_code), '') IS NOT NULL
       AND BTRIM(s.administrative_ward_code) <> '0')
   OR (NULLIF(BTRIM(s.parliamentary_constituency_code), '') IS NOT NULL
       AND BTRIM(s.parliamentary_constituency_code) <> '0')
   OR (NULLIF(BTRIM(s.lsoa_code), '') IS NOT NULL AND BTRIM(s.lsoa_code) <> '0')
   OR (NULLIF(BTRIM(s.msoa_code), '') IS NOT NULL AND BTRIM(s.msoa_code) <> '0')
   OR (NULLIF(BTRIM(s.urban_rural_code), '') IS NOT NULL AND BTRIM(s.urban_rural_code) <> '0')
ON CONFLICT(provider_id) DO UPDATE SET
    local_authority_area_id = EXCLUDED.local_authority_area_id,
    government_office_region_id = EXCLUDED.government_office_region_id,
    district_administrative_id = EXCLUDED.district_administrative_id,
    administrative_ward_id = EXCLUDED.administrative_ward_id,
    parliamentary_constituency_id = EXCLUDED.parliamentary_constituency_id,
    lsoa_id = EXCLUDED.lsoa_id,
    msoa_id = EXCLUDED.msoa_id,
    urban_rural_id = EXCLUDED.urban_rural_id;

DELETE FROM education_provider.provider_contact AS contact
USING source_provider_fixture AS s,
      education_provider.provider AS e
WHERE e.urn = s.urn
  AND contact.provider_id = e.provider_id
  AND NULLIF(BTRIM(s.website), '') IS NULL
  AND NULLIF(BTRIM(s.telephone_number), '') IS NULL;

DELETE FROM education_provider.capacity_and_pupil_measures AS measures
USING source_provider_fixture AS s,
      education_provider.provider AS e
WHERE e.urn = s.urn
  AND measures.provider_id = e.provider_id
  AND s.school_capacity IS NULL
  AND s.pupil_count IS NULL
  AND s.free_school_meal_measure IS NULL;

DELETE FROM education_provider.statutory_age_range AS ages
USING source_provider_fixture AS s,
      education_provider.provider AS e,
      education_provider.education_admissions_and_provision AS admissions
WHERE e.urn = s.urn
  AND admissions.provider_id = e.provider_id
  AND ages.education_admissions_and_provision_id = admissions.education_admissions_and_provision_id
  AND s.lower_statutory_age IS NULL
  AND s.upper_statutory_age IS NULL;

DELETE FROM education_provider.resourced_provision AS resourced
USING source_provider_fixture AS s,
      education_provider.provider AS e,
      education_provider.specialist_provision AS specialist
WHERE e.urn = s.urn
  AND specialist.provider_id = e.provider_id
  AND resourced.specialist_provision_id = specialist.specialist_provision_id
  AND (s.specialist_provision_type_id IS NULL OR s.source_specialist_provision_type_code NOT IN ('1','3')
       OR (s.resourced_provision_capacity IS NULL AND s.resourced_provision_pupil_count IS NULL));

DELETE FROM education_provider.sen_unit_provision AS sen
USING source_provider_fixture AS s,
      education_provider.provider AS e,
      education_provider.specialist_provision AS specialist
WHERE e.urn = s.urn
  AND specialist.provider_id = e.provider_id
  AND sen.specialist_provision_id = specialist.specialist_provision_id
  AND (s.specialist_provision_type_id IS NULL OR s.source_specialist_provision_type_code NOT IN ('2','3')
       OR (s.sen_unit_capacity IS NULL AND s.sen_unit_pupil_count IS NULL));

DELETE FROM education_provider.specialist_provision AS specialist
USING source_provider_fixture AS s,
      education_provider.provider AS e
WHERE e.urn = s.urn
  AND specialist.provider_id = e.provider_id
  AND s.specialist_provision_type_id IS NULL;

INSERT INTO education_provider.provider_contact(provider_id, website, telephone_number)
SELECT e.provider_id,
       NULLIF(BTRIM(s.website), ''),
       NULLIF(BTRIM(s.telephone_number), '')
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
WHERE NULLIF(BTRIM(s.website), '') IS NOT NULL
   OR NULLIF(BTRIM(s.telephone_number), '') IS NOT NULL
ON CONFLICT(provider_id) DO UPDATE SET
    website = EXCLUDED.website,
   telephone_number = EXCLUDED.telephone_number;

INSERT INTO education_provider.provider_lifecycle(
    provider_id, provider_status_id, open_date, close_date,
    reason_provider_opened_id, reason_provider_closed_id, last_changed_date
)
SELECT e.provider_id,
       es.provider_status_id,
       s.open_date,
       s.close_date,
       reo.reason_provider_opened_id,
       rec.reason_provider_closed_id,
       s.last_changed_date
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
JOIN education_provider.provider_status AS es
  ON es.code = NULLIF(BTRIM(s.status_code), '')::integer
LEFT JOIN LATERAL(
    SELECT r.reason_provider_opened_id
    FROM education_provider.reason_provider_opened AS r
    WHERE r.reason_provider_opened_id=s.reason_provider_opened_id
    LIMIT 1
) AS reo ON TRUE
LEFT JOIN LATERAL(
    SELECT r.reason_provider_closed_id
    FROM education_provider.reason_provider_closed AS r
    WHERE r.reason_provider_closed_id=s.reason_provider_closed_id
    LIMIT 1
) AS rec ON TRUE
ON CONFLICT(provider_id) DO UPDATE SET
    provider_status_id = EXCLUDED.provider_status_id,
    open_date = EXCLUDED.open_date,
    close_date = EXCLUDED.close_date,
    reason_provider_opened_id = EXCLUDED.reason_provider_opened_id,
    reason_provider_closed_id = EXCLUDED.reason_provider_closed_id,
    last_changed_date = EXCLUDED.last_changed_date;

CREATE TEMP TABLE source_main_site_fixture ON COMMIT DROP AS
SELECT e.provider_id,
       COALESCE(ms.site_id, gen_random_uuid()) AS site_id,
       COALESCE(ms.address_id, gen_random_uuid()) AS address_id,
       s.main_site_name,
       s.address_line_1,
       s.address_line_2,
       s.address_line_3,
       s.address_town,
       s.address_county,
       s.address_postcode,
       s.address_uprn
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
LEFT JOIN education_provider.site AS ms
  ON EXISTS (
      SELECT 1
      FROM education_provider.provider_to_site AS ets
      WHERE ets.provider_id = e.provider_id
        AND ets.site_id = ms.site_id
        AND ets.is_main_site
  );

INSERT INTO education_provider.address(
    address_id, address_line_1, address_line_2, address_line_3,
    town, county, postcode
)
SELECT address_id, address_line_1, address_line_2, address_line_3,
       address_town, address_county, address_postcode
FROM source_main_site_fixture
ON CONFLICT(address_id) DO UPDATE SET
    address_line_1 = EXCLUDED.address_line_1,
    address_line_2 = EXCLUDED.address_line_2,
    address_line_3 = EXCLUDED.address_line_3,
    town = EXCLUDED.town,
    county = EXCLUDED.county,
    postcode = EXCLUDED.postcode;

INSERT INTO education_provider.site(
    site_id, address_id, site_name, uprn
)
SELECT site_id, address_id, main_site_name,
       NULLIF(address_uprn, '')::bigint
FROM source_main_site_fixture
ON CONFLICT(site_id) DO UPDATE SET
    address_id = EXCLUDED.address_id,
    site_name = EXCLUDED.site_name,
    uprn = EXCLUDED.uprn;

INSERT INTO education_provider.provider_to_site(
    provider_id, site_id, is_main_site
)
SELECT provider_id, site_id, true
FROM source_main_site_fixture
ON CONFLICT(provider_id, site_id) DO UPDATE SET
    is_main_site = EXCLUDED.is_main_site;

INSERT INTO education_provider.capacity_and_pupil_measures(
    provider_id, school_capacity, pupil_count, free_school_meal_measure, census_date
)
SELECT e.provider_id, s.school_capacity, s.pupil_count,
       s.free_school_meal_measure, s.census_date
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
WHERE s.school_capacity IS NOT NULL OR s.pupil_count IS NOT NULL OR s.free_school_meal_measure IS NOT NULL
ON CONFLICT(provider_id) DO UPDATE SET
    school_capacity = EXCLUDED.school_capacity,
    pupil_count = EXCLUDED.pupil_count,
    free_school_meal_measure = EXCLUDED.free_school_meal_measure,
    census_date = EXCLUDED.census_date;

INSERT INTO education_provider.education_admissions_and_provision(
    provider_id, gender_of_entry_type_id, admissions_policy_id,
    boarding_provision_id, nursery_provision_id, sixth_form_provision_id,has_special_classes
)
SELECT e.provider_id,
       s.gender_of_entry_type_id,
       s.admissions_policy_id,
       s.boarding_provision_id,
       s.nursery_provision_id,
       s.sixth_form_provision_id,s.has_special_classes
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
ON CONFLICT(provider_id) DO UPDATE SET
    gender_of_entry_type_id = EXCLUDED.gender_of_entry_type_id,
    admissions_policy_id = EXCLUDED.admissions_policy_id,
    boarding_provision_id = EXCLUDED.boarding_provision_id,
    nursery_provision_id = EXCLUDED.nursery_provision_id,
    sixth_form_provision_id = EXCLUDED.sixth_form_provision_id,has_special_classes=EXCLUDED.has_special_classes;

INSERT INTO education_provider.statutory_age_range(
    education_admissions_and_provision_id, lower_statutory_age, upper_statutory_age
)
SELECT eap.education_admissions_and_provision_id,
       s.lower_statutory_age, s.upper_statutory_age
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
JOIN education_provider.education_admissions_and_provision AS eap
  ON eap.provider_id = e.provider_id
WHERE s.lower_statutory_age IS NOT NULL OR s.upper_statutory_age IS NOT NULL
ON CONFLICT(education_admissions_and_provision_id) DO UPDATE SET
    lower_statutory_age = EXCLUDED.lower_statutory_age,
    upper_statutory_age = EXCLUDED.upper_statutory_age;

INSERT INTO education_provider.specialist_provision(provider_id, specialist_provision_type_id)
SELECT e.provider_id, s.specialist_provision_type_id
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
WHERE s.specialist_provision_type_id IS NOT NULL
ON CONFLICT(provider_id) DO UPDATE SET specialist_provision_type_id = EXCLUDED.specialist_provision_type_id;

INSERT INTO education_provider.resourced_provision(specialist_provision_id, capacity, pupil_count)
SELECT sp.specialist_provision_id, s.resourced_provision_capacity, s.resourced_provision_pupil_count
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
JOIN education_provider.specialist_provision AS sp ON sp.provider_id = e.provider_id
WHERE s.source_specialist_provision_type_code IN ('1','3')
  AND (s.resourced_provision_capacity IS NOT NULL OR s.resourced_provision_pupil_count IS NOT NULL)
ON CONFLICT(specialist_provision_id) DO UPDATE SET
    capacity = EXCLUDED.capacity, pupil_count = EXCLUDED.pupil_count;

INSERT INTO education_provider.sen_unit_provision(specialist_provision_id, capacity, pupil_count)
SELECT sp.specialist_provision_id, s.sen_unit_capacity, s.sen_unit_pupil_count
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
JOIN education_provider.specialist_provision AS sp ON sp.provider_id = e.provider_id
WHERE s.source_specialist_provision_type_code IN ('2','3')
  AND (s.sen_unit_capacity IS NOT NULL OR s.sen_unit_pupil_count IS NOT NULL)
ON CONFLICT(specialist_provision_id) DO UPDATE SET
    capacity = EXCLUDED.capacity, pupil_count = EXCLUDED.pupil_count;

    CREATE TEMP TABLE snapshot_additional_sites ON COMMIT DROP AS
    SELECT s.*, e.provider_id, coalesce(k.site_id, gen_random_uuid()) AS target_site_id,
           coalesce(k.address_id, gen_random_uuid()) AS target_address_id
    FROM etl.establishment_site_stage s JOIN snapshot_changes c USING (urn)
    JOIN education_provider.provider e USING (urn)
    LEFT JOIN etl.establishment_additional_site_key k USING (urn, record_number)
    WHERE s.batch_id = p_batch_id AND c.changed;
    INSERT INTO education_provider.address(address_id, address_line_1, address_line_2,
        address_line_3, town, county, postcode)
    SELECT target_address_id, address_line_1, address_line_2, address_line_3,
        address_town, address_county, address_postcode FROM snapshot_additional_sites
    ON CONFLICT(address_id) DO UPDATE SET address_line_1 = EXCLUDED.address_line_1,
        address_line_2 = EXCLUDED.address_line_2, address_line_3 = EXCLUDED.address_line_3,
        town = EXCLUDED.town, county = EXCLUDED.county, postcode = EXCLUDED.postcode;
    INSERT INTO education_provider.site(site_id, address_id, site_name, uprn)
    SELECT target_site_id, target_address_id, site_name, site_uprn FROM snapshot_additional_sites
    ON CONFLICT(site_id) DO UPDATE SET address_id = EXCLUDED.address_id,
        site_name = EXCLUDED.site_name, uprn = EXCLUDED.uprn;
    INSERT INTO education_provider.provider_to_site(provider_id, site_id, is_main_site)
    SELECT provider_id, target_site_id, false FROM snapshot_additional_sites ON CONFLICT(provider_id,
        site_id) DO NOTHING;
    INSERT INTO etl.establishment_additional_site_key(urn, record_number, site_id, address_id)
    SELECT urn, record_number, target_site_id, target_address_id FROM snapshot_additional_sites ON CONFLICT(urn,
        record_number) DO NOTHING;

    ANALYZE education_provider.provider;
    ANALYZE education_provider.provider_geography;
    ANALYZE education_provider.provider_contact;
    ANALYZE education_provider.provider_lifecycle;
    ANALYZE education_provider.capacity_and_pupil_measures;
    ANALYZE education_provider.education_admissions_and_provision;
    ANALYZE education_provider.statutory_age_range;
    ANALYZE education_provider.specialist_provision;
    ANALYZE education_provider.resourced_provision;
    ANALYZE education_provider.sen_unit_provision;
    ANALYZE education_provider.site;
    ANALYZE education_provider.address;
    ANALYZE education_provider.provider_to_site;
    INSERT INTO etl.establishment_snapshot_state(urn, source_digest, target_digest)
    SELECT c.urn, c.source_digest, etl.establishment_snapshot_target_digest(c.urn) FROM snapshot_changes c WHERE c.changed
    ON CONFLICT(urn) DO UPDATE SET source_digest = EXCLUDED.source_digest, target_digest = EXCLUDED.target_digest;
    INSERT INTO etl.establishment_snapshot_load(batch_id, payload_digest,
        staged_rows, additional_site_rows, reference_rows, inserted_rows,
        updated_rows, unchanged_rows)
    VALUES (p_batch_id, digest, n, ns, nr, ni, nu, nc);
    RETURN QUERY SELECT p_batch_id, 'applied'::text, n, ns, nr, ni, nu, nc;
END;
$snapshot$;
COMMIT;
