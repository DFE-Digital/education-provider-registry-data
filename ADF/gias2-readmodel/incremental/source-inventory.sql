-- Read all BAU URNs and the source row count so the loader can detect missing imported establishments.
SELECT CONVERT(int,URN) AS urn,COUNT_BIG(*) OVER() AS source_rows
FROM dbo.Establishment;
