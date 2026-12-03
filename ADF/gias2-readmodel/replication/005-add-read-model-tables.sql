-- Extend an existing publication with pupil measures and provision lookups so those fields reach the app projections.
BEGIN;
DO $$ BEGIN
    IF current_database() IS DISTINCT FROM COALESCE(nullif(current_setting('epr.expected_database',true),''),'GIAS2TestdB') THEN
        RAISE EXCEPTION 'Connected to an unexpected primary database';
    END IF;
END $$;
GRANT SELECT ON establishment.capacity_and_pupil_measures TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                  AND schemaname='establishment' AND tablename='capacity_and_pupil_measures') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE establishment.capacity_and_pupil_measures;
    END IF;
END $$;
GRANT SELECT ON establishment.admissions_policy TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                  AND schemaname='establishment' AND tablename='admissions_policy') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE establishment.admissions_policy;
    END IF;
END $$;
GRANT SELECT ON establishment.boarding_provision TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                  AND schemaname='establishment' AND tablename='boarding_provision') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE establishment.boarding_provision;
    END IF;
END $$;
GRANT SELECT ON establishment.nursery_provision TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                  AND schemaname='establishment' AND tablename='nursery_provision') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE establishment.nursery_provision;
    END IF;
END $$;
GRANT SELECT ON establishment.sixth_form_provision TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                  AND schemaname='establishment' AND tablename='sixth_form_provision') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE establishment.sixth_form_provision;
    END IF;
END $$;
COMMIT;
