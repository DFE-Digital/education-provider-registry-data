-- PostgreSQL target load for the controlled local migration fixture.
-- The PowerShell runner substitutes __FIXTURE_PATH__ with a local path before
-- invoking psql. This avoids Windows drive-letter parsing in psql variables.
-- The source extract is pipe-delimited CSV and has a header row.
--
-- Resolve type, lifecycle, phase and provision classifications from the
-- imported source dictionaries and retained source business codes.
-- Category and academy route are obtained through the detailed type; its source
-- category code must agree with the seeded reference mapping.

BEGIN;
SET LOCAL synchronous_commit = off;

CREATE TEMP TABLE source_provider_fixture (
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
    name text,
    website text,
    telephone_number text,
    status_code text,
    open_date date,
    close_date date,
    reason_opened_code text,
    reason_opened_name text,
    reason_closed_code text,
    reason_closed_name text,
    last_changed_date date,
    source_provider_type_code text,
    source_education_phase_code text,
    school_capacity integer,
    pupil_count integer,
    free_school_meal_measure integer,
    census_date date,
    resourced_provision_capacity integer,
    resourced_provision_pupil_count integer,
    sen_unit_capacity integer,
    sen_unit_pupil_count integer,
    lower_statutory_age integer,
    upper_statutory_age integer,
    gender_of_entry_type_id integer,
    admissions_policy_id integer,
    boarding_provision_id integer,
    nursery_provision_id integer,
    sixth_form_provision_id integer,
    specialist_provision_type_id integer,
    main_site_name text,
    address_line_1 text,
    address_line_2 text,
    address_line_3 text,
    address_town text,
    address_county text,
    address_postcode text,
    address_uprn text,
    source_further_education_type_code text,
    further_education_type_id integer,
    source_section_41_approval_status_code text,
    section_41_approval_status_id integer,
    source_religious_character_code text,
    religious_character_id integer,
    source_religious_ethos_code text,
    religious_ethos_id integer,
    source_diocese_code text,
    source_diocese_id integer,
    source_education_phase text,
    ofsted_link text,
    source_specialist_provision_type_code text,
    source_special_classes_code text,
    has_special_classes boolean,
    source_observed_date date,
    source_provider_type_category_code text,
    source_admissions_policy_code text,
    source_boarding_provision_code text,
    source_nursery_provision_code text,
    source_sixth_form_provision_code text
) ON COMMIT DROP;

\copy source_provider_fixture FROM '__FIXTURE_PATH__' WITH (FORMAT csv, HEADER true, DELIMITER '|', NULL 'NULL')
CREATE UNIQUE INDEX ON source_provider_fixture (urn);
ANALYZE source_provider_fixture;

ALTER TABLE source_provider_fixture
    ADD COLUMN provider_type_id integer,
    ADD COLUMN diocese_id uuid;
UPDATE source_provider_fixture s
SET provider_type_id = t.provider_type_id
FROM education_provider.provider_type t
WHERE t.code = NULLIF(BTRIM(s.source_provider_type_code), '');

UPDATE source_provider_fixture s
SET diocese_id = d.diocese_id
FROM education_provider.diocese d
WHERE d.code = NULLIF(BTRIM(s.source_diocese_code), '');

-- Resolve source-owned classifications from the actual imported dictionaries.
-- Retained source metadata distinguishes an intentional exclusion from a broken
-- source reference. Transform-generated integer hints are never authoritative.
CREATE TEMP TABLE imported_reference_mapping ON COMMIT DROP AS
SELECT j->>'reference_list' AS reference_list,j->>'code' AS code,
       (j->>'included')::boolean AS included
FROM (SELECT notes::jsonb AS payload FROM migration.migration_run
      WHERE run_type='reference-data' AND status='completed'
      ORDER BY completed_at DESC LIMIT 1) r,
     LATERAL jsonb_array_elements(r.payload->'source_rows') j;
CREATE UNIQUE INDEX ON imported_reference_mapping (reference_list, code);
ANALYZE imported_reference_mapping;
\echo Resolving source-owned provider classifications...
DO $$
DECLARE
    r record;
    invalid boolean;
    resolved_map jsonb;
    known_map jsonb;
    missing_map jsonb;
    key_type text;
    value_expression text;
    assignments text := '';
    changes text := '';
BEGIN
    IF NOT EXISTS(SELECT 1 FROM imported_reference_mapping) THEN
        RAISE EXCEPTION 'Load source-owned reference dictionaries before importing education providers';
    END IF;
    FOR r IN SELECT * FROM (VALUES
        ('admissions_policy','admissions_policy_id','source_admissions_policy_code',false),
        ('boarding_provision','boarding_provision_id','source_boarding_provision_code',false),
        ('nursery_provision','nursery_provision_id','source_nursery_provision_code',false),
        ('sixth_form_provision','sixth_form_provision_id','source_sixth_form_provision_code',false),
        ('specialist_provision_type','specialist_provision_type_id','source_specialist_provision_type_code',false),
        ('further_education_type','further_education_type_id','source_further_education_type_code',true),
        ('section_41_approval_status','section_41_approval_status_id','source_section_41_approval_status_code',true),
        ('religious_character','religious_character_id','source_religious_character_code',true),
        ('religious_ethos','religious_ethos_id','source_religious_ethos_code',true),
        ('diocese','diocese_id','source_diocese_code',true)
    ) v(reference_list,key_column,source_column,has_code) LOOP
        -- Resolve each small dictionary once. JSON key lookup avoids a source
        -- self-join and correlated dictionary scans for every education provider.
        EXECUTE format('SELECT
            coalesce(jsonb_object_agg(m.code,to_jsonb(t.%I)),''{}''::jsonb),
            coalesce(jsonb_object_agg(m.code,true),''{}''::jsonb),
            coalesce(jsonb_object_agg(m.code,true) FILTER (WHERE m.included AND t.%I IS NULL),''{}''::jsonb)
            FROM imported_reference_mapping m
            LEFT JOIN education_provider.%I t ON t.code::text=m.code AND m.included
            WHERE m.reference_list=$1',r.key_column,r.key_column,r.reference_list)
            INTO resolved_map,known_map,missing_map USING r.reference_list;
        EXECUTE format('SELECT EXISTS(SELECT 1 FROM source_provider_fixture s
            WHERE nullif(btrim(s.%I),'''') IS NOT NULL AND NOT ($1 ? s.%I))',
            r.source_column,r.source_column) INTO invalid USING known_map;
        IF invalid THEN RAISE EXCEPTION 'Source education provider has a missing dictionary reference: %',r.reference_list; END IF;
        IF missing_map <> '{}'::jsonb THEN
            EXECUTE format('SELECT EXISTS(SELECT 1 FROM source_provider_fixture s WHERE $1 ? s.%I)',r.source_column)
                INTO invalid USING missing_map;
            IF invalid THEN RAISE EXCEPTION 'Included source reference is missing from target: %',r.reference_list; END IF;
        END IF;
        SELECT format_type(atttypid,atttypmod) INTO key_type
        FROM pg_attribute WHERE attrelid='source_provider_fixture'::regclass
          AND attname=r.key_column AND NOT attisdropped;
        value_expression := format('(%L::jsonb ->> s.%I)::%s',resolved_map::text,r.source_column,key_type);
        IF assignments <> '' THEN
            assignments := assignments || ', ';
            changes := changes || ' OR ';
        END IF;
        assignments := assignments || format('%I=%s',r.key_column,value_expression);
        changes := changes || format('s.%I IS DISTINCT FROM %s',r.key_column,value_expression);
    END LOOP;
    EXECUTE 'UPDATE source_provider_fixture s SET ' || assignments || ' WHERE ' || changes;
END $$;
DROP TABLE imported_reference_mapping;
ANALYZE source_provider_fixture;
\echo Source-owned provider classifications resolved.

-- Resolve the type before replay filtering so an unsupported code cannot be
-- silently discarded as an older source observation.
DO $$
DECLARE
    invalid_types text;
BEGIN
    SELECT string_agg(format('%s (code %s)', s.urn,
               coalesce(NULLIF(BTRIM(s.source_provider_type_code), ''), 'missing')), ', ' ORDER BY s.urn)
    INTO invalid_types
    FROM source_provider_fixture s
    WHERE s.provider_type_id IS NULL;
    IF invalid_types IS NOT NULL THEN
        RAISE EXCEPTION 'Provider type code is missing or unsupported for %. Review the source code and seeded type mapping.', invalid_types;
    END IF;
END;
$$;

-- Reference identities resolve by business code, independently of source row IDs.
ALTER TABLE source_provider_fixture
    ADD COLUMN provider_status_id integer,
    ADD COLUMN education_phase_id integer,
    ADD COLUMN reason_provider_opened_id integer,
    ADD COLUMN reason_provider_closed_id integer;
UPDATE source_provider_fixture s SET provider_status_id=r.provider_status_id
FROM education_provider.provider_status r WHERE r.code::text=NULLIF(BTRIM(s.status_code),'');
UPDATE source_provider_fixture s SET education_phase_id=r.education_phase_id
FROM education_provider.education_phase r WHERE r.code::text=NULLIF(BTRIM(s.source_education_phase_code),'');
UPDATE source_provider_fixture s SET reason_provider_opened_id=r.reason_provider_opened_id
FROM education_provider.reason_provider_opened r WHERE r.code=NULLIF(BTRIM(s.reason_opened_code),'');
UPDATE source_provider_fixture s SET reason_provider_closed_id=r.reason_provider_closed_id
FROM education_provider.reason_provider_closed r WHERE r.code=NULLIF(BTRIM(s.reason_closed_code),'');
DO $$
DECLARE invalid_codes text;
BEGIN
    SELECT string_agg(urn::text, ', ' ORDER BY urn) INTO invalid_codes
    FROM source_provider_fixture s
    JOIN education_provider.provider_type t USING(provider_type_id)
    JOIN education_provider.provider_type_category c USING(provider_type_category_id)
    WHERE s.provider_status_id IS NULL
       OR (NULLIF(BTRIM(s.source_education_phase_code),'') IS NOT NULL
           AND BTRIM(s.source_education_phase_code) NOT IN ('0','9') AND s.education_phase_id IS NULL)
       OR (NULLIF(BTRIM(s.reason_opened_code),'') IS NOT NULL
           AND BTRIM(s.reason_opened_code) NOT IN ('00','13','99') AND s.reason_provider_opened_id IS NULL)
       OR (NULLIF(BTRIM(s.reason_closed_code),'') IS NOT NULL
           AND BTRIM(s.reason_closed_code) NOT IN ('00','99') AND s.reason_provider_closed_id IS NULL)
       OR NULLIF(BTRIM(s.source_provider_type_category_code),'') IS DISTINCT FROM c.code::text;
    IF invalid_codes IS NOT NULL THEN
        RAISE EXCEPTION 'Missing, unsupported or conflicting status, education phase, lifecycle reason or type-group code for URN %.',invalid_codes;
    END IF;
END $$;

SELECT pg_advisory_xact_lock(hashtextextended('council-maintenance-transition',0));
DELETE FROM source_provider_fixture s
WHERE NOT migration.allow_provider_replay(s.urn,s.source_observed_date,to_jsonb(s));

-- Geography reference data must be loaded before education provider geography. Do
-- not silently turn a supplied BAU GOR code into a missing target relation.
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
        RAISE EXCEPTION 'Provider fixture contains a GOR code absent from education_provider.government_office_region';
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
        RAISE EXCEPTION 'Provider fixture contains a District Administrative code absent from education_provider.district_administrative';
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
        RAISE EXCEPTION 'Provider fixture contains an Administrative Ward code absent from education_provider.administrative_ward';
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
        RAISE EXCEPTION 'Provider fixture contains a Parliamentary Constituency code absent from education_provider.parliamentary_constituency';
    END IF;
    IF EXISTS (SELECT 1 FROM source_provider_fixture AS s LEFT JOIN education_provider.lsoa AS l ON l.code = NULLIF(BTRIM(s.lsoa_code), '') WHERE NULLIF(BTRIM(s.lsoa_code), '') IS NOT NULL AND BTRIM(s.lsoa_code) <> '0' AND l.id IS NULL) THEN
        RAISE EXCEPTION 'Provider fixture contains an LSOA code absent from education_provider.lsoa';
    END IF;
    IF EXISTS (SELECT 1 FROM source_provider_fixture AS s LEFT JOIN education_provider.msoa AS m ON m.code = NULLIF(BTRIM(s.msoa_code), '') WHERE NULLIF(BTRIM(s.msoa_code), '') IS NOT NULL AND BTRIM(s.msoa_code) <> '0' AND m.id IS NULL) THEN
        RAISE EXCEPTION 'Provider fixture contains an MSOA code absent from education_provider.msoa';
    END IF;
    IF EXISTS (SELECT 1 FROM source_provider_fixture AS s LEFT JOIN education_provider.urban_rural AS ur ON ur.code = NULLIF(BTRIM(s.urban_rural_code), '') WHERE NULLIF(BTRIM(s.urban_rural_code), '') IS NOT NULL AND BTRIM(s.urban_rural_code) <> '0' AND ur.id IS NULL) THEN
        RAISE EXCEPTION 'Provider fixture contains an urban/rural code absent from education_provider.urban_rural';
    END IF;
END;
$$;

-- Fail on any value the transform could not map, rather than loading a
-- default. Education provider type code/ID consistency was checked above.
DO $$
DECLARE
    unmapped text;
BEGIN
    SELECT string_agg(urn::text, ', ' ORDER BY urn) INTO unmapped
    FROM source_provider_fixture
    WHERE source_special_classes_code IS NOT NULL
      AND source_special_classes_code NOT IN ('0','9') AND has_special_classes IS NULL;
    IF unmapped IS NOT NULL THEN
        RAISE EXCEPTION 'Specialist provision or special classes could not be mapped for URN %.', unmapped;
    END IF;
END;
$$;

INSERT INTO education_provider.provider (
    urn, provider_number, ukprn, name,
    provider_type_id, education_phase_id,
    further_education_type_id, section_41_approval_status_id,
    religious_character_id, religious_ethos_id, diocese_id, ofsted_link
)
SELECT
    s.urn,
    s.provider_number,
    s.ukprn,
    s.name,
    s.provider_type_id,
    s.education_phase_id,
    s.further_education_type_id,
    s.section_41_approval_status_id,
    s.religious_character_id,
    s.religious_ethos_id,
    s.diocese_id,
    NULLIF(BTRIM(s.ofsted_link), '')
FROM source_provider_fixture AS s
ON CONFLICT (urn) DO UPDATE SET
    provider_number = EXCLUDED.provider_number,
    ukprn = EXCLUDED.ukprn,
    name = EXCLUDED.name,
    provider_type_id = EXCLUDED.provider_type_id,
    education_phase_id = EXCLUDED.education_phase_id,
    further_education_type_id = EXCLUDED.further_education_type_id,
    section_41_approval_status_id = EXCLUDED.section_41_approval_status_id,
    religious_character_id = EXCLUDED.religious_character_id,
    religious_ethos_id = EXCLUDED.religious_ethos_id,
    diocese_id = EXCLUDED.diocese_id,
    ofsted_link = EXCLUDED.ofsted_link;

-- Geography is an optional owned substructure. A missing, blank or zero
-- source local-authority code means that no local-authority relationship is
-- recorded, rather than creating a sentinel authority record.
DELETE FROM education_provider.provider_geography AS eg
USING source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
WHERE eg.provider_id = e.provider_id;

INSERT INTO education_provider.provider_geography (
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
WHERE (NULLIF(BTRIM(s.local_authority_code), '') IS NOT NULL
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
ON CONFLICT (provider_id) DO UPDATE SET
    local_authority_area_id = EXCLUDED.local_authority_area_id,
    government_office_region_id = EXCLUDED.government_office_region_id,
    district_administrative_id = EXCLUDED.district_administrative_id,
    administrative_ward_id = EXCLUDED.administrative_ward_id,
    parliamentary_constituency_id = EXCLUDED.parliamentary_constituency_id,
    lsoa_id = EXCLUDED.lsoa_id,
    msoa_id = EXCLUDED.msoa_id,
    urban_rural_id = EXCLUDED.urban_rural_id;

INSERT INTO education_provider.provider_contact (provider_id, website, telephone_number)
SELECT e.provider_id,
       NULLIF(BTRIM(s.website), ''),
       NULLIF(BTRIM(s.telephone_number), '')
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
WHERE NULLIF(BTRIM(s.website), '') IS NOT NULL
   OR NULLIF(BTRIM(s.telephone_number), '') IS NOT NULL
ON CONFLICT (provider_id) DO UPDATE SET
    website = EXCLUDED.website,
   telephone_number = EXCLUDED.telephone_number;

INSERT INTO education_provider.provider_lifecycle (
    provider_id, provider_status_id, open_date, close_date,
    reason_provider_opened_id, reason_provider_closed_id, last_changed_date
)
SELECT e.provider_id,
       s.provider_status_id,
       s.open_date,
       s.close_date,
       s.reason_provider_opened_id,
       s.reason_provider_closed_id,
       s.last_changed_date
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
ON CONFLICT (provider_id) DO UPDATE SET
    provider_status_id = EXCLUDED.provider_status_id,
    open_date = EXCLUDED.open_date,
    close_date = EXCLUDED.close_date,
    reason_provider_opened_id = EXCLUDED.reason_provider_opened_id,
    reason_provider_closed_id = EXCLUDED.reason_provider_closed_id,
    last_changed_date = EXCLUDED.last_changed_date;

CREATE TEMP TABLE source_main_site_fixture AS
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
LEFT JOIN education_provider.provider_to_site AS ets
  ON ets.provider_id=e.provider_id AND ets.is_main_site
LEFT JOIN education_provider.site AS ms ON ms.site_id=ets.site_id;

INSERT INTO education_provider.address (
    address_id, address_line_1, address_line_2, address_line_3,
    town, county, postcode
)
SELECT address_id, address_line_1, address_line_2, address_line_3,
       address_town, address_county, address_postcode
FROM source_main_site_fixture
ON CONFLICT (address_id) DO UPDATE SET
    address_line_1 = EXCLUDED.address_line_1,
    address_line_2 = EXCLUDED.address_line_2,
    address_line_3 = EXCLUDED.address_line_3,
    town = EXCLUDED.town,
    county = EXCLUDED.county,
    postcode = EXCLUDED.postcode;

-- Keep the address reusable: Site owns the reference to Address.
INSERT INTO education_provider.site (
    site_id, address_id, site_name, uprn
)
SELECT site_id, address_id, main_site_name,
       NULLIF(address_uprn, '')::bigint
FROM source_main_site_fixture
ON CONFLICT (site_id) DO UPDATE SET
    address_id = EXCLUDED.address_id,
    site_name = EXCLUDED.site_name,
    uprn = EXCLUDED.uprn;

INSERT INTO education_provider.provider_to_site (
    provider_id, site_id, is_main_site
)
SELECT provider_id, site_id, true
FROM source_main_site_fixture
ON CONFLICT (provider_id, site_id) DO UPDATE SET
    is_main_site = EXCLUDED.is_main_site;

INSERT INTO education_provider.capacity_and_pupil_measures (
    provider_id, school_capacity, pupil_count, free_school_meal_measure, census_date
)
SELECT e.provider_id, s.school_capacity, s.pupil_count,
       s.free_school_meal_measure, s.census_date
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
WHERE s.school_capacity IS NOT NULL OR s.pupil_count IS NOT NULL OR s.free_school_meal_measure IS NOT NULL
ON CONFLICT (provider_id) DO UPDATE SET
    school_capacity = EXCLUDED.school_capacity,
    pupil_count = EXCLUDED.pupil_count,
    free_school_meal_measure = EXCLUDED.free_school_meal_measure,
    census_date = EXCLUDED.census_date;

INSERT INTO education_provider.education_admissions_and_provision (
    provider_id, gender_of_entry_type_id, admissions_policy_id,
    boarding_provision_id, nursery_provision_id, sixth_form_provision_id, has_special_classes
)
SELECT e.provider_id,
       s.gender_of_entry_type_id,
       s.admissions_policy_id,
       s.boarding_provision_id,
       s.nursery_provision_id,
       s.sixth_form_provision_id,
       s.has_special_classes
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
ON CONFLICT (provider_id) DO UPDATE SET
    gender_of_entry_type_id = EXCLUDED.gender_of_entry_type_id,
    admissions_policy_id = EXCLUDED.admissions_policy_id,
    boarding_provision_id = EXCLUDED.boarding_provision_id,
    nursery_provision_id = EXCLUDED.nursery_provision_id,
    sixth_form_provision_id = EXCLUDED.sixth_form_provision_id,
    has_special_classes = EXCLUDED.has_special_classes;

INSERT INTO education_provider.statutory_age_range (
    education_admissions_and_provision_id, lower_statutory_age, upper_statutory_age
)
SELECT eap.education_admissions_and_provision_id,
       s.lower_statutory_age, s.upper_statutory_age
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
JOIN education_provider.education_admissions_and_provision AS eap
  ON eap.provider_id = e.provider_id
WHERE s.lower_statutory_age IS NOT NULL OR s.upper_statutory_age IS NOT NULL
ON CONFLICT (education_admissions_and_provision_id) DO UPDATE SET
    lower_statutory_age = EXCLUDED.lower_statutory_age,
    upper_statutory_age = EXCLUDED.upper_statutory_age;

-- Specialist provision type: 1 resourced provision, 2 SEN unit, 3 both.
-- Clear the previous classification and remove obsolete measure blocks on
-- replay. The existing parent ID remains stable when provision changes.
UPDATE education_provider.specialist_provision sp
SET specialist_provision_type_id=s.specialist_provision_type_id
FROM source_provider_fixture s
JOIN education_provider.provider e ON e.urn=s.urn
WHERE sp.provider_id=e.provider_id;

DELETE FROM education_provider.resourced_provision r
USING education_provider.specialist_provision sp, education_provider.provider e,
      source_provider_fixture s
WHERE r.specialist_provision_id=sp.specialist_provision_id
  AND sp.provider_id=e.provider_id AND e.urn=s.urn
  AND (s.specialist_provision_type_id IS NULL
       OR s.specialist_provision_type_id NOT IN (1,3)
       OR (s.resourced_provision_capacity IS NULL AND s.resourced_provision_pupil_count IS NULL));

DELETE FROM education_provider.sen_unit_provision u
USING education_provider.specialist_provision sp, education_provider.provider e,
      source_provider_fixture s
WHERE u.specialist_provision_id=sp.specialist_provision_id
  AND sp.provider_id=e.provider_id AND e.urn=s.urn
  AND (s.specialist_provision_type_id IS NULL
       OR s.specialist_provision_type_id NOT IN (2,3)
       OR (s.sen_unit_capacity IS NULL AND s.sen_unit_pupil_count IS NULL));

INSERT INTO education_provider.specialist_provision (provider_id, specialist_provision_type_id)
SELECT e.provider_id, s.specialist_provision_type_id
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
WHERE s.specialist_provision_type_id IS NOT NULL
ON CONFLICT (provider_id) DO UPDATE SET specialist_provision_type_id = EXCLUDED.specialist_provision_type_id;

INSERT INTO education_provider.resourced_provision (specialist_provision_id, capacity, pupil_count)
SELECT sp.specialist_provision_id, s.resourced_provision_capacity, s.resourced_provision_pupil_count
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
JOIN education_provider.specialist_provision AS sp ON sp.provider_id = e.provider_id
WHERE s.specialist_provision_type_id IN (1, 3)
  AND (s.resourced_provision_capacity IS NOT NULL OR s.resourced_provision_pupil_count IS NOT NULL)
ON CONFLICT (specialist_provision_id) DO UPDATE SET
    capacity = EXCLUDED.capacity, pupil_count = EXCLUDED.pupil_count;

INSERT INTO education_provider.sen_unit_provision (specialist_provision_id, capacity, pupil_count)
SELECT sp.specialist_provision_id, s.sen_unit_capacity, s.sen_unit_pupil_count
FROM source_provider_fixture AS s
JOIN education_provider.provider AS e ON e.urn = s.urn
JOIN education_provider.specialist_provision AS sp ON sp.provider_id = e.provider_id
WHERE s.specialist_provision_type_id IN (2, 3)
  AND (s.sen_unit_capacity IS NOT NULL OR s.sen_unit_pupil_count IS NOT NULL)
ON CONFLICT (specialist_provision_id) DO UPDATE SET
    capacity = EXCLUDED.capacity, pupil_count = EXCLUDED.pupil_count;

COMMIT;
