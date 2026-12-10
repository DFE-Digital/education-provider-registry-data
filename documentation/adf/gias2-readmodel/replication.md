# Connect replication

Complete [database setup](databases.md) first. Use PowerShell 7, `psql` on PATH and an administration connection to both databases.

The publisher needs `wal_level=logical`. The tested server uses:

| Setting | Value |
| --- | ---: |
| max_worker_processes | 16 |
| max_logical_replication_workers | 4 |
| max_sync_workers_per_subscription | 2 |
| max_replication_slots | 5 |

These are shared-server settings. Ask the server owner to review changes; some require a restart.

From the repository root:

```powershell
$server = 's189t01-eprdat-dv-pg.postgres.database.azure.com'
$primary = 'GIAS2TestdB'
$readModel = 'ReadReplicaTestFullE2E'
./ADF/gias2-readmodel/replication/Connect-Replication.ps1 `
    -SourceHost $server -TargetHost $server -PublisherHost $server `
    -SourceDatabase $primary -TargetDatabase $readModel `
    -SourceCredential (Get-Credential) `
    -TargetCredential (Get-Credential)
```

Enter the primary and subscriber administration logins when prompted. The script checks permissions, publication access and subscriber tables before creating the slot. It then generates a replication password and connects the subscriber. Existing slots/subscriptions are refused without changing their credentials.

Through a management tunnel, use localhost and the tunnel ports for `SourceHost`/`SourcePort` and `TargetHost`/`TargetPort`. Keep `PublisherHost` as the real publisher hostname. PostgreSQL-to-PostgreSQL replication uses port 5432.

In **ReadReplicaTestFullE2E**, wait for this count to reach **27**:

```sql
SELECT count(*)
FROM pg_subscription_rel r
JOIN pg_subscription s ON s.oid = r.srsubid
WHERE s.subname = 'epr_gias2_read_model' AND r.srsubstate = 'r';
```

For a renamed subscriber, set `epr.expected_database` in that connection first; see [targets](targets.md). Run [004-activate.sql](../../../ADF/gias2-readmodel/replication/004-activate.sql) once. Expect `activation_ready=true`. For an empty pair it enables projections for the first load; `validation_passed` remains false until data arrives. With existing source data it backfills the aggregates and must return `validation_passed=true`. It refuses an empty source over populated app tables.

## If connection setup fails

The script only attempts cleanup for a slot it created in that invocation. It checks both servers for subscription references and refuses cleanup if the slot is active or has advanced. If a subscription exists, or either server cannot be checked, it retains the slot and reports that it needs investigation. It never resets an existing feed to make a retry work.

Check PostgreSQL subscriptions and WAL retention before retrying an ambiguous failure. A successful subscription may exist even if the client lost its response.

## Upgrade an existing selected feed

Both databases must already have the `education_provider` schema. If they still use the `1984ee1` establishment model, follow the [rename steps](databases.md#rename-the-1984ee1-model) first. `REFRESH PUBLICATION` adds tables to replication; it does not update their schema.

After installing the [read-model schema upgrade](../../../db/schema/read-model/004-upgrade-to-1.0.139.sql) in the subscriber:

1. Pause projection refresh with `UPDATE projection.settings SET enabled=false;`.
2. Reapply shared `001-etl.sql`, mapping `09`, projection `002` and validation `003` from the setup guide. These install the current functions/triggers.
3. Run [005 — add read-model tables](../../../ADF/gias2-readmodel/replication/005-add-read-model-tables.sql) in the primary. It adds the pupil/provision tables and current classification dictionaries to a compatible publication.
4. In the subscriber, run `ALTER SUBSCRIPTION epr_gias2_read_model REFRESH PUBLICATION WITH(copy_data=true);` outside a transaction.
5. Wait for **27** ready tables, then run `004-activate.sql` to backfill and validate the aggregates.
6. Publish the pipeline readiness checks and verify a pupil total and the search filters.

The temporary pause lets initial table copies finish before refreshing projections. Do not reset the slot, regenerate its credentials or reload the source to add these tables.

Next: [configure ADF](adf.md).
