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
    (N'establishments', N'Establishment', N'URN', N'integer'),
    (N'establishments', N'Establishment', N'UKPRN', N'numeric'),
    (N'establishments', N'Establishment', N'LA_code', N'code'),
    (N'establishments', N'Establishment', N'GOR_code', N'code'),
    (N'establishments', N'Establishment', N'districtAdministrative_code', N'code'),
    (N'establishments', N'Establishment', N'administrativeWard_code', N'code'),
    (N'establishments', N'Establishment', N'parliamentaryConstituency_code', N'code'),
    (N'establishments', N'Establishment', N'lsoa_code', N'code'),
    (N'establishments', N'Establishment', N'msoa_code', N'code'),
    (N'establishments', N'Establishment', N'UrbanRural_code', N'code'),
    (N'establishments', N'Establishment', N'EstablishmentNumber', N'integer'),
    (N'establishments', N'Establishment', N'EstablishmentName', N'text'),
    (N'establishments', N'Establishment', N'WebsiteAddress', N'text'),
    (N'establishments', N'Establishment', N'TelephoneNumber', N'text'),
    (N'establishments', N'Establishment', N'status_code', N'code'),
    (N'establishments', N'Establishment', N'OpenDate', N'date'),
    (N'establishments', N'Establishment', N'CloseDate', N'date'),
    (N'establishments', N'Establishment', N'reasonEstablishmentOpened_code', N'code'),
    (N'establishments', N'Establishment', N'reasonEstablishmentClosed_code', N'code'),
    (N'establishments', N'Establishment', N'lastChangedDate', N'date'),
    (N'establishments', N'Establishment', N'type_code', N'code'),
    (N'establishments', N'Establishment', N'educationPhase_code', N'code'),
    (N'establishments', N'Establishment', N'gender_code', N'code'),
    (N'establishments', N'Establishment', N'admissionsPolicy_code', N'code'),
    (N'establishments', N'Establishment', N'boarders_code', N'code'),
    (N'establishments', N'Establishment', N'nurseryProvision_code', N'code'),
    (N'establishments', N'Establishment', N'officialSixthForm_code', N'code'),
    (N'establishments', N'Establishment', N'SchoolCapacity', N'integer'),
    (N'establishments', N'Establishment', N'NumberOfPupils', N'numeric_or_text'),
    (N'establishments', N'Establishment', N'freeSchoolMeals', N'numeric_or_text'),
    (N'establishments', N'Establishment', N'percentageOfPupilsReceivingFsm', N'numeric_or_text'),
    (N'establishments', N'Establishment', N'typeOfReservedProvision_code', N'code'),
    (N'establishments', N'Establishment', N'resourcedProvisionCapacity', N'integer'),
    (N'establishments', N'Establishment', N'resourcedProvisionOnRoll', N'integer'),
    (N'establishments', N'Establishment', N'senUnitCapacity', N'integer'),
    (N'establishments', N'Establishment', N'senUnitOnRoll', N'integer'),
    (N'establishments', N'Establishment', N'StatutoryLowAge', N'integer'),
    (N'establishments', N'Establishment', N'StatutoryHighAge', N'integer'),
    (N'establishments', N'Establishment', N'siteName', N'text'),
    (N'establishments', N'Establishment', N'Street', N'text'),
    (N'establishments', N'Establishment', N'Locality', N'text'),
    (N'establishments', N'Establishment', N'Address3', N'text'),
    (N'establishments', N'Establishment', N'Town', N'text'),
    (N'establishments', N'Establishment', N'County_code', N'code'),
    (N'establishments', N'Establishment', N'Postcode', N'text'),
    (N'establishments', N'Establishment', N'UPRN', N'integer'),
    (N'establishments', N'EstablishmentType', N'code', N'code'),
    (N'establishments', N'EstablishmentType', N'name', N'text'),
    (N'establishments', N'EducationPhase', N'code', N'code'),
    (N'establishments', N'EducationPhase', N'name', N'text'),
    (N'establishments', N'Gender', N'code', N'code'),
    (N'establishments', N'Gender', N'name', N'text'),
    (N'establishments', N'EstablishmentStatus', N'code', N'code'),
    (N'establishments', N'EstablishmentStatus', N'name', N'text'),
    (N'establishments', N'ReasonEstablishmentOpened', N'code', N'code'),
    (N'establishments', N'ReasonEstablishmentOpened', N'name', N'text'),
    (N'establishments', N'ReasonEstablishmentClosed', N'code', N'code'),
    (N'establishments', N'ReasonEstablishmentClosed', N'name', N'text'),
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
    (N'establishment source columns and joins', N'SELECT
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
        es.name AS establishment_status_name,
        e.OpenDate,
        e.CloseDate,
        e.reasonEstablishmentOpened_code,
        reo.name AS reason_establishment_opened_name,
        e.reasonEstablishmentClosed_code,
        rec.name AS reason_establishment_closed_name,
        e.lastChangedDate,
        e.type_code,
        et.name AS type_name,
        e.educationPhase_code,
        ep.name AS education_phase_name,
        e.gender_code,
        g.name AS gender_name,
        e.admissionsPolicy_code,
        e.boarders_code,
        e.nurseryProvision_code,
        e.officialSixthForm_code,
        e.SchoolCapacity,
        e.NumberOfPupils,
        e.freeSchoolMeals,
        e.percentageOfPupilsReceivingFsm,
        e.typeOfReservedProvision_code,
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
        e.Postcode,
        e.UPRN
    FROM dbo.Establishment AS e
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
      ON rec.code = e.reasonEstablishmentClosed_code'),
    (N'BAU geography reference query', N'SELECT ''local_authority'' AS kind, CAST(la.code AS nvarchar(64)) AS code, la.name,
       CASE WHEN LOWER(LTRIM(RTRIM(lag.name))) = ''english'' THEN ''English''
            WHEN LOWER(LTRIM(RTRIM(lag.name))) = ''welsh'' THEN ''Welsh'' END AS jurisdiction_name,
       CAST(NULL AS varchar(5)) AS archived
FROM dbo.LocalAuthority la
LEFT JOIN dbo.LocalAuthorityGroup lag ON lag.code = la.group_code
WHERE la.code <> 0
UNION ALL
SELECT ''government_office_region'', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.GovernmentOfficeRegion WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''district_administrative'', CAST(code AS nvarchar(64)), name, NULL, CAST(ISNULL(archived, 0) AS varchar(5))
FROM dbo.DistrictAdministrative WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''administrative_ward'', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.AdministrativeWard WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''parliamentary_constituency'', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.ParliamentaryConstituency WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''lsoa'', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.LSOA WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''msoa'', CAST(code AS nvarchar(64)), name, NULL, NULL
FROM dbo.MSOA WHERE NULLIF(LTRIM(RTRIM(code)), '''') IS NOT NULL AND LTRIM(RTRIM(code)) <> ''0''
UNION ALL
SELECT ''urban_rural'', CAST(code AS nvarchar(64)), name, NULL, NULL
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
    'Metadata checks do not validate source values, integer ranges, code coverage or incremental change tracking. The establishment probe checks source columns and joins, not the full 75-column transformation. Additional sites are not part of the current combined pipeline. Missing objects can also mean insufficient metadata permissions.' AS interpretation;
