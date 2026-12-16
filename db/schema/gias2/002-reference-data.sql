-- Seed only target-owned academy routes; BAU dictionaries are imported with each baseline.
BEGIN;
INSERT INTO education_provider.academy_route(academy_route_id,name)
VALUES (1,'Converter'),(2,'Sponsor led')
ON CONFLICT(academy_route_id) DO UPDATE SET name=EXCLUDED.name;
COMMIT;
