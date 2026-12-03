-- Install checks for replication readiness and aggregate mismatches so ADF can verify the app read model.
CREATE OR REPLACE FUNCTION projection.validate()
RETURNS TABLE (
    normalised_rows integer, establishment_rows integer, search_rows integer,
    establishment_mismatches integer, search_mismatches integer,
    ready_tables integer, expected_tables integer, queued_rows integer,
    projection_enabled boolean, validation_passed boolean
)
LANGUAGE sql SET search_path = pg_catalog AS $$
WITH expected AS MATERIALIZED (
    SELECT v.urn::text AS urn, v.payload::jsonb AS payload
    FROM etl.gias2_establishment_read_model v
), measurements AS (
    SELECT
        (SELECT count(*)::integer FROM expected) AS normalised_rows,
        (SELECT count(*)::integer FROM core.establishment_aggregate) AS establishment_rows,
        (SELECT count(*)::integer FROM core.search_aggregate WHERE provider_category='Establishment') AS search_rows,
        (SELECT count(*)::integer FROM expected e FULL JOIN core.establishment_aggregate a USING(urn)
         WHERE e.urn IS NULL OR a.urn IS NULL OR
           to_jsonb(jsonb_populate_record(NULL::core.establishment_aggregate,e.payload)) - 'establishment_aggregate_id'
           IS DISTINCT FROM to_jsonb(a) - 'establishment_aggregate_id') AS establishment_mismatches,
        (SELECT count(*)::integer FROM expected e FULL JOIN
             (SELECT * FROM core.search_aggregate WHERE provider_category='Establishment') a ON a.provider_id=e.urn
         WHERE e.urn IS NULL OR a.provider_id IS NULL OR
           to_jsonb(jsonb_populate_record(NULL::core.search_aggregate,projection.search_payload(e.payload))) - 'search_aggregate_id'
           IS DISTINCT FROM to_jsonb(a) - 'search_aggregate_id') AS search_mismatches,
        (SELECT count(*)::integer FROM pg_subscription_rel r JOIN pg_subscription s ON s.oid=r.srsubid
         WHERE s.subname='epr_gias2_read_model' AND r.srsubstate='r') AS ready_tables,
        20 AS expected_tables,
        (SELECT count(*)::integer FROM projection.refresh_queue) AS queued_rows,
        (SELECT enabled FROM projection.settings) AS projection_enabled
)
SELECT m.*, m.normalised_rows>0 AND m.normalised_rows=m.establishment_rows
    AND m.normalised_rows=m.search_rows AND m.establishment_mismatches=0 AND m.search_mismatches=0
    AND m.ready_tables=m.expected_tables AND m.queued_rows=0 AND m.projection_enabled
    AND EXISTS(SELECT FROM pg_stat_subscription WHERE subname='epr_gias2_read_model' AND pid IS NOT NULL)
FROM measurements m;
$$;
