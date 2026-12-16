-- Read all in-scope BAU URNs so missing or out-of-scope imported providers are retained for review.
SELECT CONVERT(int,URN) AS urn,COUNT_BIG(*) OVER() AS source_rows
FROM dbo.Establishment WHERE status_code IN ('1','2','3');
