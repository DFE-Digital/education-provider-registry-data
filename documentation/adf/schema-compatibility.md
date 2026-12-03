# Read-model compatibility

Both Azure test databases were upgraded and checked on **2 December 2026** against the current web app:

- `Core.Query` **0.0.64** and `Data.DatabaseModels` **1.0.139**.
- [Owner schema at commit 3c581b0](https://github.com/DFE-Digital/education-provider-registry-data/blob/3c581b04fc35f30822fc9f497be4c3f97c891e8d/db/init/001-baseline-schema-180626.sql), copied into [001-app-schema.sql](../../db/schema/read-model/001-app-schema.sql).

Both databases have the eight tables, columns and types expected by the app. Legacy columns and the old membership table remain to preserve existing data. Establishment/search IDs were retained.

## Setup

For a fresh database, follow [database setup](../databases.md). For an existing database, run [004-upgrade-to-1.0.139.sql](../../db/schema/read-model/004-upgrade-to-1.0.139.sql), then update the loader and projections together. The script stops if existing governor records need a separate name/appointment migration.

The full route also needs the [replication upgrade](gias2-readmodel/replication.md#upgrade-an-existing-selected-feed): pupil measures and four provision lookups bring the feed to **19 business tables plus one checkpoint**. ADF readiness checks expect 20 tables.

## Field coverage

| Field | Tactical | Full E2E |
| --- | --- | --- |
| Pupil total | BAU `NumberOfPupils` | Primary `pupil_count` |
| Boys/girls | BAU values | NULL; not stored by the primary loader |
| FSM number | BAU value | Primary value |
| FSM percentage | BAU value | NULL; not stored by the primary loader |
| Search provision/status labels | Extracted and mapped | Projected from primary lookups |

URN **100000** displays **229 pupils** through both routes. The current core query converts missing boys/girls to zero, so E2E displays `229 (0 boys, 0 girls)`. Those zeros are an application fallback, not measured data; the database retains NULL. Tactical displays the available 122 boys and 107 girls.

Groups, governors and download tables are present but not populated by these loaders. Matching the schema does not mean every field has data.

[Verified runs and app checks](gias2-readmodel/checks.md#verification-2-december-2026).
