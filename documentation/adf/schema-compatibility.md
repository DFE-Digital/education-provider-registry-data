# Read-model compatibility

The web app was last tested on **2 December 2026**. The provider schema and ADF load passed their database checks on **9 December**; we haven't rerun the web app since that change.

The app packages used for those checks were:

- `Core.Query` **0.0.64** and `Data.DatabaseModels` **1.0.139**.
- [Owner schema at commit 3c581b0](https://github.com/DFE-Digital/education-provider-registry-data/blob/3c581b04fc35f30822fc9f497be4c3f97c891e8d/db/init/001-baseline-schema-180626.sql), copied into [001-app-schema.sql](../../db/schema/read-model/001-app-schema.sql).

Both databases have the eight tables, columns and types expected by the app. Legacy columns and the old membership table remain to preserve existing data. Establishment/search IDs were retained.

## Setup

For a fresh database, follow [database setup](../databases.md). For an existing database, run [004-upgrade-to-1.0.139.sql](../../db/schema/read-model/004-upgrade-to-1.0.139.sql), then update the loader and projections together. The script stops if existing governor records need a separate name/appointment migration.

Full E2E replicates **26 business/reference tables and one checkpoint**. Follow the [replication setup](gias2-readmodel/replication.md) when adding or upgrading a subscriber.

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

[App checks from 2 December](gias2-readmodel/checks.md#verification-2-december-2026) and [schema release from 9 December](gias2-readmodel/checks.md#provider-schema-rename-9-december-2026).
