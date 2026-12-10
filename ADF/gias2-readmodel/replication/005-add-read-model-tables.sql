-- Extend an existing publication with pupil measures and provision lookups so those fields reach the app projections.
BEGIN;
DO $$ BEGIN
    IF to_regclass('education_provider.local_authority_area') IS NULL THEN
        RAISE EXCEPTION 'Previous GIAS2 model detected. Use a fresh v2 pair or a reviewed coordinated migration; do not refresh the old subscription against this model.';
    END IF;
END $$;
DO $$ BEGIN
    IF current_database() IS DISTINCT FROM COALESCE(nullif(current_setting('epr.expected_database',true),''),'GIAS2TestdB') THEN
        RAISE EXCEPTION 'Connected to an unexpected primary database';
    END IF;
END $$;
GRANT SELECT ON education_provider.capacity_and_pupil_measures TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                  AND schemaname='education_provider' AND tablename='capacity_and_pupil_measures') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.capacity_and_pupil_measures;
    END IF;
END $$;
GRANT SELECT ON education_provider.admissions_policy TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                  AND schemaname='education_provider' AND tablename='admissions_policy') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.admissions_policy;
    END IF;
END $$;
GRANT SELECT ON education_provider.boarding_provision TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                  AND schemaname='education_provider' AND tablename='boarding_provision') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.boarding_provision;
    END IF;
END $$;
GRANT SELECT ON education_provider.nursery_provision TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                  AND schemaname='education_provider' AND tablename='nursery_provision') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.nursery_provision;
    END IF;
END $$;
GRANT SELECT ON education_provider.sixth_form_provision TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                  AND schemaname='education_provider' AND tablename='sixth_form_provision') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.sixth_form_provision;
    END IF;
END $$;

GRANT SELECT ON education_provider.provider_type_category TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model' AND schemaname='education_provider' AND tablename='provider_type_category') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.provider_type_category;
    END IF;
END $$;

GRANT SELECT ON education_provider.academy_route TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model' AND schemaname='education_provider' AND tablename='academy_route') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.academy_route;
    END IF;
END $$;

GRANT SELECT ON education_provider.further_education_type TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model' AND schemaname='education_provider' AND tablename='further_education_type') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.further_education_type;
    END IF;
END $$;

GRANT SELECT ON education_provider.section_41_approval_status TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model' AND schemaname='education_provider' AND tablename='section_41_approval_status') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.section_41_approval_status;
    END IF;
END $$;

GRANT SELECT ON education_provider.religious_character TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model' AND schemaname='education_provider' AND tablename='religious_character') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.religious_character;
    END IF;
END $$;

GRANT SELECT ON education_provider.religious_ethos TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model' AND schemaname='education_provider' AND tablename='religious_ethos') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.religious_ethos;
    END IF;
END $$;

GRANT SELECT ON education_provider.diocese TO epr_gias2_replication;
DO $$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model' AND schemaname='education_provider' AND tablename='diocese') THEN
        ALTER PUBLICATION epr_gias2_read_model ADD TABLE education_provider.diocese;
    END IF;
END $$;
COMMIT;
