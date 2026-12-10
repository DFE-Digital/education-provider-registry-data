-- Install batch checks and run summaries to confirm accepted providers have their required target records.
BEGIN;
CREATE TABLE IF NOT EXISTS etl.establishment_snapshot_run_summary(
    batch_id text NOT NULL,
    verification_run_id text NOT NULL,
    validation_passed boolean NOT NULL,
    staged_rows integer NOT NULL,
    reference_rows integer NOT NULL,
    accepted_rows integer NOT NULL,
    rejected_rows integer NOT NULL,
    inserted_rows integer NOT NULL,
    updated_rows integer NOT NULL,
    unchanged_rows integer NOT NULL,
    missing_establishments integer NOT NULL,
    missing_geography integer NOT NULL,
    missing_lifecycle integer NOT NULL,
    missing_admissions integer NOT NULL,
    invalid_main_sites integer NOT NULL,
    first_establishment_received_at timestamptz,
    applied_at timestamptz NOT NULL,
    verified_at timestamptz NOT NULL,
    staging_to_verification_seconds numeric NOT NULL,
    PRIMARY KEY(batch_id, verification_run_id)
);

CREATE OR REPLACE FUNCTION etl.verify_establishment_snapshot(p_batch_id text, p_verification_run_id text)
RETURNS SETOF etl.establishment_snapshot_run_summary
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE
    loaded etl.establishment_snapshot_load % ROWTYPE;
BEGIN
    IF nullif(btrim(p_verification_run_id), '') IS NULL THEN
        RAISE EXCEPTION 'A verification run ID is required';
    END IF;
    SELECT * INTO loaded FROM etl.establishment_snapshot_load l WHERE l.batch_id = p_batch_id || ':valid';
    IF NOT FOUND THEN RAISE EXCEPTION 'No successfully applied batch for %', p_batch_id;
    END IF;

    LOCK TABLE education_provider.provider, education_provider.provider_geography,
        education_provider.provider_lifecycle, education_provider.education_admissions_and_provision,
        education_provider.provider_to_site, education_provider.site, education_provider.address,
        etl.establishment_snapshot_stage, etl.establishment_snapshot_rejection IN SHARE MODE;

    RETURN QUERY
    WITH accepted AS (
        SELECT s.urn, num_nonnulls(nullif(s.local_authority_code,'0'),nullif(s.government_office_region_code,'0'),
            nullif(s.district_administrative_code,'0'),nullif(s.administrative_ward_code,'0'),
            nullif(s.parliamentary_constituency_code,'0'),nullif(s.lsoa_code,'0'),nullif(s.msoa_code,'0'),
            nullif(s.urban_rural_code,'0'))>0 AS needs_geography
        FROM etl.establishment_snapshot_stage s WHERE s.batch_id=p_batch_id || ':valid'
    ), target_checks AS (
        SELECT count(*)::integer AS accepted_rows,
            count(*) FILTER (WHERE e.provider_id IS NULL)::integer AS missing_establishments,
            count(*) FILTER (WHERE v.needs_geography AND g.provider_id IS NULL)::integer AS missing_geography,
            count(*) FILTER (WHERE l.provider_id IS NULL)::integer AS missing_lifecycle,
            count(*) FILTER (WHERE a.provider_id IS NULL)::integer AS missing_admissions,
            count(*) FILTER (WHERE sites.main_count <> 1 OR sites.complete_count <> 1)::integer AS invalid_main_sites
        FROM accepted v
        LEFT JOIN education_provider.provider e ON e.urn = v.urn
        LEFT JOIN education_provider.provider_geography g USING (provider_id)
        LEFT JOIN education_provider.provider_lifecycle l USING (provider_id)
        LEFT JOIN education_provider.education_admissions_and_provision a USING (provider_id)
        CROSS JOIN LATERAL(
            SELECT count(*) AS main_count, count(ad.address_id) AS complete_count
            FROM education_provider.provider_to_site link
            LEFT JOIN education_provider.site site USING (site_id)
            LEFT JOIN education_provider.address ad USING (address_id)
            WHERE link.provider_id = e.provider_id AND link.is_main_site
        ) sites
    ), source_counts AS (
        SELECT count(*)::integer AS staged_rows, count(DISTINCT s.urn)::integer AS distinct_urns,
            min(s.received_at) AS first_received
        FROM etl.establishment_snapshot_stage s WHERE s.batch_id = p_batch_id
    ), rejected AS (
        SELECT count(*)::integer AS rejected_rows FROM etl.establishment_snapshot_rejection r WHERE r.batch_id = p_batch_id
    ), checks AS (
        SELECT c.*, s.*, r.rejected_rows,
            s.staged_rows = s.distinct_urns AND s.staged_rows = c.accepted_rows + r.rejected_rows
            AND c.accepted_rows = loaded.staged_rows
            AND c.missing_establishments + c.missing_geography + c.missing_lifecycle + c.missing_admissions + c.invalid_main_sites = 0
            AND NOT EXISTS (SELECT 1 FROM accepted v JOIN etl.establishment_snapshot_rejection x ON x.urn = v.urn WHERE x.batch_id = p_batch_id)
            AND NOT EXISTS (SELECT 1 FROM accepted v WHERE NOT EXISTS (SELECT 1 FROM etl.establishment_snapshot_stage x WHERE x.batch_id = p_batch_id
                AND x.urn = v.urn))
            AND NOT EXISTS (SELECT 1 FROM etl.establishment_snapshot_rejection x WHERE x.batch_id = p_batch_id
                AND NOT EXISTS (SELECT 1 FROM etl.establishment_snapshot_stage y WHERE y.batch_id = p_batch_id
                AND y.urn = x.urn))
            AS passed
        FROM target_checks c CROSS JOIN source_counts s CROSS JOIN rejected r
    )
    INSERT INTO etl.establishment_snapshot_run_summary
    SELECT p_batch_id, p_verification_run_id, c.passed, c.staged_rows,
        loaded.reference_rows, c.accepted_rows, c.rejected_rows,
        loaded.inserted_rows, loaded.updated_rows, loaded.unchanged_rows,
        c.missing_establishments, c.missing_geography, c.missing_lifecycle,
            c.missing_admissions, c.invalid_main_sites,
        c.first_received, loaded.applied_at, clock_timestamp(),
        extract(epoch FROM clock_timestamp() - coalesce(c.first_received, loaded.applied_at))
    FROM checks c
    ON CONFLICT(batch_id, verification_run_id) DO UPDATE SET
        validation_passed = EXCLUDED.validation_passed, staged_rows = EXCLUDED.staged_rows,
        reference_rows = EXCLUDED.reference_rows, accepted_rows = EXCLUDED.accepted_rows,
            rejected_rows = EXCLUDED.rejected_rows,
        inserted_rows = EXCLUDED.inserted_rows, updated_rows = EXCLUDED.updated_rows,
            unchanged_rows = EXCLUDED.unchanged_rows,
        missing_establishments = EXCLUDED.missing_establishments, missing_geography = EXCLUDED.missing_geography,
        missing_lifecycle = EXCLUDED.missing_lifecycle, missing_admissions = EXCLUDED.missing_admissions,
        invalid_main_sites = EXCLUDED.invalid_main_sites, first_establishment_received_at = EXCLUDED.first_establishment_received_at,
        applied_at = EXCLUDED.applied_at, verified_at = EXCLUDED.verified_at,
        staging_to_verification_seconds = EXCLUDED.staging_to_verification_seconds
    RETURNING *;
END;
$$;
COMMIT;
