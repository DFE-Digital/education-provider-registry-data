-- Rename the December establishment model to the upstream education-provider model without rewriting data.
BEGIN;
SET LOCAL lock_timeout='30s';
DO $$
DECLARE r record;
BEGIN
    IF nullif(current_setting('epr.expected_database',true),'') IS DISTINCT FROM current_database() THEN
        RAISE EXCEPTION 'Set epr.expected_database to the intended database before running this migration';
    END IF;
    IF to_regnamespace('education_provider') IS NOT NULL THEN
        IF to_regnamespace('establishment') IS NOT NULL OR to_regclass('education_provider.provider') IS NULL THEN
            RAISE EXCEPTION 'Ambiguous or unsupported provider schema';
        END IF;
        RETURN;
    END IF;
    IF to_regclass('establishment.local_authority_area') IS NULL OR NOT EXISTS(
        SELECT FROM information_schema.columns WHERE table_schema='establishment'
            AND table_name='establishment_type' AND column_name='code') THEN
        RAISE EXCEPTION 'This migration requires the 1984ee1 establishment model';
    END IF;
    ALTER SCHEMA establishment RENAME TO education_provider;
    FOR r IN SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='education_provider' AND c.relkind IN ('r','p') AND c.relname LIKE '%establishment%'
    LOOP
        EXECUTE format('ALTER TABLE education_provider.%I RENAME TO %I',r.relname,replace(r.relname,'establishment','provider'));
    END LOOP;
    FOR r IN SELECT table_name,column_name FROM information_schema.columns
        WHERE table_schema='education_provider' AND column_name LIKE '%establishment%'
    LOOP
        EXECUTE format('ALTER TABLE education_provider.%I RENAME COLUMN %I TO %I',r.table_name,r.column_name,replace(r.column_name,'establishment','provider'));
    END LOOP;
    FOR r IN SELECT c.conname,t.relname FROM pg_constraint c JOIN pg_class t ON t.oid=c.conrelid
        JOIN pg_namespace n ON n.oid=t.relnamespace
        WHERE n.nspname='education_provider' AND c.conname LIKE '%establishment%'
    LOOP
        EXECUTE format('ALTER TABLE education_provider.%I RENAME CONSTRAINT %I TO %I',r.relname,r.conname,replace(r.conname,'establishment','provider'));
    END LOOP;
    FOR r IN SELECT c.relname,c.relkind FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='education_provider' AND c.relkind IN ('i','I','S') AND c.relname LIKE '%establishment%'
    LOOP
        EXECUTE format('ALTER %s education_provider.%I RENAME TO %I',CASE WHEN r.relkind='S' THEN 'SEQUENCE' ELSE 'INDEX' END,
            r.relname,replace(r.relname,'establishment','provider'));
    END LOOP;
END $$;
COMMIT;
