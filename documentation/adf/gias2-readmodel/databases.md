# Install the E2E ETL

First [create the databases and schemas](../../databases.md). This page installs loader and replication objects, not the application schemas.

For a fresh setup, run each list in order. For an existing database, follow the [schema and replication upgrade](replication.md#upgrade-an-existing-selected-feed). For different names, follow [target configuration](targets.md) before running guarded scripts.

## Primary: GIAS2TestdB

Start with [000 â€” Shared run lock](../../../ADF/gias2-readmodel/incremental/000-run-lock.sql). It keeps the incremental and full-refresh routes from running against this primary at the same time.

1. [05 â€” Snapshot loader](../../../ADF/gias2-readmodel/migrations/05-establishment-snapshot.sql): creates staging and the function that loads normalised records.
2. [06 â€” Valid-record apply](../../../ADF/gias2-readmodel/migrations/06-apply-valid-establishment-snapshot.sql): records rejections, handles optional-detail issues and applies accepted records.
3. [07 â€” Structure checks](../../../ADF/gias2-readmodel/migrations/07-verify-establishment-snapshot.sql): checks loaded counts and required relationships; records a batch summary.
4. [08 â€” Value checks](../../../ADF/gias2-readmodel/migrations/08-verify-establishment-values.sql): compares loaded values with staged data and summarises issues.
5. [09 â€” Read-model mapping](../../../ADF/gias2-readmodel/migrations/09-gias2-read-model-projection.sql): defines the view that reshapes GIAS2 records for the app.
6. [001 â€” Incremental control](../../../ADF/gias2-readmodel/incremental/001-rowversion-control.sql): tracks change windows, run status and the successful position.
7. [002 â€” Missing-record tracking](../../../ADF/gias2-readmodel/incremental/002-source-inventory.sql): compares source URNs and records missing/restored providers.
8. [001 â€” Publication](../../../ADF/gias2-readmodel/replication/001-publication.sql): exposes the selected tables and checkpoint for logical replication.

## Subscriber: ReadReplicaTestFullE2E

1. [001 â€” ETL loader](../../../ADF/shared/read-model/001-etl.sql): creates the shared batch loader, run history and rejection tracking.
2. [09 â€” Mapping view](../../../ADF/gias2-readmodel/migrations/09-gias2-read-model-projection.sql): reshapes replicated tables into app payloads.
3. [002 â€” Projection triggers](../../../ADF/gias2-readmodel/replication/002-projections.sql): refreshes provider/search aggregates when replicated records change.
4. [003 â€” Validation](../../../ADF/gias2-readmodel/replication/003-validation.sql): checks aggregate values, projection state and subscription readiness.

## Previous GIAS2 model

The rename script below supports the `1984ee1` establishment model. Older fixed-ID schemas need their own migration or new databases; these scripts do not convert them.

## Rename the 1984ee1 model

Update the primary and subscriber together:

1. Stop both E2E routes, confirm no workers remain and acquire the shared run lock. Disable the subscription and wait for its worker to stop. Keep its slot and publication.
2. In each database, set `epr.expected_database`, then run [003 — Provider schema rename](../../../db/schema/gias2/003-rename-to-education-provider.sql) and [10 — ETL field rename](../../../ADF/gias2-readmodel/migrations/10-provider-terminology.sql). The schema script changes names; the ETL script changes staging fields. Neither reloads business data.
3. Reapply primary migrations `05`–`09` and incremental scripts `001`/`002`. In the subscriber reapply mapping `09`, projection `002` and validation `003`. Keep the routes stopped until both databases are ready.
4. Confirm table counts, IDs and app values are unchanged, then resume the existing subscription. Its 27 memberships follow the renamed tables; do not recreate the slot or copy the data again.
5. Publish all three E2E definitions, release the run lock and run incremental. Mapping version `upstream-5d7d520-provider-v3` forces a baseline; the follow-up should copy zero providers. Keep the BAU source identifier unchanged; it identifies cursor and quarantine history, not the target schema.

This script is for `1984ee1`, not the older fixed-ID schema. Keep rollback definitions and data fingerprints until verification completes. Activity, ETL audit/function and app aggregate names stay stable; target tables and source aliases use provider terminology.

## Reapply run-safety functions on the current model

Stop both E2E routes and confirm their workers have finished. In the primary, apply `000-run-lock.sql`, then reapply migrations `05` and `06` and incremental scripts `001` and `002`. These retain existing data, run history and bookmarks. Publish the matching pipeline definitions together before running again.

In each app read database, reapply schema upgrade `004`. Reapply tactical `002-adf-staging.sql` in the tactical database and publish its updated pipeline. The tactical guard refuses a subscriber even while projections are paused.

Next: [connect replication](replication.md), then [configure ADF](adf.md).
