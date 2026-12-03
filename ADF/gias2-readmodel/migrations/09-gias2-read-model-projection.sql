-- Create the GIAS2 projection view and export staging used to shape normalised records for the app read model.
BEGIN;

CREATE OR REPLACE VIEW etl.gias2_establishment_read_model AS
WITH establishments AS (
    SELECT
        e.urn::text AS urn,
        e.ukprn::text AS ukprn,
        lpad(e.establishment_number::text, 4, '0') AS establishment_number,
        e.name,
        status.code AS status_code,
        status.name AS status_name,
        NULL::date AS status_date,
        type.name AS establishment_type_name,
        phase.name AS education_phase_name,
        lifecycle.open_date AS opened_date,
        lifecycle.close_date AS closed_date,
        NULL::bigint AS group_uid,
        NULL::text AS group_code,
        NULL::text AS group_name,
        NULL::text AS group_type_name,
        NULL::date AS group_open_date,
        site.site_name,
        address.address_line_1,
        nullif(concat_ws(', ', nullif(btrim(address.address_line_2), ''),
            nullif(btrim(address.address_line_3), '')), '') AS address_line_2,
        address.town,
        address.county,
        address.postcode,
        authority.code AS local_authority_code,
        authority.name AS local_authority_name,
        ages.lower_statutory_age AS statutory_low_age,
        ages.upper_statutory_age AS statutory_high_age,
        gender.name AS gender,
        NULL::text AS religious_character,
        NULL::date AS ofsted_inspection_date,
        NULL::text AS ofsted_report_url,
        NULL::text AS headteacher_name,
        NULL::text AS sen_provision,
        contact.website,
        contact.telephone_number,
        e.establishment_type_id::bigint AS provider_type_id,
        CASE WHEN authority.code IS NOT NULL AND e.establishment_number IS NOT NULL
             THEN lpad(authority.code::text, 3, '0') || lpad(e.establishment_number::text, 4, '0') END AS la_estab,
        CASE WHEN authority.code IS NOT NULL AND e.establishment_number IS NOT NULL
             THEN lpad(authority.code::text, 3, '0') || '/' || lpad(e.establishment_number::text, 4, '0') END AS dfe_number,
        NULL::text AS companies_house_number,
        measures.pupil_count AS number_of_pupils,
        NULL::integer AS number_of_boys,
        NULL::integer AS number_of_girls,
        measures.free_school_meal_measure AS fsm_number,
        NULL::numeric AS fsm_percentage,
        NULL::text AS religious_ethos,
        NULL::text AS diocese,
        NULL::text[] AS sen,
        policy.name AS admissions,
        boarding.name AS boarding,
        nursery.name AS nursery,
        sixth.name AS sixth_form,
        NULL::text AS further_education_type,
        NULL::text AS section_41,
        NULL::text AS special_class
    FROM establishment.establishment e
    JOIN establishment.establishment_type type USING (establishment_type_id)
    LEFT JOIN establishment.education_phase phase USING (education_phase_id)
    LEFT JOIN establishment.establishment_lifecycle lifecycle USING (establishment_id)
    LEFT JOIN establishment.establishment_status status USING (establishment_status_id)
    LEFT JOIN establishment.establishment_contact contact USING (establishment_id)
    LEFT JOIN establishment.establishment_geography geography USING (establishment_id)
    LEFT JOIN establishment.local_authority authority USING (local_authority_id)
    LEFT JOIN establishment.education_admissions_and_provision admissions USING (establishment_id)
    LEFT JOIN establishment.gender_of_entry_type gender USING (gender_of_entry_type_id)
    LEFT JOIN establishment.statutory_age_range ages USING (education_admissions_and_provision_id)
    LEFT JOIN establishment.establishment_to_site link ON link.establishment_id=e.establishment_id AND link.is_main_site
    LEFT JOIN establishment.site site USING (site_id)
    LEFT JOIN establishment.address address USING (address_id)
    LEFT JOIN establishment.capacity_and_pupil_measures measures ON measures.establishment_id=e.establishment_id
    LEFT JOIN establishment.admissions_policy policy ON policy.admissions_policy_id=admissions.admissions_policy_id
    LEFT JOIN establishment.boarding_provision boarding ON boarding.boarding_provision_id=admissions.boarding_provision_id
    LEFT JOIN establishment.nursery_provision nursery ON nursery.nursery_provision_id=admissions.nursery_provision_id
    LEFT JOIN establishment.sixth_form_provision sixth ON sixth.sixth_form_provision_id=admissions.sixth_form_provision_id
)
SELECT urn::integer AS urn, to_jsonb(e)::text AS payload
FROM establishments e;

CREATE TABLE IF NOT EXISTS etl.gias2_read_model_stage (
    batch_id text NOT NULL,
    row_number integer NOT NULL CHECK (row_number > 0),
    urn integer NOT NULL,
    payload text NOT NULL,
    PRIMARY KEY (batch_id, row_number),
    UNIQUE (batch_id, urn)
);

CREATE OR REPLACE FUNCTION etl.prepare_gias2_read_model(p_batch_id text)
RETURNS TABLE (batch_id text, expected_rows integer)
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE
    expected integer;
    staged integer;
BEGIN
    PERFORM pg_advisory_xact_lock(hashtextextended('establishment-snapshot', 0));
    SELECT s.accepted_rows INTO expected
    FROM etl.establishment_snapshot_run_summary s
    WHERE s.batch_id=p_batch_id AND s.verification_run_id=p_batch_id AND s.validation_passed;
    IF expected IS NULL OR expected <= 0 THEN
        RAISE EXCEPTION 'A successfully verified GIAS2 batch is required';
    END IF;

    LOCK TABLE etl.gias2_read_model_stage IN SHARE ROW EXCLUSIVE MODE;
    SELECT count(*) INTO staged FROM etl.gias2_read_model_stage s WHERE s.batch_id=p_batch_id;
    IF staged=0 THEN
        LOCK TABLE establishment.establishment, establishment.establishment_type,
            establishment.education_phase, establishment.establishment_lifecycle,
            establishment.establishment_status, establishment.establishment_contact,
            establishment.establishment_geography, establishment.local_authority,
            establishment.education_admissions_and_provision, establishment.gender_of_entry_type,
            establishment.statutory_age_range, establishment.establishment_to_site,
            establishment.site, establishment.address, etl.establishment_snapshot_stage IN SHARE MODE;

        INSERT INTO etl.gias2_read_model_stage(batch_id,row_number,urn,payload)
        SELECT p_batch_id,row_number() OVER (ORDER BY e.urn)::integer,e.urn,e.payload
        FROM etl.gias2_establishment_read_model e
        WHERE EXISTS (
            SELECT 1 FROM etl.establishment_snapshot_stage s
            WHERE s.batch_id=p_batch_id || ':valid' AND s.urn=e.urn
        );
        GET DIAGNOSTICS staged=ROW_COUNT;
    END IF;
    IF staged <> expected THEN
        RAISE EXCEPTION 'Projected % records, expected % accepted GIAS2 records', staged, expected;
    END IF;
    RETURN QUERY SELECT p_batch_id,staged;
END;
$$;

COMMIT;
