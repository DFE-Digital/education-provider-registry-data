-- Report BAU values that may violate target constraints so data issues can be reviewed before loading.
SELECT s.URN AS urn, s.EstablishmentName AS name, v.issue, v.source_value
FROM dbo.Establishment AS s
CROSS APPLY(
    SELECT TRY_CONVERT(integer, NULLIF(REPLACE(LTRIM(RTRIM(s.NumberOfPupils)), ',', ''), '')) AS pupils,
           TRY_CONVERT(integer, NULLIF(REPLACE(LTRIM(RTRIM(s.freeSchoolMeals)), ',', ''), '')) AS fsm,
           TRY_CONVERT(decimal(5, 2), NULLIF(REPLACE(LTRIM(RTRIM(s.percentageOfPupilsReceivingFsm)),
               ',', ''), '')) AS fsm_percentage
) AS n
CROSS APPLY(VALUES
    ('urn_outside_target_range', CASE WHEN s.URN IS NULL OR s.URN NOT BETWEEN 1
        AND 999999 THEN COALESCE(CONVERT(varchar(30), s.URN), '<NULL>') END),
    ('ukprn_outside_target_range', CASE WHEN s.UKPRN NOT BETWEEN 10000000
        AND 99999999 THEN CONVERT(varchar(30), s.UKPRN) END),
    ('provider_number_outside_target_range', CASE WHEN s.EstablishmentNumber NOT BETWEEN 1
        AND 9999 THEN CONVERT(varchar(30), s.EstablishmentNumber) END),
    ('missing_name', CASE WHEN NULLIF(LTRIM(RTRIM(s.EstablishmentName)), '') IS NULL THEN '<NULL/blank>' END),
    ('close_date_before_open_date', CASE WHEN s.CloseDate < s.OpenDate THEN CONCAT(CONVERT(varchar(10),
        s.OpenDate, 23), ' / ', CONVERT(varchar(10), s.CloseDate, 23)) END),
    ('reversed_statutory_age_range', CASE WHEN s.StatutoryHighAge < s.StatutoryLowAge THEN CONCAT(s.StatutoryLowAge,
        ' / ', s.StatutoryHighAge) END),
    ('incomplete_statutory_age_range', CASE WHEN (s.StatutoryLowAge IS NULL
        AND s.StatutoryHighAge IS NOT NULL) OR (s.StatutoryLowAge IS NOT NULL
        AND s.StatutoryHighAge IS NULL) THEN CONCAT(COALESCE(CONVERT(varchar(30),
        s.StatutoryLowAge), '<NULL>'), ' / ', COALESCE(CONVERT(varchar(30),
        s.StatutoryHighAge), '<NULL>')) END),
    ('unparseable_pupil_count', CASE WHEN NULLIF(LTRIM(RTRIM(s.NumberOfPupils)),
        '') IS NOT NULL AND n.pupils IS NULL THEN s.NumberOfPupils END),
    ('unparseable_fsm_measure', CASE WHEN NULLIF(LTRIM(RTRIM(s.freeSchoolMeals)),
        '') IS NOT NULL AND n.fsm IS NULL THEN s.freeSchoolMeals END),
    ('unparseable_fsm_percentage', CASE WHEN NULLIF(LTRIM(RTRIM(s.percentageOfPupilsReceivingFsm)),
        '') IS NOT NULL AND n.fsm_percentage IS NULL THEN s.percentageOfPupilsReceivingFsm END),
    ('negative_school_capacity', CASE WHEN s.SchoolCapacity < 0 THEN CONVERT(varchar(30), s.SchoolCapacity) END),
    ('negative_pupil_count', CASE WHEN n.pupils < 0 THEN CONVERT(varchar(30), n.pupils) END),
    ('negative_fsm_measure', CASE WHEN n.fsm < 0 THEN CONVERT(varchar(30), n.fsm) END),
    ('fsm_percentage_outside_0_to_100', CASE WHEN n.fsm_percentage < 0
        OR n.fsm_percentage > 100 THEN CONVERT(varchar(30), n.fsm_percentage) END),
    ('negative_resourced_capacity', CASE WHEN s.resourcedProvisionCapacity < 0 THEN CONVERT(varchar(30),
        s.resourcedProvisionCapacity) END),
    ('negative_resourced_pupil_count', CASE WHEN s.resourcedProvisionOnRoll < 0 THEN CONVERT(varchar(30),
        s.resourcedProvisionOnRoll) END),
    ('resourced_pupils_above_target_capacity', CASE WHEN s.typeOfReservedProvision_code IN ('1',
        '3') AND s.resourcedProvisionOnRoll > s.resourcedProvisionCapacity THEN CONCAT(s.resourcedProvisionOnRoll,
        ' pupils / ', s.resourcedProvisionCapacity, ' capacity') END),
    ('missing_resourced_measures', CASE WHEN s.typeOfReservedProvision_code IN ('1',
        '3') AND s.resourcedProvisionCapacity IS NULL AND s.resourcedProvisionOnRoll IS NULL THEN '<both NULL>' END),
    ('negative_sen_capacity', CASE WHEN s.senUnitCapacity < 0 THEN CONVERT(varchar(30), s.senUnitCapacity) END),
    ('negative_sen_pupil_count', CASE WHEN s.senUnitOnRoll < 0 THEN CONVERT(varchar(30), s.senUnitOnRoll) END),
    ('missing_sen_measures', CASE WHEN s.typeOfReservedProvision_code IN ('2',
        '3') AND s.senUnitCapacity IS NULL AND s.senUnitOnRoll IS NULL THEN '<both NULL>' END),
    ('unknown_status_code', CASE WHEN s.status_code IS NULL OR s.status_code NOT IN ('1',
        '2', '3', '4') THEN COALESCE(s.status_code, '<NULL>') END),
    ('missing_gender_reference', CASE WHEN NULLIF(LTRIM(RTRIM(s.gender_code)), '') IS NOT NULL
        AND NOT EXISTS(SELECT 1 FROM dbo.Gender r WHERE r.code=s.gender_code) THEN s.gender_code END),
    ('missing_admissions_reference', CASE WHEN NULLIF(LTRIM(RTRIM(s.admissionsPolicy_code)), '') IS NOT NULL
        AND NOT EXISTS(SELECT 1 FROM dbo.AdmissionsPolicy r WHERE r.code=s.admissionsPolicy_code) THEN s.admissionsPolicy_code END),
    ('missing_boarding_reference', CASE WHEN NULLIF(LTRIM(RTRIM(s.boarders_code)), '') IS NOT NULL
        AND NOT EXISTS(SELECT 1 FROM dbo.Boarders r WHERE r.code=s.boarders_code) THEN s.boarders_code END),
    ('missing_nursery_reference', CASE WHEN NULLIF(LTRIM(RTRIM(s.nurseryProvision_code)), '') IS NOT NULL
        AND NOT EXISTS(SELECT 1 FROM dbo.NurseryProvision r WHERE r.code=s.nurseryProvision_code) THEN s.nurseryProvision_code END),
    ('missing_sixth_form_reference', CASE WHEN NULLIF(LTRIM(RTRIM(s.officialSixthForm_code)), '') IS NOT NULL
        AND NOT EXISTS(SELECT 1 FROM dbo.OfficialSixthForm r WHERE r.code=s.officialSixthForm_code) THEN s.officialSixthForm_code END),
    ('missing_specialist_reference', CASE WHEN NULLIF(LTRIM(RTRIM(s.typeOfReservedProvision_code)), '') IS NOT NULL
        AND NOT EXISTS(SELECT 1 FROM dbo.TypeOfReservedProvision r WHERE r.code=s.typeOfReservedProvision_code) THEN s.typeOfReservedProvision_code END)
) AS v(issue, source_value)
WHERE v.source_value IS NOT NULL AND s.status_code IN ('1','2','3')
ORDER BY v.issue, s.URN;
