-- Extract BAU geography reference data so the GIAS2 loader can resolve establishment relationships.
SELECT 'local_authority' AS kind, CAST(la.code AS nvarchar(64)) AS code, la.name,
       CASE WHEN LOWER(LTRIM(RTRIM(lag.name))) = 'english' THEN 'English'
            WHEN LOWER(LTRIM(RTRIM(lag.name))) = 'welsh' THEN 'Welsh' END AS jurisdiction_name,
       CAST(NULL AS varchar(5)) AS archived
FROM dbo.LocalAuthority la
LEFT JOIN dbo.LocalAuthorityGroup lag ON lag.code = la.group_code
WHERE la.code <> 0
UNION ALL
SELECT 'government_office_region', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.GovernmentOfficeRegion WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'district_administrative', CAST(code AS nvarchar(64)), name, NULL, CAST(ISNULL(archived, 0) AS varchar(5))
FROM dbo.DistrictAdministrative WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'administrative_ward', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.AdministrativeWard WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'parliamentary_constituency', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.ParliamentaryConstituency WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'lsoa', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.LSOA WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'msoa', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.MSOA WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0'
UNION ALL
SELECT 'urban_rural', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.UrbanRural WHERE NULLIF(LTRIM(RTRIM(code)), '') IS NOT NULL AND LTRIM(RTRIM(code)) <> '0';
