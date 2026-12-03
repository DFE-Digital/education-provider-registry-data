# App read-model schema

The web app reads aggregate tables in PostgreSQL, rather than querying BAU or the GIAS2 primary directly. The [checked-in schema](../db/schema/read-model/001-app-schema.sql) defines those tables.

| Tables | Purpose |
| --- | --- |
| `establishment_aggregate`, `establishment_governor_aggregate` | Establishment details |
| `group_aggregate`, `group_establishment_aggregate` | Group details and membership |
| `search_aggregate` | Provider search and filters |

The loaders fill the establishment and search aggregates. Group and governor tables exist but are not loaded.

## How data arrives

- **Tactical:** an ADF run extracts BAU data, stages it and calls PostgreSQL to update the app aggregates directly.
- **Full E2E:** an ADF run loads GIAS2. Native logical replication copies selected committed tables to the subscriber; database triggers project those changes into the app aggregates.

BAU extraction happens when ADF runs; no schedule is currently configured. Replication continues between runs, independently of ADF and its VM.

The subscriber receives selected tables through logical replication. It is not a full database mirror or an Azure physical read replica. Both routes serve the app through aggregate tables and need separate databases.

[Choose a route](adf/README.md) · [Current E2E scope](adf/gias2-readmodel/how-it-works.md#current-scope)
