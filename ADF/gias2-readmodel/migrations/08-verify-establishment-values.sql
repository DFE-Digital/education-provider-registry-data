-- Install value checks and rejection summaries to verify loaded fields against the staged source data.
BEGIN;
ALTER TABLE etl.establishment_snapshot_run_summary
    ADD COLUMN IF NOT EXISTS mismatched_establishments integer NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS value_issue_count integer NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS rejection_percentage numeric(7, 3),
    ADD COLUMN IF NOT EXISTS rejection_breakdown jsonb;

ALTER TABLE etl.establishment_snapshot_run_summary
    ADD COLUMN IF NOT EXISTS detail_issue_rows integer NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS establishments_with_detail_issues integer NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS detail_issue_breakdown jsonb;

CREATE TABLE IF NOT EXISTS etl.establishment_snapshot_validation_issue(
    batch_id text NOT NULL,
    verification_run_id text NOT NULL,
    urn integer NOT NULL,
    field text NOT NULL,
    expected_value jsonb,
    actual_value jsonb,
    PRIMARY KEY(batch_id, verification_run_id, urn, field)
);

CREATE OR REPLACE FUNCTION etl.verify_establishment_snapshot_values(p_batch_id text, p_verification_run_id text)
RETURNS SETOF etl.establishment_snapshot_run_summary
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN

    PERFORM pg_advisory_xact_lock(hashtextextended('establishment-snapshot', 0));
    LOCK TABLE establishment.capacity_and_pupil_measures, establishment.establishment_contact,
        establishment.statutory_age_range, establishment.specialist_provision,
        establishment.resourced_provision, establishment.sen_unit_provision,
        establishment.local_authority, establishment.government_office_region,
        establishment.district_administrative, establishment.administrative_ward,
        establishment.parliamentary_constituency, establishment.lsoa, establishment.msoa,
            establishment.urban_rural,
        establishment.establishment_status, establishment.reason_establishment_opened,
        establishment.reason_establishment_closed IN SHARE MODE;
    PERFORM etl.verify_establishment_snapshot(p_batch_id, p_verification_run_id);
    DELETE FROM etl.establishment_snapshot_validation_issue i
    WHERE i.batch_id = p_batch_id AND i.verification_run_id = p_verification_run_id;

    INSERT INTO etl.establishment_snapshot_validation_issue
    SELECT p_batch_id, p_verification_run_id, s.urn, 'staging.accepted_payload',
        to_jsonb(etl.normalise_establishment_snapshot(original)) - 'staging_id' - 'received_at' - 'batch_id',
        to_jsonb(s) - 'staging_id' - 'received_at' - 'batch_id'
    FROM etl.establishment_snapshot_stage s
    LEFT JOIN etl.establishment_snapshot_stage original ON original.batch_id = p_batch_id AND original.urn = s.urn
    WHERE s.batch_id = p_batch_id || ':valid'
        AND (to_jsonb(etl.normalise_establishment_snapshot(original)) - 'staging_id' - 'received_at' - 'batch_id')
            IS DISTINCT FROM(to_jsonb(s) - 'staging_id' - 'received_at' - 'batch_id');

    INSERT INTO etl.establishment_snapshot_validation_issue
    WITH compared AS MATERIALIZED(
        SELECT s.urn,
        jsonb_build_object(
            'core', jsonb_build_object('name', s.name, 'ukprn', s.ukprn, 'establishment_number',
                s.establishment_number,
                'establishment_type_id', s.establishment_type_id, 'education_phase_id', s.education_phase_id),
            'geography', jsonb_build_object(
                'local_authority', nullif(nullif(btrim(s.local_authority_code), '')::integer, 0)::text,
                'region', nullif(nullif(btrim(s.government_office_region_code), ''), '0'),
                'district', nullif(nullif(btrim(s.district_administrative_code), ''), '0'),
                'ward', nullif(nullif(btrim(s.administrative_ward_code), ''), '0'),
                'constituency', nullif(nullif(btrim(s.parliamentary_constituency_code), ''), '0'),
                'lsoa', nullif(nullif(btrim(s.lsoa_code), ''), '0'), 'msoa', nullif(nullif(btrim(s.msoa_code),
                    ''), '0'),
                'urban_rural', nullif(nullif(btrim(s.urban_rural_code), ''), '0')),
            'contact', jsonb_build_object('present', nullif(btrim(s.website),
                '') IS NOT NULL OR nullif(btrim(s.telephone_number), '') IS NOT NULL,
                'website', nullif(btrim(s.website), ''), 'telephone', nullif(btrim(s.telephone_number), '')),
            'lifecycle', jsonb_build_object('status', nullif(btrim(s.source_establishment_status_code),
                '')::integer,
                'open_date', s.open_date, 'close_date', s.close_date, 'last_changed_date', s.last_changed_date,
                'opening_reason', reo.reason_establishment_opened_id, 'closure_reason',
                    rec.reason_establishment_closed_id),
            'measures', jsonb_build_object('present', num_nonnulls(s.school_capacity,
                s.pupil_count, s.free_school_meal_measure) > 0,
                'capacity', s.school_capacity, 'pupils', s.pupil_count, 'free_school_meals',
                    s.free_school_meal_measure, 'census_date', NULL),
            'admissions', jsonb_build_object('gender', s.gender_of_entry_type_id,
                'admissions', s.admissions_policy_id,
                'boarding', s.boarding_provision_id, 'nursery', s.nursery_provision_id,
                    'sixth_form', s.sixth_form_provision_id),
            'ages', jsonb_build_object('present', num_nonnulls(s.lower_statutory_age, s.upper_statutory_age) > 0,
                'lower', s.lower_statutory_age, 'upper', s.upper_statutory_age),
            'specialist', jsonb_build_object('present', s.specialist_provision_type_id IS NOT NULL,
                'type', s.specialist_provision_type_id),
            'resourced', jsonb_build_object('present', coalesce(s.specialist_provision_type_id IN (1, 3), false)
                AND num_nonnulls(s.resourced_provision_capacity,s.resourced_provision_pupil_count)>0,
                'capacity', CASE WHEN s.specialist_provision_type_id IN (1, 3) THEN s.resourced_provision_capacity END,
                'pupils', CASE WHEN s.specialist_provision_type_id IN (1, 3) THEN s.resourced_provision_pupil_count END),
            'sen', jsonb_build_object('present', coalesce(s.specialist_provision_type_id IN (2, 3), false)
                AND num_nonnulls(s.sen_unit_capacity,s.sen_unit_pupil_count)>0,
                'capacity', CASE WHEN s.specialist_provision_type_id IN (2, 3) THEN s.sen_unit_capacity END,
                'pupils', CASE WHEN s.specialist_provision_type_id IN (2, 3) THEN s.sen_unit_pupil_count END),
            'main_site', jsonb_build_object('name', s.main_site_name, 'uprn', s.site_uprn,
                'line_1', s.address_line_1, 'line_2', s.address_line_2, 'line_3', s.address_line_3,
                'town', s.address_town, 'county', s.address_county, 'postcode', s.address_postcode)
        ) AS expected,
        jsonb_build_object(
            'core', jsonb_build_object('name', e.name, 'ukprn', e.ukprn, 'establishment_number',
                e.establishment_number,
                'establishment_type_id', e.establishment_type_id, 'education_phase_id', e.education_phase_id),
            'geography', jsonb_build_object('local_authority', la.code::text,
                'region', gor.code, 'district', d.code,
                'ward', w.code, 'constituency', pc.code, 'lsoa', ls.code, 'msoa', ms.code, 'urban_rural', ur.code),
            'contact', jsonb_build_object('present', contact.establishment_id IS NOT NULL,
                'website', contact.website, 'telephone', contact.telephone_number),
            'lifecycle', jsonb_build_object('status', status.code, 'open_date',
                life.open_date, 'close_date', life.close_date,
                'last_changed_date', life.last_changed_date, 'opening_reason', life.reason_establishment_opened_id,
                    'closure_reason', life.reason_establishment_closed_id),
            'measures', jsonb_build_object('present', measures.establishment_id IS NOT NULL,
                'capacity', measures.school_capacity,
                'pupils', measures.pupil_count, 'free_school_meals', measures.free_school_meal_measure,
                    'census_date', measures.census_date),
            'admissions', jsonb_build_object('gender', admissions.gender_of_entry_type_id,
                'admissions', admissions.admissions_policy_id,
                'boarding', admissions.boarding_provision_id, 'nursery', admissions.nursery_provision_id,
                    'sixth_form', admissions.sixth_form_provision_id),
            'ages', jsonb_build_object('present', ages.education_admissions_and_provision_id IS NOT NULL,
                'lower', ages.lower_statutory_age, 'upper', ages.upper_statutory_age),
            'specialist', jsonb_build_object('present', specialist.establishment_id IS NOT NULL,
                'type', specialist.specialist_provision_type_id),
            'resourced', jsonb_build_object('present', resourced.specialist_provision_id IS NOT NULL,
                'capacity', resourced.capacity, 'pupils', resourced.pupil_count),
            'sen', jsonb_build_object('present', sen.specialist_provision_id IS NOT NULL,
                'capacity', sen.capacity, 'pupils', sen.pupil_count),
            'main_site', jsonb_build_object('name', main.site_name, 'uprn', main.uprn,
                'line_1', main.address_line_1,
                'line_2', main.address_line_2, 'line_3', main.address_line_3, 'town',
                    main.town, 'county', main.county, 'postcode', main.postcode)
        ) AS actual
        FROM etl.establishment_snapshot_stage s
        LEFT JOIN establishment.establishment e ON e.urn = s.urn
        LEFT JOIN establishment.establishment_geography geo USING (establishment_id)
        LEFT JOIN establishment.local_authority la USING (local_authority_id)
        LEFT JOIN establishment.government_office_region gor USING (government_office_region_id)
        LEFT JOIN establishment.district_administrative d ON d.id = geo.district_administrative_id
        LEFT JOIN establishment.administrative_ward w ON w.id = geo.administrative_ward_id
        LEFT JOIN establishment.parliamentary_constituency pc ON pc.id = geo.parliamentary_constituency_id
        LEFT JOIN establishment.lsoa ls ON ls.id = geo.lsoa_id
        LEFT JOIN establishment.msoa ms ON ms.id = geo.msoa_id
        LEFT JOIN establishment.urban_rural ur ON ur.id = geo.urban_rural_id
        LEFT JOIN establishment.establishment_contact contact ON contact.establishment_id = e.establishment_id
        LEFT JOIN establishment.establishment_lifecycle life ON life.establishment_id = e.establishment_id
        LEFT JOIN establishment.establishment_status status USING (establishment_status_id)
        LEFT JOIN establishment.reason_establishment_opened reo ON reo.name = nullif(btrim(s.reason_establishment_opened),
            '')
        LEFT JOIN establishment.reason_establishment_closed rec ON rec.name = nullif(btrim(s.reason_establishment_closed),
            '')
        LEFT JOIN establishment.capacity_and_pupil_measures measures ON measures.establishment_id = e.establishment_id
        LEFT JOIN establishment.education_admissions_and_provision admissions ON admissions.establishment_id = e.establishment_id
        LEFT JOIN establishment.statutory_age_range ages USING (education_admissions_and_provision_id)
        LEFT JOIN establishment.specialist_provision specialist ON specialist.establishment_id = e.establishment_id
        LEFT JOIN establishment.resourced_provision resourced USING (specialist_provision_id)
        LEFT JOIN establishment.sen_unit_provision sen USING (specialist_provision_id)
        LEFT JOIN LATERAL(
            SELECT site.site_name, site.uprn, address.* FROM establishment.establishment_to_site link
            JOIN establishment.site site USING (site_id) JOIN establishment.address address USING (address_id)
            WHERE link.establishment_id = e.establishment_id AND link.is_main_site
            ORDER BY site.site_id LIMIT 1
        ) main ON true
        WHERE s.batch_id = p_batch_id || ':valid'
    )
    SELECT p_batch_id, p_verification_run_id, c.urn, section.key || '.' || field.key,
        field.value, c.actual -> section.key -> field.key
    FROM compared c CROSS JOIN LATERAL jsonb_each(c.expected) section
    CROSS JOIN LATERAL jsonb_each(section.value) field
    WHERE field.value IS DISTINCT FROM c.actual -> section.key -> field.key;

    INSERT INTO etl.establishment_snapshot_validation_issue
    WITH expected AS (
        SELECT s.urn,i.section,jsonb_build_object('action',i.action,'reasons',i.reasons,
            'source_values',i.source_values,'loaded_values',i.loaded_values) AS detail
        FROM etl.establishment_snapshot_stage s
        CROSS JOIN LATERAL etl.establishment_optional_detail_issues(s) i
        WHERE s.batch_id=p_batch_id AND NOT EXISTS (
            SELECT 1 FROM etl.establishment_snapshot_rejection r WHERE r.batch_id=p_batch_id AND r.urn=s.urn
        )
    ), actual AS (
        SELECT i.urn,i.section,jsonb_build_object('action',i.action,'reasons',i.reasons,
            'source_values',i.source_values,'loaded_values',i.loaded_values) AS detail
        FROM etl.establishment_snapshot_detail_issue i WHERE i.batch_id=p_batch_id
    )
    SELECT p_batch_id,p_verification_run_id,coalesce(e.urn,a.urn),
        'detail_issue.' || coalesce(e.section,a.section),e.detail,a.detail
    FROM expected e FULL JOIN actual a USING(urn,section)
    WHERE e.detail IS DISTINCT FROM a.detail;

    RETURN QUERY
    WITH issues AS (
        SELECT count(*)::integer AS issue_count, count(DISTINCT i.urn)::integer AS records
        FROM etl.establishment_snapshot_validation_issue i WHERE i.batch_id = p_batch_id
            AND i.verification_run_id = p_verification_run_id
    ), reasons AS (
        SELECT coalesce(jsonb_object_agg(x.reason, x.records), '{}'::jsonb) AS breakdown FROM(
            SELECT reason, count(*) AS records FROM etl.establishment_snapshot_rejection r
            CROSS JOIN LATERAL unnest(r.reasons) reason WHERE r.batch_id = p_batch_id GROUP BY reason
        ) x
    )
    UPDATE etl.establishment_snapshot_run_summary summary
    SET validation_passed = summary.validation_passed AND i.issue_count = 0,
        mismatched_establishments = i.records, value_issue_count = i.issue_count,
        rejection_percentage = round(100.0 * summary.rejected_rows / nullif(summary.staged_rows, 0), 3),
        rejection_breakdown = r.breakdown,
        detail_issue_rows = (SELECT count(*) FROM etl.establishment_snapshot_detail_issue d WHERE d.batch_id=p_batch_id),
        establishments_with_detail_issues = (SELECT count(DISTINCT d.urn) FROM etl.establishment_snapshot_detail_issue d WHERE d.batch_id=p_batch_id),
        detail_issue_breakdown = (SELECT coalesce(jsonb_object_agg(x.reason,x.records),'{}'::jsonb) FROM (
            SELECT reason,count(*) AS records FROM etl.establishment_snapshot_detail_issue d
            CROSS JOIN LATERAL unnest(d.reasons) reason WHERE d.batch_id=p_batch_id GROUP BY reason
        ) x), verified_at = clock_timestamp(),
        staging_to_verification_seconds = extract(epoch FROM clock_timestamp() - coalesce(summary.first_establishment_received_at,
            summary.applied_at))
    FROM issues i CROSS JOIN reasons r
    WHERE summary.batch_id = p_batch_id AND summary.verification_run_id = p_verification_run_id
    RETURNING summary.*;
END;
$$;
COMMIT;
