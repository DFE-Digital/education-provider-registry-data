-- Create the GIAS2 projection view and export staging used to shape normalised records for the app read model.
BEGIN;

CREATE OR REPLACE VIEW etl.gias2_establishment_read_model AS
WITH providers AS (
    SELECT
        e.urn::text AS urn,
        e.ukprn::text AS ukprn,
        lpad(e.provider_number::text, 4, '0') AS establishment_number,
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
        religion.name AS religious_character,
        NULL::date AS ofsted_inspection_date,
        e.ofsted_link AS ofsted_report_url,
        NULL::text AS headteacher_name,
        NULL::text AS sen_provision,
        contact.website,
        contact.telephone_number,
        type.code::bigint AS provider_type_id,
        CASE WHEN authority.code IS NOT NULL AND e.provider_number IS NOT NULL
             THEN lpad(authority.code::text, 3, '0') || lpad(e.provider_number::text, 4, '0') END AS la_estab,
        CASE WHEN authority.code IS NOT NULL AND e.provider_number IS NOT NULL
             THEN lpad(authority.code::text, 3, '0') || '/' || lpad(e.provider_number::text, 4, '0') END AS dfe_number,
        NULL::text AS companies_house_number,
        measures.pupil_count AS number_of_pupils,
        NULL::integer AS number_of_boys,
        NULL::integer AS number_of_girls,
        measures.free_school_meal_measure AS fsm_number,
        NULL::numeric AS fsm_percentage,
        ethos.name AS religious_ethos,
        diocese.name AS diocese,
        NULL::text[] AS sen,
        policy.name AS admissions,
        boarding.name AS boarding,
        nursery.name AS nursery,
        sixth.name AS sixth_form,
        fe.name AS further_education_type,
        section41.name AS section_41,
        CASE admissions.has_special_classes WHEN true THEN 'Has special classes' WHEN false THEN 'No special classes' END AS special_class
    FROM education_provider.provider e
    JOIN education_provider.provider_type type USING (provider_type_id)
    LEFT JOIN education_provider.education_phase phase USING (education_phase_id)
    LEFT JOIN education_provider.religious_character religion USING(religious_character_id)
    LEFT JOIN education_provider.religious_ethos ethos USING(religious_ethos_id)
    LEFT JOIN education_provider.diocese diocese USING(diocese_id)
    LEFT JOIN education_provider.further_education_type fe USING(further_education_type_id)
    LEFT JOIN education_provider.section_41_approval_status section41 USING(section_41_approval_status_id)
    LEFT JOIN education_provider.provider_lifecycle lifecycle USING (provider_id)
    LEFT JOIN education_provider.provider_status status USING (provider_status_id)
    LEFT JOIN education_provider.provider_contact contact USING (provider_id)
    LEFT JOIN education_provider.provider_geography geography USING (provider_id)
    LEFT JOIN education_provider.local_authority_area authority USING (local_authority_area_id)
    LEFT JOIN education_provider.education_admissions_and_provision admissions USING (provider_id)
    LEFT JOIN education_provider.gender_of_entry_type gender USING (gender_of_entry_type_id)
    LEFT JOIN education_provider.statutory_age_range ages USING (education_admissions_and_provision_id)
    LEFT JOIN education_provider.provider_to_site link ON link.provider_id=e.provider_id AND link.is_main_site
    LEFT JOIN education_provider.site site USING (site_id)
    LEFT JOIN education_provider.address address USING (address_id)
    LEFT JOIN education_provider.capacity_and_pupil_measures measures ON measures.provider_id=e.provider_id
    LEFT JOIN education_provider.admissions_policy policy ON policy.admissions_policy_id=admissions.admissions_policy_id
    LEFT JOIN education_provider.boarding_provision boarding ON boarding.boarding_provision_id=admissions.boarding_provision_id
    LEFT JOIN education_provider.nursery_provision nursery ON nursery.nursery_provision_id=admissions.nursery_provision_id
    LEFT JOIN education_provider.sixth_form_provision sixth ON sixth.sixth_form_provision_id=admissions.sixth_form_provision_id
)
SELECT urn::integer AS urn, to_jsonb(e)::text AS payload
FROM providers e;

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
        LOCK TABLE education_provider.provider, education_provider.provider_type,
            education_provider.education_phase, education_provider.provider_lifecycle,
            education_provider.provider_status, education_provider.provider_contact,
            education_provider.provider_geography, education_provider.local_authority_area,
            education_provider.education_admissions_and_provision, education_provider.gender_of_entry_type,
            education_provider.statutory_age_range, education_provider.provider_to_site,
            education_provider.site, education_provider.address, etl.establishment_snapshot_stage IN SHARE MODE;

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
