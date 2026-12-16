-- Capture the rowversion bound and a fingerprint of dictionaries and joined census data.
DECLARE @upper_exclusive binary(8)=MIN_ACTIVE_ROWVERSION();
SET TRANSACTION ISOLATION LEVEL SNAPSHOT;
BEGIN TRANSACTION;
SELECT CONVERT(varchar(18),@upper_exclusive,1) AS upper_exclusive,
       LOWER(CONVERT(char(64),HASHBYTES('SHA2_256',CONCAT(CAST('' AS nvarchar(max)),
    (SELECT code,name FROM dbo.[County] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[EstablishmentTypeGroup] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived,group_code FROM dbo.[EstablishmentType] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[EstablishmentStatus] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[ReasonEstablishmentOpened] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[ReasonEstablishmentClosed] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[EducationPhase] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[Gender] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[AdmissionsPolicy] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[Boarders] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[Diocese] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[FurtherEducationType] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[NurseryProvision] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[OfficialSixthForm] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[Section41Approved] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[TypeOfReservedProvision] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[ReligiousCharacter] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[ReligiousEthos] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[Sen] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[LocalAuthorityGroup] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,group_code FROM dbo.[LocalAuthority] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name FROM dbo.[GovernmentOfficeRegion] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name,archived FROM dbo.[DistrictAdministrative] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name FROM dbo.[AdministrativeWard] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name FROM dbo.[ParliamentaryConstituency] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name FROM dbo.[LSOA] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name FROM dbo.[MSOA] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT code,name FROM dbo.[UrbanRural] ORDER BY code FOR JSON PATH, INCLUDE_NULL_VALUES),
    (SELECT URN,CensusDate FROM dbo.[IndependentSchools] ORDER BY URN FOR JSON PATH, INCLUDE_NULL_VALUES)
)),2)) AS reference_fingerprint;
COMMIT;
