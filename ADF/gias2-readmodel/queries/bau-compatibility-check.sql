-- Inspect BAU schema, permissions and required columns to check whether the source supports the load queries.
SET NOCOUNT ON;

SELECT
    DB_NAME() AS database_name,
    CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(128)) AS product_version,
    DATABASEPROPERTYEX(DB_NAME(), 'Collation') AS database_collation,
    HAS_PERMS_BY_NAME(DB_NAME(), 'DATABASE', 'VIEW DEFINITION') AS database_view_definition_permission;

DECLARE @required TABLE (
    query_group nvarchar(40),
    table_name sysname,
    column_name sysname,
    expected_kind varchar(30)
);

INSERT INTO @required VALUES
    (N'providers',N'Establishment',N'furtherEducationType_code',N'code'),
    (N'providers',N'Establishment',N'section41Approved_code',N'code'),
    (N'providers',N'Establishment',N'religiousCharacter_code',N'code'),
    (N'providers',N'Establishment',N'religiousEthos_code',N'code'),
    (N'providers',N'Establishment',N'diocese_code',N'code'),
    (N'providers',N'Establishment',N'specialClasses_code',N'code'),
    (N'providers',N'IndependentSchools',N'URN',N'integer'),
    (N'providers',N'IndependentSchools',N'CensusDate',N'date'),
    (N'references',N'EstablishmentTypeGroup',N'code',N'code'),
    (N'references',N'EstablishmentTypeGroup',N'name',N'text'),
    (N'references',N'EstablishmentTypeGroup',N'archived',N'flag'),
    (N'references',N'EstablishmentType',N'archived',N'flag'),
    (N'references',N'EstablishmentType',N'group_code',N'code'),
    (N'references',N'EstablishmentStatus',N'archived',N'flag'),
    (N'references',N'ReasonEstablishmentOpened',N'archived',N'flag'),
    (N'references',N'ReasonEstablishmentClosed',N'archived',N'flag'),
    (N'references',N'EducationPhase',N'archived',N'flag'),
    (N'references',N'Gender',N'archived',N'flag'),
    (N'references',N'AdmissionsPolicy',N'code',N'code'),
    (N'references',N'AdmissionsPolicy',N'name',N'text'),
    (N'references',N'AdmissionsPolicy',N'archived',N'flag'),
    (N'references',N'Boarders',N'code',N'code'),
    (N'references',N'Boarders',N'name',N'text'),
    (N'references',N'Boarders',N'archived',N'flag'),
    (N'references',N'Diocese',N'code',N'code'),
    (N'references',N'Diocese',N'name',N'text'),
    (N'references',N'Diocese',N'archived',N'flag'),
    (N'references',N'FurtherEducationType',N'code',N'code'),
    (N'references',N'FurtherEducationType',N'name',N'text'),
    (N'references',N'FurtherEducationType',N'archived',N'flag'),
    (N'references',N'NurseryProvision',N'code',N'code'),
    (N'references',N'NurseryProvision',N'name',N'text'),
    (N'references',N'NurseryProvision',N'archived',N'flag'),
    (N'references',N'OfficialSixthForm',N'code',N'code'),
    (N'references',N'OfficialSixthForm',N'name',N'text'),
    (N'references',N'OfficialSixthForm',N'archived',N'flag'),
    (N'references',N'Section41Approved',N'code',N'code'),
    (N'references',N'Section41Approved',N'name',N'text'),
    (N'references',N'Section41Approved',N'archived',N'flag'),
    (N'references',N'TypeOfReservedProvision',N'code',N'code'),
    (N'references',N'TypeOfReservedProvision',N'name',N'text'),
    (N'references',N'TypeOfReservedProvision',N'archived',N'flag'),
    (N'references',N'ReligiousCharacter',N'code',N'code'),
    (N'references',N'ReligiousCharacter',N'name',N'text'),
    (N'references',N'ReligiousCharacter',N'archived',N'flag'),
    (N'references',N'ReligiousEthos',N'code',N'code'),
    (N'references',N'ReligiousEthos',N'name',N'text'),
    (N'references',N'ReligiousEthos',N'archived',N'flag'),
    (N'references',N'Sen',N'code',N'code'),
    (N'references',N'Sen',N'name',N'text'),
    (N'references',N'Sen',N'archived',N'flag'),
    (N'references',N'LocalAuthorityGroup',N'archived',N'flag'),
    (N'providers', N'Establishment', N'URN', N'integer'),
    (N'providers', N'Establishment', N'UKPRN', N'numeric'),
    (N'providers', N'Establishment', N'LA_code', N'code'),
    (N'providers', N'Establishment', N'GOR_code', N'code'),
    (N'providers', N'Establishment', N'districtAdministrative_code', N'code'),
    (N'providers', N'Establishment', N'administrativeWard_code', N'code'),
    (N'providers', N'Establishment', N'parliamentaryConstituency_code', N'code'),
    (N'providers', N'Establishment', N'lsoa_code', N'code'),
    (N'providers', N'Establishment', N'msoa_code', N'code'),
    (N'providers', N'Establishment', N'UrbanRural_code', N'code'),
    (N'providers', N'Establishment', N'EstablishmentNumber', N'integer'),
    (N'providers', N'Establishment', N'EstablishmentName', N'text'),
    (N'providers', N'Establishment', N'WebsiteAddress', N'text'),
    (N'providers', N'Establishment', N'TelephoneNumber', N'text'),
    (N'providers', N'Establishment', N'status_code', N'code'),
    (N'providers', N'Establishment', N'OpenDate', N'date'),
    (N'providers', N'Establishment', N'CloseDate', N'date'),
    (N'providers', N'Establishment', N'reasonEstablishmentOpened_code', N'code'),
    (N'providers', N'Establishment', N'reasonEstablishmentClosed_code', N'code'),
    (N'providers', N'Establishment', N'lastChangedDate', N'date'),
    (N'providers', N'Establishment', N'type_code', N'code'),
    (N'providers', N'Establishment', N'educationPhase_code', N'code'),
    (N'providers', N'Establishment', N'gender_code', N'code'),
    (N'providers', N'Establishment', N'admissionsPolicy_code', N'code'),
    (N'providers', N'Establishment', N'boarders_code', N'code'),
    (N'providers', N'Establishment', N'nurseryProvision_code', N'code'),
    (N'providers', N'Establishment', N'officialSixthForm_code', N'code'),
    (N'providers', N'Establishment', N'SchoolCapacity', N'integer'),
    (N'providers', N'Establishment', N'NumberOfPupils', N'numeric_or_text'),
    (N'providers', N'Establishment', N'freeSchoolMeals', N'numeric_or_text'),
    (N'providers', N'Establishment', N'percentageOfPupilsReceivingFsm', N'numeric_or_text'),
    (N'providers', N'Establishment', N'typeOfReservedProvision_code', N'code'),
    (N'providers', N'Establishment', N'resourcedProvisionCapacity', N'integer'),
    (N'providers', N'Establishment', N'resourcedProvisionOnRoll', N'integer'),
    (N'providers', N'Establishment', N'senUnitCapacity', N'integer'),
    (N'providers', N'Establishment', N'senUnitOnRoll', N'integer'),
    (N'providers', N'Establishment', N'StatutoryLowAge', N'integer'),
    (N'providers', N'Establishment', N'StatutoryHighAge', N'integer'),
    (N'providers', N'Establishment', N'siteName', N'text'),
    (N'providers', N'Establishment', N'Street', N'text'),
    (N'providers', N'Establishment', N'Locality', N'text'),
    (N'providers', N'Establishment', N'Address3', N'text'),
    (N'providers', N'Establishment', N'Town', N'text'),
    (N'providers', N'Establishment', N'County_code', N'code'),
    (N'providers', N'Establishment', N'Postcode', N'text'),
    (N'providers', N'Establishment', N'UPRN', N'integer'),
    (N'providers', N'EstablishmentType', N'code', N'code'),
    (N'providers', N'EstablishmentType', N'name', N'text'),
    (N'providers', N'EducationPhase', N'code', N'code'),
    (N'providers', N'EducationPhase', N'name', N'text'),
    (N'providers', N'Gender', N'code', N'code'),
    (N'providers', N'Gender', N'name', N'text'),
    (N'providers', N'EstablishmentStatus', N'code', N'code'),
    (N'providers', N'EstablishmentStatus', N'name', N'text'),
    (N'providers', N'ReasonEstablishmentOpened', N'code', N'code'),
    (N'providers', N'ReasonEstablishmentOpened', N'name', N'text'),
    (N'providers', N'ReasonEstablishmentClosed', N'code', N'code'),
    (N'providers', N'ReasonEstablishmentClosed', N'name', N'text'),
    (N'bau_references', N'LocalAuthority', N'code', N'code'),
    (N'bau_references', N'LocalAuthority', N'name', N'text'),
    (N'bau_references', N'LocalAuthorityGroup', N'code', N'code'),
    (N'bau_references', N'LocalAuthorityGroup', N'name', N'text'),
    (N'bau_references', N'GovernmentOfficeRegion', N'code', N'code'),
    (N'bau_references', N'GovernmentOfficeRegion', N'name', N'text'),
    (N'bau_references', N'DistrictAdministrative', N'code', N'code'),
    (N'bau_references', N'DistrictAdministrative', N'name', N'text'),
    (N'bau_references', N'AdministrativeWard', N'code', N'code'),
    (N'bau_references', N'AdministrativeWard', N'name', N'text'),
    (N'bau_references', N'ParliamentaryConstituency', N'code', N'code'),
    (N'bau_references', N'ParliamentaryConstituency', N'name', N'text'),
    (N'bau_references', N'LSOA', N'code', N'code'),
    (N'bau_references', N'LSOA', N'name', N'text'),
    (N'bau_references', N'MSOA', N'code', N'code'),
    (N'bau_references', N'MSOA', N'name', N'text'),
    (N'bau_references', N'UrbanRural', N'code', N'code'),
    (N'bau_references', N'UrbanRural', N'name', N'text'),
    (N'bau_references', N'LocalAuthority', N'group_code', N'code'),
    (N'bau_references', N'DistrictAdministrative', N'archived', N'flag'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'urn', N'integer'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'record_number', N'integer'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'siteName', N'text'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'street', N'text'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'locality', N'text'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'address3', N'text'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'town', N'text'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'county_code', N'code'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'postcode', N'text'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'uprn', N'integer'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'country_code', N'code'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'easting', N'integer'),
    (N'additional_sites_future', N'EstablishmentAdditionalAddresses', N'northing', N'integer');

DECLARE @checks TABLE (
    query_group nvarchar(40),
    table_name sysname,
    column_name sysname,
    expected_kind varchar(30),
    actual_type sysname NULL,
    max_length smallint,
    numeric_precision tinyint,
    numeric_scale tinyint,
    is_nullable bit,
    status varchar(40)
);

INSERT INTO @checks
SELECT
    r.query_group,
    r.table_name,
    r.column_name,
    r.expected_kind,
    t.name,
    c.max_length,
    c.precision,
    c.scale,
    c.is_nullable,
    CASE
        WHEN o.object_id IS NULL THEN 'table_missing_or_not_visible'
        WHEN c.column_id IS NULL THEN 'column_missing_or_not_visible'
        WHEN r.expected_kind = 'text' AND t.name IN ('char', 'nchar', 'varchar', 'nvarchar') THEN 'match'
        WHEN r.expected_kind = 'date' AND t.name IN ('date', 'datetime', 'datetime2', 'smalldatetime') THEN 'match'
        WHEN r.expected_kind = 'date' AND t.name = 'datetimeoffset' THEN 'review_timezone'
        WHEN r.expected_kind = 'integer' AND t.name IN ('tinyint', 'smallint', 'int', 'bigint') THEN 'match'
        WHEN r.expected_kind = 'integer' AND t.name IN ('numeric', 'decimal') AND c.scale = 0 THEN 'match'
        WHEN r.expected_kind IN ('numeric', 'numeric_or_text') AND t.name IN ('tinyint', 'smallint', 'int', 'bigint', 'numeric', 'decimal', 'float', 'real', 'money', 'smallmoney') THEN 'match'
        WHEN r.expected_kind = 'numeric_or_text' AND t.name IN ('char', 'nchar', 'varchar', 'nvarchar') THEN 'review_text_conversion'
        WHEN r.expected_kind = 'code' AND t.name IN ('char', 'nchar', 'varchar', 'nvarchar', 'tinyint', 'smallint', 'int', 'bigint') THEN 'match'
        WHEN r.expected_kind = 'code' AND t.name IN ('numeric', 'decimal') AND c.scale = 0 THEN 'match'
        WHEN r.expected_kind = 'flag' AND t.name IN ('bit', 'tinyint', 'smallint', 'int') THEN 'match'
        ELSE 'review_type'
    END
FROM @required r
LEFT JOIN sys.schemas schema_name ON schema_name.name = 'dbo'
LEFT JOIN sys.objects o ON o.schema_id = schema_name.schema_id AND o.name = r.table_name AND o.type IN ('U', 'V')
LEFT JOIN sys.columns c ON c.object_id = o.object_id AND c.name = r.column_name
LEFT JOIN sys.types t ON t.user_type_id = c.system_type_id AND t.is_user_defined = 0;

SELECT
    query_group,
    COUNT(*) AS required_columns,
    SUM(CASE WHEN status = 'match' THEN 1 ELSE 0 END) AS matches,
    SUM(CASE WHEN status LIKE '%missing%' THEN 1 ELSE 0 END) AS missing_or_not_visible,
    SUM(CASE WHEN status LIKE 'review%' THEN 1 ELSE 0 END) AS review_items
FROM @checks
GROUP BY query_group
ORDER BY query_group;

SELECT * FROM @checks
WHERE status <> 'match'
ORDER BY query_group, table_name, column_name;

DECLARE @queries TABLE (query_name nvarchar(80), sql_text nvarchar(max));
INSERT INTO @queries VALUES
    (N'current provider SELECT',N'-- Map the current BAU provider scope using upstream code-based classifications.
WITH source_provider AS (
    SELECT
        e.URN,
        e.UKPRN,
        e.LA_code,
        e.GOR_code,
        e.districtAdministrative_code,
        e.administrativeWard_code,
        e.parliamentaryConstituency_code,
        e.lsoa_code,
        e.msoa_code,
        e.UrbanRural_code,
        e.EstablishmentNumber,
        e.EstablishmentName,
        e.WebsiteAddress,
        e.TelephoneNumber,
        e.status_code,
        es.name AS provider_status_name,
        e.OpenDate,
        e.CloseDate,
        e.reasonEstablishmentOpened_code,
        reo.name AS reason_provider_opened_name,
        e.reasonEstablishmentClosed_code,
        rec.name AS reason_provider_closed_name,
        e.lastChangedDate,
        NULLIF(LTRIM(RTRIM(e.type_code)), '''') AS type_code,
        et.name AS type_name,
        et.group_code AS type_group_code,
        e.educationPhase_code,
        NULLIF(LTRIM(RTRIM(e.furtherEducationType_code)), '''') AS furtherEducationType_code,
        NULLIF(LTRIM(RTRIM(e.section41Approved_code)), '''') AS section41Approved_code,
        NULLIF(LTRIM(RTRIM(e.religiousCharacter_code)), '''') AS religiousCharacter_code,
        NULLIF(LTRIM(RTRIM(e.religiousEthos_code)), '''') AS religiousEthos_code,
        NULLIF(LTRIM(RTRIM(e.diocese_code)), '''') AS diocese_code,
        ep.name AS education_phase_name,
        e.gender_code,
        g.name AS gender_name,
        e.admissionsPolicy_code,
        e.boarders_code,
        e.nurseryProvision_code,
        e.officialSixthForm_code,
        ap.name AS admissions_policy_name,
        b.name AS boarding_provision_name,
        np.name AS nursery_provision_name,
        sf.name AS sixth_form_provision_name,
        sp.name AS specialist_provision_type_name,
        e.SchoolCapacity,
        e.NumberOfPupils,
        e.freeSchoolMeals,
        e.percentageOfPupilsReceivingFsm,
        independent_school.CensusDate AS census_date,
        NULLIF(LTRIM(RTRIM(e.typeOfReservedProvision_code)), '''') AS typeOfReservedProvision_code,
        NULLIF(LTRIM(RTRIM(e.specialClasses_code)), '''') AS specialClasses_code,
        e.resourcedProvisionCapacity,
        e.resourcedProvisionOnRoll,
        e.senUnitCapacity,
        e.senUnitOnRoll,
        e.StatutoryLowAge,
        e.StatutoryHighAge,
        e.siteName,
        e.Street,
        e.Locality,
        e.Address3,
        e.Town,
        e.County_code,
        county.name AS County_name,
        e.Postcode,
        e.UPRN
    FROM dbo.Establishment AS e
    -- BAU stores the census date here for academies and maintained schools too.
    -- Keep providers with no corresponding row or no recorded date.
    LEFT JOIN dbo.IndependentSchools AS independent_school
      ON independent_school.URN = e.URN
    LEFT JOIN dbo.County AS county ON county.code=e.County_code
    LEFT JOIN dbo.EstablishmentType AS et
      ON et.code = e.type_code
    LEFT JOIN dbo.EducationPhase AS ep
      ON ep.code = e.educationPhase_code
    LEFT JOIN dbo.Gender AS g
      ON g.code = e.gender_code
    LEFT JOIN dbo.EstablishmentStatus AS es
      ON es.code = e.status_code
    LEFT JOIN dbo.ReasonEstablishmentOpened AS reo
      ON reo.code = e.reasonEstablishmentOpened_code
    LEFT JOIN dbo.ReasonEstablishmentClosed AS rec
      ON rec.code = e.reasonEstablishmentClosed_code
    LEFT JOIN dbo.AdmissionsPolicy ap ON ap.code=e.admissionsPolicy_code
    LEFT JOIN dbo.Boarders b ON b.code=e.boarders_code
    LEFT JOIN dbo.NurseryProvision np ON np.code=e.nurseryProvision_code
    LEFT JOIN dbo.OfficialSixthForm sf ON sf.code=e.officialSixthForm_code
    LEFT JOIN dbo.TypeOfReservedProvision sp ON sp.code=e.typeOfReservedProvision_code
    WHERE e.status_code IN (''1'',''2'',''3'')
)
SELECT
    s.URN AS urn,
    s.UKPRN AS ukprn,
    s.LA_code AS local_authority_code,
    CASE WHEN s.GOR_code IN (''N'',''Z'') THEN NULL ELSE s.GOR_code END AS government_office_region_code,
    CASE WHEN s.districtAdministrative_code IN (''9999'') THEN NULL ELSE s.districtAdministrative_code END AS district_administrative_code,
    CASE WHEN s.administrativeWard_code IN (''999999'') THEN NULL ELSE s.administrativeWard_code END AS administrative_ward_code,
    CASE WHEN s.parliamentaryConstituency_code IN (''999'') THEN NULL ELSE s.parliamentaryConstituency_code END AS parliamentary_constituency_code,
    CASE WHEN s.lsoa_code IN (''999999999'',''N99999999'',''S99999999'') THEN NULL ELSE s.lsoa_code END AS lsoa_code,
    CASE WHEN s.msoa_code IN (''999999999'',''S99999999'') THEN NULL ELSE s.msoa_code END AS msoa_code,
    CASE WHEN s.UrbanRural_code IN (''99'') THEN NULL ELSE s.UrbanRural_code END AS urban_rural_code,
    s.EstablishmentNumber AS provider_number,
    CASE
        WHEN s.LA_code IS NULL OR s.EstablishmentNumber IS NULL THEN NULL
        ELSE CONCAT(s.LA_code, ''/'', RIGHT(CONCAT(''0000'', CAST(s.EstablishmentNumber AS varchar(4))), 4))
    END AS dfe_number,
    s.EstablishmentName AS name,
    NULLIF(LTRIM(RTRIM(s.WebsiteAddress)), '''') AS website,
    NULLIF(LTRIM(RTRIM(s.TelephoneNumber)), '''') AS telephone_number,
    s.status_code AS source_provider_status_code,
    s.provider_status_name AS provider_status,
    CONVERT(varchar(10), s.OpenDate, 23) AS open_date,
    CONVERT(varchar(10), s.CloseDate, 23) AS close_date,
    s.reasonEstablishmentOpened_code AS source_reason_provider_opened_code,
    s.reason_provider_opened_name AS reason_provider_opened,
    s.reasonEstablishmentClosed_code AS source_reason_provider_closed_code,
    s.reason_provider_closed_name AS reason_provider_closed,
    CONVERT(varchar(10), s.lastChangedDate, 23) AS last_changed_date,
    s.type_code AS source_provider_type_code,
    s.type_group_code AS source_provider_type_category_code,
    s.type_name AS source_provider_type,
    -- Target type identities are resolved by code in the PostgreSQL loader.
    s.type_name AS provider_type,
    s.educationPhase_code AS source_education_phase_code,
    s.education_phase_name AS source_education_phase,

    CASE
        WHEN s.education_phase_name IN (''Not applicable'',''Not applicable (education phase)'',''Unknown'') THEN NULL
        ELSE s.education_phase_name
    END AS education_phase,
    s.gender_code AS source_gender_code,
    s.gender_name AS source_gender,
    CASE WHEN s.gender_code IN (''1'',''2'',''3'') THEN CONVERT(integer, s.gender_code) END
        AS gender_of_entry_type_id,
    CASE
        WHEN s.gender_name IN (''Not applicable'',''Not applicable (gender of entry)'',''Unknown'') THEN NULL
        ELSE s.gender_name
    END AS gender_of_entry,
    s.admissionsPolicy_code AS source_admissions_policy_code,
    s.admissions_policy_name AS source_admissions_policy,
    TRY_CONVERT(integer,s.admissionsPolicy_code) AS admissions_policy_id,
    s.admissions_policy_name AS admissions_policy,
    s.boarders_code AS source_boarding_provision_code,
    s.boarding_provision_name AS source_boarding_provision,
    TRY_CONVERT(integer,s.boarders_code) AS boarding_provision_id,
    s.boarding_provision_name AS boarding_provision,
    s.nurseryProvision_code AS source_nursery_provision_code,
    s.nursery_provision_name AS source_nursery_provision,
    TRY_CONVERT(integer,s.nurseryProvision_code) AS nursery_provision_id,
    s.nursery_provision_name AS nursery_provision,
    s.officialSixthForm_code AS source_sixth_form_provision_code,
    s.sixth_form_provision_name AS source_sixth_form_provision,
    TRY_CONVERT(integer,s.officialSixthForm_code) AS sixth_form_provision_id,
    s.sixth_form_provision_name AS sixth_form_provision,
    s.SchoolCapacity AS school_capacity,
    TRY_CONVERT(integer, NULLIF(REPLACE(LTRIM(RTRIM(s.NumberOfPupils)), '','', ''''), '''')) AS pupil_count,
    TRY_CONVERT(integer, NULLIF(REPLACE(LTRIM(RTRIM(s.freeSchoolMeals)), '','', ''''), '''')) AS free_school_meal_measure,
    TRY_CONVERT(decimal(5, 2), NULLIF(REPLACE(LTRIM(RTRIM(s.percentageOfPupilsReceivingFsm)), '','', ''''), ''''))
        AS source_free_school_meal_percentage,
    CONVERT(varchar(10), s.census_date, 23) AS census_date,
    s.typeOfReservedProvision_code AS source_specialist_provision_type_code,
    s.specialist_provision_type_name AS source_specialist_provision_type,
    TRY_CONVERT(integer,s.typeOfReservedProvision_code) AS specialist_provision_type_id,
    s.specialist_provision_type_name AS specialist_provision_type,
    s.resourcedProvisionCapacity AS resourced_provision_capacity,
    s.resourcedProvisionOnRoll AS resourced_provision_pupil_count,
    s.senUnitCapacity AS sen_unit_capacity,
    s.senUnitOnRoll AS sen_unit_pupil_count,
    s.StatutoryLowAge AS lower_statutory_age,
    s.StatutoryHighAge AS upper_statutory_age,
    s.siteName AS main_site_name,
    s.Street AS address_line_1,
    s.Locality AS address_line_2,
    s.Address3 AS address_line_3,
    s.Town AS address_town,
    COALESCE(s.County_name,s.County_code) AS address_county,
    s.Postcode AS address_postcode,
    s.UPRN AS site_uprn,
    s.furtherEducationType_code AS source_further_education_type_code,
    TRY_CONVERT(integer,s.furtherEducationType_code) AS further_education_type_id,
    s.section41Approved_code AS source_section_41_approval_status_code,
    TRY_CONVERT(integer,s.section41Approved_code) AS section_41_approval_status_id,
    s.religiousCharacter_code AS source_religious_character_code,
    TRY_CONVERT(integer,s.religiousCharacter_code) AS religious_character_id,
    s.religiousEthos_code AS source_religious_ethos_code,
    TRY_CONVERT(integer,s.religiousEthos_code) AS religious_ethos_id,
    s.diocese_code AS source_diocese_code,
    CAST(NULL AS integer) AS source_diocese_id,
    -- A derived navigation link, not a copied inspection record or a claim
    -- that Ofsted has published a report for this URN.
    CONCAT(''https://reports.ofsted.gov.uk/search?q='', CONVERT(varchar(6), s.URN)) AS ofsted_link,
    s.specialClasses_code AS source_special_classes_code,
    CASE s.specialClasses_code WHEN ''1'' THEN ''true'' WHEN ''2'' THEN ''false''
         ELSE NULL END AS has_special_classes,
    CAST(SYSUTCDATETIME() AS date) AS source_observed_date
FROM source_provider AS s;
'),
    (N'current dictionary and geography SELECT',N'-- Extract complete source dictionaries and geography for code-based target lookups.
SELECT d.*, CAST(NULL AS nvarchar(32)) AS jurisdiction_name
FROM (
SELECT ''provider_type_category'' AS kind,
       CAST(code AS nvarchar(32)) AS code, name, CAST(archived AS varchar(5)) AS archived,
       CAST(NULL AS nvarchar(32)) AS group_code FROM dbo.EstablishmentTypeGroup
UNION ALL SELECT ''provider_type'',code,name,CAST(archived AS varchar(5)),CAST(group_code AS nvarchar(32)) FROM dbo.EstablishmentType
UNION ALL SELECT ''provider_status'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.EstablishmentStatus
UNION ALL SELECT ''reason_provider_opened'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.ReasonEstablishmentOpened
UNION ALL SELECT ''reason_provider_closed'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.ReasonEstablishmentClosed
UNION ALL SELECT ''education_phase'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.EducationPhase
UNION ALL SELECT ''gender_of_entry_type'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.Gender
UNION ALL SELECT ''admissions_policy'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.AdmissionsPolicy
UNION ALL SELECT ''boarding_provision'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.Boarders
UNION ALL SELECT ''diocese'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.Diocese
UNION ALL SELECT ''further_education_type'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.FurtherEducationType
UNION ALL SELECT ''nursery_provision'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.NurseryProvision
UNION ALL SELECT ''sixth_form_provision'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.OfficialSixthForm
UNION ALL SELECT ''section_41_approval_status'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.Section41Approved
UNION ALL SELECT ''specialist_provision_type'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.TypeOfReservedProvision
UNION ALL SELECT ''religious_character'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.ReligiousCharacter
UNION ALL SELECT ''religious_ethos'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.ReligiousEthos
UNION ALL SELECT ''sen'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.Sen
UNION ALL SELECT ''local_authority_jurisdiction'',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.LocalAuthorityGroup
) d
UNION ALL
SELECT ''local_authority_area'' AS kind, CAST(la.code AS nvarchar(64)) AS code, la.name,
       CAST(NULL AS varchar(5)) AS archived, CAST(NULL AS nvarchar(32)) AS group_code,
       CASE WHEN LOWER(LTRIM(RTRIM(lag.name))) = ''english'' THEN ''English''
            WHEN LOWER(LTRIM(RTRIM(lag.name))) = ''welsh'' THEN ''Welsh'' END AS jurisdiction_name
FROM dbo.LocalAuthority la
LEFT JOIN dbo.LocalAuthorityGroup lag ON lag.code = la.group_code
WHERE la.code <> 0
UNION ALL
SELECT ''government_office_region'', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.GovernmentOfficeRegion WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''district_administrative'', CAST(code AS nvarchar(64)), name, CAST(ISNULL(archived, 0) AS varchar(5)), NULL, NULL
FROM dbo.DistrictAdministrative WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''administrative_ward'', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.AdministrativeWard WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''parliamentary_constituency'', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.ParliamentaryConstituency WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''lsoa'', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.LSOA WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''msoa'', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.MSOA WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''urban_rural'', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.UrbanRural WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0'';
'),
    (N'additional-site query (future)', N'SELECT
    a.urn,
    a.record_number,
    a.siteName AS site_name,
    a.street AS address_line_1,
    a.locality AS address_line_2,
    a.address3 AS address_line_3,
    a.town AS address_town,
    a.county_code AS address_county,
    a.postcode AS address_postcode,
    a.uprn AS site_uprn,
    a.country_code,
    a.easting,
    a.northing
FROM dbo.EstablishmentAdditionalAddresses AS a
ORDER BY a.urn, a.record_number;
');

DECLARE @compilation TABLE (
    query_name nvarchar(80),
    status varchar(30),
    output_columns integer,
    error_number integer,
    error_message nvarchar(4000)
);

DECLARE @query_name nvarchar(80), @sql_text nvarchar(max);
DECLARE query_cursor CURSOR LOCAL FAST_FORWARD FOR
    SELECT query_name, sql_text FROM @queries;

OPEN query_cursor;
FETCH NEXT FROM query_cursor INTO @query_name, @sql_text;

WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        INSERT INTO @compilation
        SELECT
            @query_name,
            CASE WHEN MAX(COALESCE(error_number, 0)) <> 0 THEN 'compilation_failed'
                 WHEN COUNT(*) = 0 THEN 'no_result_metadata'
                 ELSE 'compiled' END,
            COALESCE(SUM(CASE WHEN name IS NULL THEN 0 ELSE 1 END), 0),
            NULLIF(MAX(COALESCE(error_number, 0)), 0),
            NULLIF(MAX(COALESCE(error_message, N'')), N'')
        FROM sys.dm_exec_describe_first_result_set(@sql_text, NULL, 0);
    END TRY
    BEGIN CATCH
        INSERT INTO @compilation VALUES (@query_name, 'compilation_failed', NULL, ERROR_NUMBER(), ERROR_MESSAGE());
    END CATCH;

    FETCH NEXT FROM query_cursor INTO @query_name, @sql_text;
END;

CLOSE query_cursor;
DEALLOCATE query_cursor;

SELECT * FROM @compilation ORDER BY query_name;

SELECT
    'Metadata checks do not validate source values, integer ranges, code coverage or incremental change tracking. The provider probe checks source columns and joins, not the full 75-column transformation. Additional sites are not part of the current combined pipeline. Missing objects can also mean insufficient metadata permissions.' AS interpretation;
