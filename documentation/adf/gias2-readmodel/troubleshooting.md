# When something goes wrong

| Symptom | First check |
| --- | --- |
| Activities queued; runtime offline | Start the VM and its integration-runtime service. Check the current node, not just an old Online status. |
| Connection refused or timed out | Test the linked service from its runtime. For the local app, check the tunnel. |
| App returns nothing or 404 | Check database connectivity before assuming the record is absent. This behaviour was observed during a tunnel interruption. |
| Primary loaded; pipeline still running | Check replication and projection validation. The primary commit has already happened. |
| Record rejected | Find its run ID and URN in `etl.establishment_snapshot_rejection`. Do not weaken constraints just to make the run green. |

## Retry a failed run

1. Inspect the failed activity and the primary run ledger.
2. Confirm the old ADF execution has stopped.
3. Fix the cause and run the parent again with a new run ID.

Failures leave the successful position unchanged. Reapplying that interval preserves identities and skips unchanged values. If completion committed but ADF lost the response, the database ledger is authoritative.

If a run remains `open`, confirm/cancel its ADF execution before explicitly failing it with `etl.fail_bau_incremental_run`. Never clear an open run on a timer or manually rewind a completed position.

## A load still owns the primary

Both E2E routes claim `etl.bau_load_lock` before extraction. Incremental completion releases it with the bookmark update; its parent releases it after a worker failure. Full refresh releases it after all activities settle and still reports failure if validation did not finish. Cancellation or a lost database connection can leave the lock in place. There is no automatic expiry.

```sql
SELECT run_id, route, acquired_at FROM etl.bau_load_lock;
```

Confirm the owning run and worker have stopped in ADF before recovering it. For incremental, call `etl.fail_bau_incremental_run('RUN_ID'::uuid, 'Confirmed stopped in ADF')`; it marks the run failed and releases only its own lock. For full refresh, call `etl.release_bau_load_lock('RUN_ID'::uuid)` after the same checks.

Start a new run from the entry point. Do not resume from a later activity: released or superseded runs are refused by the apply functions. An old failure handler cannot release another run's lock.

## Replication between runs

ADF checks replication during a load; it does not provide continuous monitoring. No replication alerting is configured by these files.

In the **subscriber**, check the apply worker and then run `SELECT * FROM projection.validate();`:

```sql
SELECT subname, pid, latest_end_lsn, latest_end_time
FROM pg_stat_subscription
WHERE subname = 'epr_gias2_read_model' AND relid IS NULL;
```

A missing worker/PID needs investigation. A quiet source can leave timestamps old; age alone is not proof of lag. Validation compares projections with the subscriber's tables, so it cannot prove those tables have caught up with the publisher.

In the **primary**, check the slot:

```sql
SELECT slot_name, active, wal_status,
       pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(),
                                    confirmed_flush_lsn)) AS unconfirmed_wal,
       pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(),
                                    restart_lsn)) AS retained_wal
FROM pg_replication_slots
WHERE slot_name = 'epr_gias2_read_model';
```

Growing unconfirmed WAL indicates the subscriber is falling behind; retained WAL can consume server storage. If the slot is inactive or `wal_status` is `lost`, check PostgreSQL logs, connectivity and storage with the database owner. Do not drop the slot as a quick fix; it may require reinitialising replication. See [PostgreSQL slot fields](https://www.postgresql.org/docs/17/view-pg-replication-slots.html).

Before production, agree alerts and an owner for pipeline failures, replication stoppage/backlog and server storage.

## Keep the evidence

Retain failed/in-flight staging and the reference batch used by the saved position. Agree retention before removing older completed inventories.

A restore, mapping change or schema change needs review before another run. Do not reset the databases or run a competing full load as a recovery shortcut.

[Back to running the load](README.md)
