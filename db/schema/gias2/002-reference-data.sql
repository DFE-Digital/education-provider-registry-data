-- Seed the GIAS2 reference values and IDs required by the establishment mapping rules.
BEGIN;

CREATE TEMP TABLE seed_establishment_type(LIKE establishment.establishment_type) ON COMMIT DROP;

INSERT INTO seed_establishment_type(establishment_type_id, name) VALUES
 (2, 'Community special school'),
 (3, 'Foundation special school'),
 (5, 'Academy special school'),
 (6, 'Academy alternative provision'),
 (7, 'Academy 16 to 19'),
 (8, 'Academy secure 16 to 19'),
 (9, 'Voluntary aided school'),
 (10, 'Voluntary controlled school'),
 (11, 'Foundation school'),
 (12, 'Pupil referral unit'),
 (13, 'Maintained nursery school'),
 (14, 'Non-maintained special school'),
 (16, 'City technology college'),
 (17, 'Other independent school'),
 (18, 'Further education'),
 (19, 'Sixth form centre'),
 (20, 'Higher education institution'),
 (21, 'University technical college'),
 (22, 'Welsh establishment'),
 (23, 'Secure units'),
 (24, 'Offshore schools'),
 (25, 'Service children''s education'),
 (26, 'Miscellaneous'),
 (27, 'Special post 16 institution'),
 (28, 'British schools overseas'),
 (29, 'Institution funded by other government department'),
 (30, 'Free schools'),
 (31, 'Free schools special'),
 (32, 'Free schools alternative provision'),
 (33, 'Free schools 16 to 19'),
 (34, 'Studio schools'),
 (35, 'Children''s centre'),
 (36, 'Children''s centre linked site'),
 (37, 'Online provider'),
 (15, 'Other independent special school'),
 (1, 'Community school'),
 (4, 'Mainstream academy');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_establishment_type s JOIN establishment.establishment_type t USING (establishment_type_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting establishment_type reference IDs';
END IF;
END $check$;

INSERT INTO establishment.establishment_type SELECT * FROM seed_establishment_type ON CONFLICT(establishment_type_id) DO NOTHING;

CREATE TEMP TABLE seed_education_phase(LIKE establishment.education_phase) ON COMMIT DROP;

INSERT INTO seed_education_phase(education_phase_id, name) VALUES
 (1, 'Nursery'),
 (3, 'Middle deemed primary'),
 (4, 'Middle deemed secondary'),
 (6, 'All-through'),
 (7, '16 to 19'),
 (8, 'Not applicable (education phase)'),
 (2, 'Primary'),
 (5, 'Secondary');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_education_phase s JOIN establishment.education_phase t USING (education_phase_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting education_phase reference IDs';
END IF;
END $check$;

INSERT INTO establishment.education_phase SELECT * FROM seed_education_phase ON CONFLICT(education_phase_id) DO NOTHING;

CREATE TEMP TABLE seed_gender_of_entry_type(LIKE establishment.gender_of_entry_type) ON COMMIT DROP;

INSERT INTO seed_gender_of_entry_type(gender_of_entry_type_id, name) VALUES
 (1, 'Mixed'),
 (2, 'Boys'),
 (3, 'Girls'),
 (4, 'Not applicable (gender of entry)');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_gender_of_entry_type s JOIN establishment.gender_of_entry_type t USING (gender_of_entry_type_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting gender_of_entry_type reference IDs';
END IF;
END $check$;

INSERT INTO establishment.gender_of_entry_type SELECT * FROM seed_gender_of_entry_type ON CONFLICT(gender_of_entry_type_id) DO NOTHING;

CREATE TEMP TABLE seed_admissions_policy(LIKE establishment.admissions_policy) ON COMMIT DROP;

INSERT INTO seed_admissions_policy(admissions_policy_id, name) VALUES
 (2, 'Selective'),
 (1, 'Non-selective'),
 (3, 'Not applicable (admissions policy)');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_admissions_policy s JOIN establishment.admissions_policy t USING (admissions_policy_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting admissions_policy reference IDs';
END IF;
END $check$;

INSERT INTO establishment.admissions_policy SELECT * FROM seed_admissions_policy ON CONFLICT(admissions_policy_id) DO NOTHING;

CREATE TEMP TABLE seed_boarding_provision(LIKE establishment.boarding_provision) ON COMMIT DROP;

INSERT INTO seed_boarding_provision(boarding_provision_id, name) VALUES
 (1, 'No boarders'),
 (2, 'Has boarders'),
 (3, 'Boarding school');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_boarding_provision s JOIN establishment.boarding_provision t USING (boarding_provision_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting boarding_provision reference IDs';
END IF;
END $check$;

INSERT INTO establishment.boarding_provision SELECT * FROM seed_boarding_provision ON CONFLICT(boarding_provision_id) DO NOTHING;

CREATE TEMP TABLE seed_nursery_provision(LIKE establishment.nursery_provision) ON COMMIT DROP;

INSERT INTO seed_nursery_provision(nursery_provision_id, name) VALUES
 (1, 'Nursery classes'),
 (2, 'No nursery classes'),
 (3, 'Not applicable (nursery provision)');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_nursery_provision s JOIN establishment.nursery_provision t USING (nursery_provision_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting nursery_provision reference IDs';
END IF;
END $check$;

INSERT INTO establishment.nursery_provision SELECT * FROM seed_nursery_provision ON CONFLICT(nursery_provision_id) DO NOTHING;

CREATE TEMP TABLE seed_sixth_form_provision(LIKE establishment.sixth_form_provision) ON COMMIT DROP;

INSERT INTO seed_sixth_form_provision(sixth_form_provision_id, name) VALUES
 (1, 'Sixth form'),
 (2, 'No sixth form'),
 (3, 'Not applicable (sixth-form provision)');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_sixth_form_provision s JOIN establishment.sixth_form_provision t USING (sixth_form_provision_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting sixth_form_provision reference IDs';
END IF;
END $check$;

INSERT INTO establishment.sixth_form_provision SELECT * FROM seed_sixth_form_provision ON CONFLICT(sixth_form_provision_id) DO NOTHING;

CREATE TEMP TABLE seed_specialist_provision_type(LIKE establishment.specialist_provision_type) ON COMMIT DROP;

INSERT INTO seed_specialist_provision_type(specialist_provision_type_id, name) VALUES
 (1, 'Resourced provision'),
 (2, 'SEN unit'),
 (3, 'Resourced provision and SEN unit');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_specialist_provision_type s JOIN establishment.specialist_provision_type t USING (specialist_provision_type_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting specialist_provision_type reference IDs';
END IF;
END $check$;

INSERT INTO establishment.specialist_provision_type SELECT * FROM seed_specialist_provision_type ON CONFLICT(specialist_provision_type_id) DO NOTHING;

CREATE TEMP TABLE seed_establishment_status(LIKE establishment.establishment_status) ON COMMIT DROP;

INSERT INTO seed_establishment_status(establishment_status_id, code, name) VALUES
 (1, 1, 'Open'),
 (2, 2, 'Closed'),
 (3, 3, 'Open, but proposed to close'),
 (4, 4, 'Proposed to open');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_establishment_status s JOIN establishment.establishment_status t USING (establishment_status_id) WHERE t.code IS DISTINCT FROM s.code
    OR t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting establishment_status reference IDs';
END IF;
END $check$;

INSERT INTO establishment.establishment_status SELECT * FROM seed_establishment_status ON CONFLICT(establishment_status_id) DO NOTHING;

CREATE TEMP TABLE seed_reason_establishment_opened(LIKE establishment.reason_establishment_opened) ON COMMIT DROP;

INSERT INTO seed_reason_establishment_opened(reason_establishment_opened_id, name) VALUES
 (1, 'Academy Converter'),
 (2, 'New Provision'),
 (3, 'Result of Amalgamation'),
 (4, 'Fresh Start'),
 (5, 'Academy Free School'),
 (6, 'Result of Closure'),
 (7, 'Change Religious Character'),
 (8, 'Change in status'),
 (9, 'Former Independent'),
 (10, 'Split school'),
 (11, 'New Nursery School'),
 (12, 'Meets accreditation standards'),
 (13, 'Free Special School');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_reason_establishment_opened s JOIN establishment.reason_establishment_opened t USING (reason_establishment_opened_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting reason_establishment_opened reference IDs';
END IF;
END $check$;

INSERT INTO establishment.reason_establishment_opened SELECT * FROM seed_reason_establishment_opened ON CONFLICT(reason_establishment_opened_id) DO NOTHING;

CREATE TEMP TABLE seed_reason_establishment_closed(LIKE establishment.reason_establishment_closed) ON COMMIT DROP;

INSERT INTO seed_reason_establishment_closed(reason_establishment_closed_id, name) VALUES
 (1, 'Academy Converter'),
 (2, 'Result of Amalgamation/Merger'),
 (3, 'Closure'),
 (4, 'For Academy'),
 (5, 'Fresh Start'),
 (6, 'Close Nursery School'),
 (7, 'Change Religious Character'),
 (8, 'Does not meet criteria for registration'),
 (9, 'De-registered'),
 (10, 'Academy Free School'),
 (11, 'Change in status'),
 (12, 'Transferred to new sponsor'),
 (13, 'Created in Error - application rejected');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_reason_establishment_closed s JOIN establishment.reason_establishment_closed t USING (reason_establishment_closed_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting reason_establishment_closed reference IDs';
END IF;
END $check$;

INSERT INTO establishment.reason_establishment_closed SELECT * FROM seed_reason_establishment_closed ON CONFLICT(reason_establishment_closed_id) DO NOTHING;

CREATE TEMP TABLE seed_local_authority_jurisdiction(LIKE establishment.local_authority_jurisdiction) ON COMMIT DROP;

INSERT INTO seed_local_authority_jurisdiction(local_authority_jurisdiction_id, name) VALUES
 (1, 'English'),
 (2, 'Welsh');

DO $check$ BEGIN IF EXISTS (SELECT 1 FROM seed_local_authority_jurisdiction s JOIN establishment.local_authority_jurisdiction t USING (local_authority_jurisdiction_id) WHERE t.name IS DISTINCT FROM s.name) THEN RAISE EXCEPTION 'Conflicting local_authority_jurisdiction reference IDs';
END IF;
END $check$;

INSERT INTO establishment.local_authority_jurisdiction SELECT * FROM seed_local_authority_jurisdiction ON CONFLICT(local_authority_jurisdiction_id) DO NOTHING;

COMMIT;
