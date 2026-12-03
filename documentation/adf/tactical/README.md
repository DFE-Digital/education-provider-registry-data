# Tactical: BAU → read model

`BauToReadModel_FullRefresh` loads establishment and search aggregates directly. It does not use GIAS2 or PostgreSQL replication.

## Set up the ETL

First [create the app database and schema](../../databases.md#app-read-database). Then run these in the tactical database:

1. [ETL loader](../../../ADF/shared/read-model/001-etl.sql): creates batch apply/upsert, run history and rejection tracking.
2. [ADF staging adapter](../../../ADF/tactical/sql/002-adf-staging.sql): accepts copied JSON payloads and connects ADF batches to the loader.

Complete the [shared connection/runtime setup](../connections.md), then configure the [linked-service template](../../../ADF/tactical/linkedService), [two datasets](../../../ADF/tactical/dataset), then the [pipeline](../../../ADF/tactical/pipeline). Reuse the existing BAU connection and `AzureVmIntegrationRuntimeTest`.

Configure `ReadReplicaPostgresVmTest` with the target server, database and authorised credentials. Its default database is `ReadReplicaTest`. Change it through the pipeline's `TargetServer` and `TargetDatabase` parameters; [shared target settings](../gias2-readmodel/targets.md) cover both routes. Preserve any existing working credentials; the checked-in template contains placeholders. Test connections, then follow the shared [JSON publishing steps](../connections.md#publish-json). Upload datasets before the pipeline.

## Run

Follow the tactical row in the [cheat sheet](../cheat-sheet.md#run), then check this in the target database:

```sql
SELECT run_id, status, staged_rows, rejected_rows, validation_passed
FROM etl.load_run
ORDER BY started_at DESC
LIMIT 2;
```

Expect `applied` and `validation_passed=true`; inspect `etl.rejection` for rejected rows. Check search and details in the app, then deallocate the VM.

The current SELECT carries pupil totals, boys/girls counts, FSM values, SEN names and the supported provision filter labels. Existing installations need the [schema upgrade](../../../db/schema/read-model/004-upgrade-to-1.0.139.sql), updated ETL loader and published SELECT together.

This route copies the full selection every run. PostgreSQL skips unchanged target values. The source SELECT is [establishments-bau.sql](../../../ADF/tactical/queries/establishments-bau.sql), embedded in the pipeline; update both together.

Use a different read database from the full E2E subscriber. The pipeline checks its role before starting a batch; the staging adapter also refuses databases with replication or projection objects, including paused subscribers.

[Back to routes](../README.md)
