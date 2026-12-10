# Create the databases and schemas

Create empty PostgreSQL databases in Azure Portal or your local PostgreSQL instance. The scripts below create tables inside those databases; they do not run `CREATE DATABASE` or install an ADF loader.

Current test names:

| Database | Purpose |
| --- | --- |
| `GIAS2TestdB` | Normalised primary for the full E2E route |
| `ReadReplicaTestFullE2E` | Full E2E subscriber and app read model |
| `ReadReplicaTest` | Separate tactical app read model |

Allow `pgcrypto`, `btree_gist` and `pg_trgm` on the server. Use a login that can create schemas and extensions. Run these fresh-install scripts once, in order, in the named database.

## Primary: GIAS2TestdB

1. [001 — GIAS2 schema](../db/schema/gias2/001-provider-schema.sql): creates the upstream provider model at revision `5d7d520` (9 December 2026).
2. [002 — Reference data](../db/schema/gias2/002-reference-data.sql): seeds the two target-owned academy routes. ADF imports BAU dictionaries and geography before loading establishments; their generated IDs are resolved by source code.

## App read database

In **ReadReplicaTest** or **ReadReplicaTestFullE2E**:

1. [App schema](../db/schema/read-model/001-app-schema.sql): creates the app aggregate tables for data-model package 1.0.139.

For **ReadReplicaTestFullE2E only**, also run [001 — GIAS2 schema](../db/schema/gias2/001-provider-schema.sql). This creates the empty tables that receive replication. Do not seed them; replication supplies their data.

The tactical and E2E routes must use separate app databases. Existing `db/init` files retain their current Docker startup behaviour; this guide does not require `002-seed.sql`.

For the `1984ee1` establishment model, [003 — Provider rename](../db/schema/gias2/003-rename-to-education-provider.sql) preserves data while changing schema/table/column names. Follow the [ETL upgrade steps](adf/gias2-readmodel/databases.md#rename-the-1984ee1-model) for both databases before running ADF. Older fixed-ID schemas need their own migration or new databases; `003` does not convert them. The app read-model upgrade below is separate.

## Existing read databases

Use [004 — read-model upgrade](../db/schema/read-model/004-upgrade-to-1.0.139.sql) to update the schema while keeping existing establishment and search records. If governor records exist, the script stops: their names and appointment details need a separate migration.

The current schema is copied from owner commit `3c581b04fc35f30822fc9f497be4c3f97c891e8d`. [Compatibility and field coverage](adf/schema-compatibility.md).

## Next: install the ETL

With the schemas in place, install the loader: [tactical](adf/tactical/README.md#set-up-the-etl) or [full E2E](adf/gias2-readmodel/databases.md).
