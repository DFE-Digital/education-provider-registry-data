-- Select BAU establishments as JSON payloads for the tactical copy directly into the app read model.
WITH sen_codes AS (
    SELECT URN, senCode, 1 AS position FROM dbo.EstablishmentToSen1
    UNION ALL
    SELECT URN, senCode, 2 FROM dbo.EstablishmentToSen2
    UNION ALL
    SELECT URN, senCode, 3 FROM dbo.EstablishmentToSen3
    UNION ALL
    SELECT URN, senCode, 4 FROM dbo.EstablishmentToSen4
), sen_names AS (
    SELECT c.URN, NULLIF(LTRIM(RTRIM(s.name)), '') AS name, MIN(c.position) AS position
    FROM sen_codes c
    JOIN dbo.Sen s ON s.code = c.senCode
    GROUP BY c.URN, NULLIF(LTRIM(RTRIM(s.name)), '')
), sen_provision AS (
    SELECT URN, STRING_AGG(CAST(name AS nvarchar(max)), '; ')
        WITHIN GROUP (ORDER BY position, name) AS provision,
        '[' + STRING_AGG(CAST('"' + STRING_ESCAPE(name, 'json') + '"' AS nvarchar(max)), ',')
        WITHIN GROUP (ORDER BY position, name) + ']' AS names_json
    FROM sen_names
    WHERE name IS NOT NULL
    GROUP BY URN
), establishments AS (
    SELECT
        CAST(e.URN AS varchar(20)) AS urn,
        CAST(e.UKPRN AS varchar(20)) AS ukprn,
        CASE WHEN e.EstablishmentNumber IS NOT NULL
             THEN RIGHT(CONCAT('0000', e.EstablishmentNumber), 4) END AS establishment_number,
        NULLIF(LTRIM(RTRIM(e.EstablishmentName)), '') AS name,
        TRY_CONVERT(integer, e.status_code) AS status_code,
        CAST(NULL AS date) AS status_date,
        status.name AS status_name,
        type.name AS establishment_type_name,
        phase.name AS education_phase_name,
        e.OpenDate AS opened_date,
        e.CloseDate AS closed_date,
        CAST(NULL AS bigint) AS group_uid,
        CAST(NULL AS nvarchar(64)) AS group_code,
        CAST(NULL AS nvarchar(256)) AS group_name,
        CAST(NULL AS nvarchar(256)) AS group_type_name,
        CAST(NULL AS date) AS group_open_date,
        e.siteName AS site_name,
        NULLIF(LTRIM(RTRIM(e.Street)), '') AS address_line_1,
        NULLIF(CONCAT_WS(', ', NULLIF(LTRIM(RTRIM(e.Locality)), ''), NULLIF(LTRIM(RTRIM(e.Address3)), '')), '') AS address_line_2,
        e.Town AS town,
        county.name AS county,
        e.Postcode AS postcode,
        TRY_CONVERT(integer, e.LA_code) AS local_authority_code,
        la.name AS local_authority_name,
        e.StatutoryLowAge AS statutory_low_age,
        e.StatutoryHighAge AS statutory_high_age,
        gender.name AS gender,
        NULLIF(LTRIM(RTRIM(religion.name)), '') AS religious_character,
        CAST(NULL AS date) AS ofsted_inspection_date,
        CAST(NULL AS nvarchar(2048)) AS ofsted_report_url,
        NULLIF(CONCAT_WS(' ', NULLIF(LTRIM(RTRIM(e.HeadFirstName)), ''), NULLIF(LTRIM(RTRIM(e.HeadLastName)), '')), '') AS headteacher_name,
        sen.provision AS sen_provision,
        NULLIF(LTRIM(RTRIM(e.WebsiteAddress)), '') AS website,
        NULLIF(LTRIM(RTRIM(e.TelephoneNumber)), '') AS telephone_number,
        TRY_CONVERT(integer,NULLIF(REPLACE(LTRIM(RTRIM(e.NumberOfPupils)),',',''),'')) AS number_of_pupils,
        TRY_CONVERT(integer,NULLIF(REPLACE(LTRIM(RTRIM(e.NumberOfBoys)),',',''),'')) AS number_of_boys,
        TRY_CONVERT(integer,NULLIF(REPLACE(LTRIM(RTRIM(e.NumberOfGirls)),',',''),'')) AS number_of_girls,
        TRY_CONVERT(integer,NULLIF(REPLACE(LTRIM(RTRIM(e.freeSchoolMeals)),',',''),'')) AS fsm_number,
        TRY_CONVERT(decimal(5,2),NULLIF(REPLACE(LTRIM(RTRIM(e.percentageOfPupilsReceivingFsm)),',',''),'')) AS fsm_percentage,
        ethos.name AS religious_ethos,
        CAST(NULL AS nvarchar(256)) AS diocese,
        sen.names_json AS sen_json,
        CASE e.admissionsPolicy_code WHEN '1' THEN 'Non-selective' WHEN '4' THEN 'Non-selective'
             WHEN '2' THEN 'Selective' WHEN '0' THEN 'Not applicable (admissions policy)'
             WHEN '9' THEN 'Not applicable (admissions policy)' END AS admissions,
        CASE e.boarders_code WHEN '1' THEN 'No boarders' WHEN '4' THEN 'Has boarders'
             WHEN '2' THEN 'Boarding school' WHEN '3' THEN 'Boarding school' END AS boarding,
        CASE e.nurseryProvision_code WHEN '1' THEN 'Nursery classes' WHEN '2' THEN 'No nursery classes'
             WHEN '0' THEN 'Not applicable (nursery provision)' END AS nursery,
        CASE e.officialSixthForm_code WHEN '1' THEN 'Sixth form' WHEN '2' THEN 'No sixth form'
             WHEN '0' THEN 'Not applicable (sixth-form provision)' END AS sixth_form,
        CAST(NULL AS nvarchar(256)) AS further_education_type,
        CAST(NULL AS nvarchar(256)) AS section_41,
        CAST(NULL AS nvarchar(256)) AS special_class,
        TRY_CONVERT(bigint, e.type_code) AS provider_type_id,
        CASE WHEN e.LA_code IS NOT NULL AND e.EstablishmentNumber IS NOT NULL
             THEN CONCAT(RIGHT(CONCAT('000', e.LA_code), 3), RIGHT(CONCAT('0000', e.EstablishmentNumber), 4)) END AS la_estab,
        CASE WHEN e.LA_code IS NOT NULL AND e.EstablishmentNumber IS NOT NULL
             THEN CONCAT(RIGHT(CONCAT('000', e.LA_code), 3), '/', RIGHT(CONCAT('0000', e.EstablishmentNumber), 4)) END AS dfe_number,
        NULLIF(LTRIM(RTRIM(e.CHNumber)), '') AS companies_house_number
    FROM dbo.Establishment e
    LEFT JOIN dbo.EstablishmentStatus status ON status.code = e.status_code
    LEFT JOIN dbo.ReligiousEthos ethos ON ethos.code = e.religiousEthos_code
    LEFT JOIN dbo.EstablishmentType type ON type.code = e.type_code
    LEFT JOIN dbo.EducationPhase phase ON phase.code = e.educationPhase_code
    LEFT JOIN dbo.Gender gender ON gender.code = e.gender_code
    LEFT JOIN dbo.County county ON county.code = e.County_code
    LEFT JOIN dbo.LocalAuthority la ON la.code = e.LA_code
    LEFT JOIN dbo.ReligiousCharacter religion ON religion.code = e.religiousCharacter_code
    LEFT JOIN sen_provision sen ON sen.URN = e.URN
)
SELECT (
    SELECT e.urn,
        e.ukprn,
        e.establishment_number,
        e.name,
        e.status_code,
        e.status_date,
        e.status_name,
        e.establishment_type_name,
        e.education_phase_name,
        e.opened_date,
        e.closed_date,
        e.group_uid,
        e.group_code,
        e.group_name,
        e.group_type_name,
        e.group_open_date,
        e.site_name,
        e.address_line_1,
        e.address_line_2,
        e.town,
        e.county,
        e.postcode,
        e.local_authority_code,
        e.local_authority_name,
        e.statutory_low_age,
        e.statutory_high_age,
        e.gender,
        e.religious_character,
        e.ofsted_inspection_date,
        e.ofsted_report_url,
        e.headteacher_name,
        e.sen_provision,
        e.website,
        e.telephone_number,
        e.number_of_pupils,
        e.number_of_boys,
        e.number_of_girls,
        e.fsm_number,
        e.fsm_percentage,
        e.religious_ethos,
        e.diocese,
        JSON_QUERY(e.sen_json) AS sen,
        e.admissions,
        e.boarding,
        e.nursery,
        e.sixth_form,
        e.further_education_type,
        e.section_41,
        e.special_class,
        e.provider_type_id,
        e.la_estab,
        e.dfe_number,
        e.companies_house_number FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER
) AS payload,
    CONVERT(integer, ROW_NUMBER() OVER (ORDER BY e.urn)) AS row_number
FROM establishments e
ORDER BY e.urn;
