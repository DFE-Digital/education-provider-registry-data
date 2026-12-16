-- Install validation and apply functions to load valid providers while retaining rejected rows and optional-detail issues.
BEGIN;
CREATE INDEX IF NOT EXISTS ix_establishment_reference_batch_code
    ON etl.establishment_reference_stage(batch_id, kind, code);
CREATE TABLE IF NOT EXISTS etl.establishment_snapshot_rejection(
    batch_id text NOT NULL,
    urn integer NOT NULL,
    reasons text[] NOT NULL,
    recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY(batch_id, urn)
);

CREATE TABLE IF NOT EXISTS etl.establishment_snapshot_detail_issue (
    batch_id text NOT NULL,
    urn integer NOT NULL,
    section text NOT NULL,
    action text NOT NULL CHECK (action IN ('normalised', 'quarantined')),
    reasons text[] NOT NULL,
    source_values jsonb NOT NULL,
    loaded_values jsonb NOT NULL,
    recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (batch_id, urn, section)
);

CREATE OR REPLACE FUNCTION etl.establishment_optional_detail_issues(s etl.establishment_snapshot_stage)
RETURNS TABLE(section text, action text, reasons text[], source_values jsonb, loaded_values jsonb)
LANGUAGE sql IMMUTABLE ROWS 5 SET search_path = pg_catalog AS $$
    SELECT 'local_authority', 'normalised', ARRAY['zero_local_authority_code'],
        jsonb_build_object('local_authority_code',s.local_authority_code),
        jsonb_build_object('local_authority_code','0')
    WHERE btrim(s.local_authority_code) ~ '^0+$' AND s.local_authority_code IS DISTINCT FROM '0'
    UNION ALL
    SELECT 'statutory_age_range', 'quarantined', q.reasons,
        jsonb_build_object('lower_statutory_age',s.lower_statutory_age,'upper_statutory_age',s.upper_statutory_age),
        jsonb_build_object('lower_statutory_age',NULL,'upper_statutory_age',NULL)
    FROM LATERAL (SELECT array_remove(ARRAY[
        CASE WHEN (s.lower_statutory_age IS NULL) <> (s.upper_statutory_age IS NULL) THEN 'incomplete_statutory_age_range' END,
        CASE WHEN s.upper_statutory_age < s.lower_statutory_age THEN 'reversed_statutory_age_range' END
    ],NULL) AS reasons) q WHERE cardinality(q.reasons)>0
    UNION ALL
    SELECT 'pupil_measures', 'quarantined', ARRAY['negative_pupil_measure'],
        jsonb_build_object('school_capacity',s.school_capacity,'pupil_count',s.pupil_count,'free_school_meal_measure',s.free_school_meal_measure),
        jsonb_build_object('school_capacity',CASE WHEN s.school_capacity>=0 THEN s.school_capacity END,
                          'pupil_count',CASE WHEN s.pupil_count>=0 THEN s.pupil_count END,
                          'free_school_meal_measure',CASE WHEN s.free_school_meal_measure>=0 THEN s.free_school_meal_measure END)
    WHERE s.school_capacity<0 OR s.pupil_count<0 OR s.free_school_meal_measure<0
    UNION ALL
    SELECT 'resourced_provision', 'quarantined', q.reasons,
        jsonb_build_object('resourced_provision_capacity',s.resourced_provision_capacity,'resourced_provision_pupil_count',s.resourced_provision_pupil_count),
        jsonb_build_object('resourced_provision_capacity',NULL,'resourced_provision_pupil_count',NULL)
    FROM LATERAL (SELECT array_remove(ARRAY[
        CASE WHEN s.resourced_provision_capacity IS NULL AND s.resourced_provision_pupil_count IS NULL THEN 'missing_resourced_measures' END,
        CASE WHEN s.resourced_provision_capacity<0 OR s.resourced_provision_pupil_count<0 THEN 'negative_resourced_measure' END,
        CASE WHEN s.resourced_provision_pupil_count>s.resourced_provision_capacity THEN 'resourced_pupils_above_target_capacity' END
    ],NULL) AS reasons) q WHERE s.source_specialist_provision_type_code IN ('1','3') AND cardinality(q.reasons)>0
    UNION ALL
    SELECT 'sen_unit_provision', 'quarantined', q.reasons,
        jsonb_build_object('sen_unit_capacity',s.sen_unit_capacity,'sen_unit_pupil_count',s.sen_unit_pupil_count),
        jsonb_build_object('sen_unit_capacity',NULL,'sen_unit_pupil_count',NULL)
    FROM LATERAL (SELECT array_remove(ARRAY[
        CASE WHEN s.sen_unit_capacity IS NULL AND s.sen_unit_pupil_count IS NULL THEN 'missing_sen_measures' END,
        CASE WHEN s.sen_unit_capacity<0 OR s.sen_unit_pupil_count<0 THEN 'negative_sen_measure' END
    ],NULL) AS reasons) q WHERE s.source_specialist_provision_type_code IN ('2','3') AND cardinality(q.reasons)>0;
$$;

CREATE OR REPLACE FUNCTION etl.normalise_establishment_snapshot(s etl.establishment_snapshot_stage)
RETURNS etl.establishment_snapshot_stage
LANGUAGE plpgsql STABLE SET search_path = pg_catalog AS $$
DECLARE
    adjusted etl.establishment_snapshot_stage := s;
    issue record;
BEGIN
    FOR issue IN SELECT i.loaded_values FROM etl.establishment_optional_detail_issues(s) i LOOP
        adjusted := jsonb_populate_record(adjusted,issue.loaded_values);
    END LOOP;
    adjusted := jsonb_populate_record(adjusted,jsonb_build_object(
        'provider_type_id',(SELECT to_jsonb(t.provider_type_id) FROM education_provider.provider_type t
            JOIN etl.establishment_reference_stage r ON r.kind='provider_type' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_provider_type_code),'')
              AND etl.source_reference_included(r)),
        'education_phase_id',(SELECT to_jsonb(t.education_phase_id) FROM education_provider.education_phase t
            JOIN etl.establishment_reference_stage r ON r.kind='education_phase' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_education_phase_code),'')
              AND etl.source_reference_included(r)),
        'gender_of_entry_type_id',(SELECT to_jsonb(t.gender_of_entry_type_id) FROM education_provider.gender_of_entry_type t
            JOIN etl.establishment_reference_stage r ON r.kind='gender_of_entry_type' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_gender_code),'')
              AND etl.source_reference_included(r)),
        'provider_status_id',(SELECT to_jsonb(t.provider_status_id) FROM education_provider.provider_status t
            JOIN etl.establishment_reference_stage r ON r.kind='provider_status' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_provider_status_code),'')
              AND etl.source_reference_included(r)),
        'reason_provider_opened_id',(SELECT to_jsonb(t.reason_provider_opened_id) FROM education_provider.reason_provider_opened t
            JOIN etl.establishment_reference_stage r ON r.kind='reason_provider_opened' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_reason_provider_opened_code),'')
              AND etl.source_reference_included(r)),
        'reason_provider_closed_id',(SELECT to_jsonb(t.reason_provider_closed_id) FROM education_provider.reason_provider_closed t
            JOIN etl.establishment_reference_stage r ON r.kind='reason_provider_closed' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_reason_provider_closed_code),'')
              AND etl.source_reference_included(r)),
        'admissions_policy_id',(SELECT to_jsonb(t.admissions_policy_id) FROM education_provider.admissions_policy t
            JOIN etl.establishment_reference_stage r ON r.kind='admissions_policy' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_admissions_policy_code),'')
              AND etl.source_reference_included(r)),
        'boarding_provision_id',(SELECT to_jsonb(t.boarding_provision_id) FROM education_provider.boarding_provision t
            JOIN etl.establishment_reference_stage r ON r.kind='boarding_provision' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_boarding_provision_code),'')
              AND etl.source_reference_included(r)),
        'nursery_provision_id',(SELECT to_jsonb(t.nursery_provision_id) FROM education_provider.nursery_provision t
            JOIN etl.establishment_reference_stage r ON r.kind='nursery_provision' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_nursery_provision_code),'')
              AND etl.source_reference_included(r)),
        'sixth_form_provision_id',(SELECT to_jsonb(t.sixth_form_provision_id) FROM education_provider.sixth_form_provision t
            JOIN etl.establishment_reference_stage r ON r.kind='sixth_form_provision' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_sixth_form_provision_code),'')
              AND etl.source_reference_included(r)),
        'specialist_provision_type_id',(SELECT to_jsonb(t.specialist_provision_type_id) FROM education_provider.specialist_provision_type t
            JOIN etl.establishment_reference_stage r ON r.kind='specialist_provision_type' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_specialist_provision_type_code),'')
              AND etl.source_reference_included(r)),
        'further_education_type_id',(SELECT to_jsonb(t.further_education_type_id) FROM education_provider.further_education_type t
            JOIN etl.establishment_reference_stage r ON r.kind='further_education_type' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_further_education_type_code),'')
              AND etl.source_reference_included(r)),
        'section_41_approval_status_id',(SELECT to_jsonb(t.section_41_approval_status_id) FROM education_provider.section_41_approval_status t
            JOIN etl.establishment_reference_stage r ON r.kind='section_41_approval_status' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_section_41_approval_status_code),'')
              AND etl.source_reference_included(r)),
        'religious_character_id',(SELECT to_jsonb(t.religious_character_id) FROM education_provider.religious_character t
            JOIN etl.establishment_reference_stage r ON r.kind='religious_character' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_religious_character_code),'')
              AND etl.source_reference_included(r)),
        'religious_ethos_id',(SELECT to_jsonb(t.religious_ethos_id) FROM education_provider.religious_ethos t
            JOIN etl.establishment_reference_stage r ON r.kind='religious_ethos' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_religious_ethos_code),'')
              AND etl.source_reference_included(r)),
        'diocese_id',(SELECT to_jsonb(t.diocese_id) FROM education_provider.diocese t
            JOIN etl.establishment_reference_stage r ON r.kind='diocese' AND r.code=t.code::text
            WHERE r.batch_id=coalesce(s.reference_batch_id,s.batch_id) AND r.code=nullif(btrim(s.source_diocese_code),'')
              AND etl.source_reference_included(r))
    ));
    RETURN adjusted;
END;
$$;

CREATE OR REPLACE FUNCTION etl.apply_valid_establishment_snapshot(
    p_batch_id text, p_expected_rows integer, p_expected_references integer, p_reference_batch_id text,
    p_allow_empty boolean
) RETURNS TABLE (batch_id text, status text, staged_rows integer, rejected_rows integer,
    inserted_rows integer, updated_rows integer, unchanged_rows integer)
LANGUAGE plpgsql AS $$
DECLARE
    valid_batch text := p_batch_id || ':valid';
    n integer;
    rejected integer;
    nr integer;
    columns_sql text;
    select_columns_sql text;
    result record;
    empty_digest text;
    saved_digest text;
BEGIN
    PERFORM etl.assert_bau_load_lock(p_batch_id::uuid);
    LOCK TABLE etl.establishment_snapshot_stage, etl.establishment_reference_stage,
        etl.establishment_site_stage IN SHARE ROW EXCLUSIVE MODE;
    ANALYZE etl.establishment_snapshot_stage;
    ANALYZE etl.establishment_reference_stage;
    SELECT count(*) INTO n FROM etl.establishment_snapshot_stage s WHERE s.batch_id = p_batch_id;
    IF p_batch_id IS NULL OR length(valid_batch) > 128 OR p_expected_rows IS NULL
        OR n <> p_expected_rows OR (n = 0 AND p_allow_empty IS NOT TRUE) THEN
        RAISE EXCEPTION 'Invalid batch or unexpected staged row count';
    END IF;
    IF EXISTS (SELECT 1 FROM etl.establishment_snapshot_stage s WHERE s.batch_id = p_batch_id AND s.urn IS NULL)
       OR EXISTS (SELECT 1 FROM etl.establishment_snapshot_stage s WHERE s.batch_id = p_batch_id GROUP BY s.urn HAVING count(*) > 1) THEN
        RAISE EXCEPTION 'Missing or duplicate URNs require batch correction';
    END IF;
    IF EXISTS (SELECT 1 FROM etl.establishment_site_stage s WHERE s.batch_id = p_batch_id) THEN
        RAISE EXCEPTION 'This test-load adapter supports batches without additional sites only';
    END IF;
    SELECT count(*) INTO nr FROM etl.establishment_reference_stage s WHERE s.batch_id = p_reference_batch_id;
    IF p_expected_references IS NULL OR nr <> p_expected_references THEN
        RAISE EXCEPTION 'Unexpected reference row count';
    END IF;

    IF p_reference_batch_id=p_batch_id OR p_allow_empty IS NOT TRUE THEN
        PERFORM etl.import_establishment_references(p_reference_batch_id);
    END IF;
    UPDATE etl.establishment_snapshot_stage s SET reference_batch_id=p_reference_batch_id WHERE s.batch_id=p_batch_id;

    DELETE FROM etl.establishment_snapshot_rejection r WHERE r.batch_id = p_batch_id;
    INSERT INTO etl.establishment_snapshot_rejection(batch_id, urn, reasons)
    SELECT p_batch_id, s.urn, q.reasons
    FROM etl.establishment_snapshot_stage original
    CROSS JOIN LATERAL etl.normalise_establishment_snapshot(original) s
    CROSS JOIN LATERAL(
        SELECT array_remove(ARRAY[
            CASE WHEN s.urn NOT BETWEEN 1 AND 999999 THEN 'invalid_urn' END,
            CASE WHEN s.name IS NULL OR btrim(s.name)='' THEN 'missing_name' END,
            CASE WHEN s.provider_status_id IS NULL OR s.source_provider_status_code NOT IN ('1','2','3')
                THEN 'unmapped_or_out_of_scope_status' END,
            CASE WHEN s.provider_type_id IS NULL THEN 'missing_provider_type' END,
            CASE WHEN NOT EXISTS(SELECT FROM education_provider.provider_type t
                JOIN education_provider.provider_type_category c USING(provider_type_category_id)
                WHERE t.provider_type_id=s.provider_type_id AND c.code::text=s.source_provider_type_category_code)
                THEN 'conflicting_type_category' END,
            CASE WHEN nullif(btrim(s.source_special_classes_code),'') IS NOT NULL
                AND s.source_special_classes_code NOT IN ('0','1','2','9') THEN 'unmapped_special_classes' END,
            CASE WHEN EXISTS(SELECT FROM (VALUES ('provider_type','provider_type_id','source_provider_type_code'),
                ('education_phase','education_phase_id','source_education_phase_code'),
                ('gender_of_entry_type','gender_of_entry_type_id','source_gender_code'),
                ('provider_status','provider_status_id','source_provider_status_code'),
                ('reason_provider_opened','reason_provider_opened_id','source_reason_provider_opened_code'),
                ('reason_provider_closed','reason_provider_closed_id','source_reason_provider_closed_code'),
                ('admissions_policy','admissions_policy_id','source_admissions_policy_code'),
                ('boarding_provision','boarding_provision_id','source_boarding_provision_code'),
                ('nursery_provision','nursery_provision_id','source_nursery_provision_code'),
                ('sixth_form_provision','sixth_form_provision_id','source_sixth_form_provision_code'),
                ('specialist_provision_type','specialist_provision_type_id','source_specialist_provision_type_code'),
                ('further_education_type','further_education_type_id','source_further_education_type_code'),
                ('section_41_approval_status','section_41_approval_status_id','source_section_41_approval_status_code'),
                ('religious_character','religious_character_id','source_religious_character_code'),
                ('religious_ethos','religious_ethos_id','source_religious_ethos_code'),
                ('diocese','diocese_id','source_diocese_code')) v(kind,key_column,source_column)
                LEFT JOIN etl.establishment_reference_stage r ON r.batch_id=p_reference_batch_id
                    AND r.kind=v.kind AND r.code=nullif(btrim(to_jsonb(s)->>v.source_column),'')
                WHERE nullif(btrim(to_jsonb(s)->>v.source_column),'') IS NOT NULL
                  AND (r.code IS NULL OR (etl.source_reference_included(r) AND to_jsonb(s)->>v.key_column IS NULL)))
                THEN 'missing_dictionary_reference' END,
            CASE WHEN s.ukprn NOT BETWEEN 10000000 AND 99999999 THEN 'invalid_ukprn' END,
            CASE WHEN s.provider_number NOT BETWEEN 1 AND 9999 THEN 'invalid_provider_number' END,
            CASE WHEN s.close_date < s.open_date THEN 'close_before_open' END,
            CASE WHEN EXISTS (
                SELECT 1 FROM(VALUES
                    ('local_authority_area', s.local_authority_code), ('government_office_region',
                        s.government_office_region_code),
                    ('district_administrative', s.district_administrative_code), ('administrative_ward',
                        s.administrative_ward_code),
                    ('parliamentary_constituency', s.parliamentary_constituency_code), ('lsoa', s.lsoa_code),
                    ('msoa', s.msoa_code), ('urban_rural', s.urban_rural_code)
                ) v(kind, code)
                WHERE nullif(btrim(v.code), '') IS NOT NULL AND btrim(v.code) <> '0'
                    AND NOT EXISTS (SELECT 1 FROM etl.establishment_reference_stage r
                        WHERE r.batch_id = p_reference_batch_id AND r.kind = v.kind AND r.code = btrim(v.code)
                            AND etl.source_reference_included(r))
            ) THEN 'missing_geography_reference' END
        ], NULL) AS reasons
    ) q
    WHERE original.batch_id = p_batch_id AND cardinality(q.reasons) > 0;
    GET DIAGNOSTICS rejected = ROW_COUNT;
    ANALYZE etl.establishment_snapshot_rejection;
    IF n = rejected AND p_allow_empty IS NOT TRUE THEN RAISE EXCEPTION 'No valid providers to apply';
    END IF;

    SELECT string_agg(quote_ident(a.attname), ',' ORDER BY a.attnum),
           string_agg(format('s.%I',a.attname), ',' ORDER BY a.attnum) INTO columns_sql,select_columns_sql
    FROM pg_attribute a WHERE a.attrelid = 'etl.establishment_snapshot_stage'::regclass
        AND a.attnum > 0 AND NOT a.attisdropped AND a.attname NOT IN ('staging_id', 'received_at', 'batch_id');
    DELETE FROM etl.establishment_snapshot_stage s WHERE s.batch_id = valid_batch;
    EXECUTE format('INSERT INTO etl.establishment_snapshot_stage(batch_id,%s) SELECT $2,%s FROM etl.establishment_snapshot_stage original CROSS JOIN LATERAL etl.normalise_establishment_snapshot(original) s WHERE original.batch_id=$1 AND NOT EXISTS(SELECT 1 FROM etl.establishment_snapshot_rejection r WHERE r.batch_id=$1 AND r.urn=original.urn)',
        columns_sql, select_columns_sql)
        USING p_batch_id, valid_batch;
    ANALYZE etl.establishment_snapshot_stage;
    DELETE FROM etl.establishment_snapshot_detail_issue i WHERE i.batch_id=p_batch_id;
    INSERT INTO etl.establishment_snapshot_detail_issue(batch_id,urn,section,action,reasons,source_values,loaded_values)
    SELECT p_batch_id,s.urn,i.section,i.action,i.reasons,i.source_values,i.loaded_values
    FROM etl.establishment_snapshot_stage s
    CROSS JOIN LATERAL etl.establishment_optional_detail_issues(s) i
    WHERE s.batch_id=p_batch_id AND NOT EXISTS (
        SELECT 1 FROM etl.establishment_snapshot_rejection r WHERE r.batch_id=p_batch_id AND r.urn=s.urn
    );
    ANALYZE etl.establishment_snapshot_detail_issue;
    DELETE FROM etl.establishment_reference_stage s WHERE s.batch_id = valid_batch;
    INSERT INTO etl.establishment_reference_stage
    SELECT valid_batch,s.kind,s.code,s.name,s.jurisdiction_name,s.archived,s.group_code
    FROM etl.establishment_reference_stage s WHERE s.batch_id=p_reference_batch_id
        AND (p_allow_empty IS NOT TRUE OR p_reference_batch_id=p_batch_id);
    GET DIAGNOSTICS nr = ROW_COUNT;
    ANALYZE etl.establishment_reference_stage;
    IF n = rejected THEN
        SELECT md5(jsonb_build_array(
            (SELECT jsonb_agg(to_jsonb(s)-'staging_id'-'received_at'-'batch_id' ORDER BY s.urn)
             FROM etl.establishment_snapshot_stage s WHERE s.batch_id=p_batch_id),
            (SELECT jsonb_agg(to_jsonb(r)-'batch_id' ORDER BY r.kind,r.code)
             FROM etl.establishment_reference_stage r WHERE r.batch_id=valid_batch)
        )::text) INTO empty_digest;
        SELECT l.payload_digest INTO saved_digest FROM etl.establishment_snapshot_load l
        WHERE l.batch_id=valid_batch;
        IF FOUND AND saved_digest<>empty_digest THEN
            RAISE EXCEPTION 'Applied rejected-only batch changed; use a new run ID';
        END IF;
        INSERT INTO etl.establishment_snapshot_load(
            batch_id,payload_digest,staged_rows,additional_site_rows,reference_rows,
            inserted_rows,updated_rows,unchanged_rows
        ) VALUES(valid_batch,empty_digest,0,0,nr,0,0,0)
        ON CONFLICT ON CONSTRAINT establishment_snapshot_load_pkey DO NOTHING;
        RETURN QUERY SELECT p_batch_id,'applied'::text,n,rejected,0,0,0;
        RETURN;
    END IF;
    SELECT * INTO result FROM etl.apply_establishment_snapshot(valid_batch, n - rejected, 0, nr);
    RETURN QUERY SELECT p_batch_id, result.status, n, rejected, result.inserted_rows,
        result.updated_rows, result.unchanged_rows;
END;
$$;

CREATE OR REPLACE FUNCTION etl.apply_valid_establishment_snapshot(
    p_batch_id text,p_expected_rows integer,p_expected_references integer,p_reference_batch_id text
) RETURNS TABLE(batch_id text,status text,staged_rows integer,rejected_rows integer,
    inserted_rows integer,updated_rows integer,unchanged_rows integer)
LANGUAGE sql AS $$
    SELECT * FROM etl.apply_valid_establishment_snapshot(
        p_batch_id,p_expected_rows,p_expected_references,p_reference_batch_id,false);
$$;
COMMIT;
