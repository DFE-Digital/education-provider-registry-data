-- Extract complete source dictionaries and geography for code-based target lookups.
SELECT d.*, CAST(NULL AS nvarchar(32)) AS jurisdiction_name
FROM (
SELECT 'provider_type_category' AS kind,
       CAST(code AS nvarchar(32)) AS code, name, CAST(archived AS varchar(5)) AS archived,
       CAST(NULL AS nvarchar(32)) AS group_code FROM dbo.EstablishmentTypeGroup
UNION ALL SELECT 'provider_type',code,name,CAST(archived AS varchar(5)),CAST(group_code AS nvarchar(32)) FROM dbo.EstablishmentType
UNION ALL SELECT 'provider_status',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.EstablishmentStatus
UNION ALL SELECT 'reason_provider_opened',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.ReasonEstablishmentOpened
UNION ALL SELECT 'reason_provider_closed',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.ReasonEstablishmentClosed
UNION ALL SELECT 'education_phase',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.EducationPhase
UNION ALL SELECT 'gender_of_entry_type',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.Gender
UNION ALL SELECT 'admissions_policy',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.AdmissionsPolicy
UNION ALL SELECT 'boarding_provision',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.Boarders
UNION ALL SELECT 'diocese',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.Diocese
UNION ALL SELECT 'further_education_type',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.FurtherEducationType
UNION ALL SELECT 'nursery_provision',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.NurseryProvision
UNION ALL SELECT 'sixth_form_provision',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.OfficialSixthForm
UNION ALL SELECT 'section_41_approval_status',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.Section41Approved
UNION ALL SELECT 'specialist_provision_type',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.TypeOfReservedProvision
UNION ALL SELECT 'religious_character',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.ReligiousCharacter
UNION ALL SELECT 'religious_ethos',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.ReligiousEthos
UNION ALL SELECT 'sen',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.Sen
UNION ALL SELECT 'local_authority_jurisdiction',code,name,CAST(archived AS varchar(5)),NULL FROM dbo.LocalAuthorityGroup
) d
UNION ALL
SELECT 'local_authority_area' AS kind, CAST(la.code AS nvarchar(64)) AS code, la.name,
       CAST(NULL AS varchar(5)) AS archived, CAST(NULL AS nvarchar(32)) AS group_code,
       CASE WHEN LOWER(LTRIM(RTRIM(lag.name))) = 'english' THEN 'English'
            WHEN LOWER(LTRIM(RTRIM(lag.name))) = 'welsh' THEN 'Welsh' END AS jurisdiction_name
FROM dbo.LocalAuthority la
LEFT JOIN dbo.LocalAuthorityGroup lag ON lag.code = la.group_code
WHERE la.code <> 0
UNION ALL
SELECT 'government_office_region', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.GovernmentOfficeRegion WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'district_administrative', CAST(code AS nvarchar(64)), name, CAST(ISNULL(archived, 0) AS varchar(5)), NULL, NULL
FROM dbo.DistrictAdministrative WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'administrative_ward', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.AdministrativeWard WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'parliamentary_constituency', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.ParliamentaryConstituency WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'lsoa', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.LSOA WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'msoa', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.MSOA WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'urban_rural', CAST(code AS nvarchar(64)), name, NULL, NULL, NULL
FROM dbo.UrbanRural WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0';
