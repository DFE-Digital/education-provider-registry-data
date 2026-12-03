# Install the E2E ETL

First [create the databases and schemas](../../databases.md). This page installs loader and replication objects, not the application schemas.

For a fresh setup, run each list in order. For an existing database, follow the [schema and replication upgrade](replication.md#upgrade-an-existing-selected-feed). For different names, follow [target configuration](targets.md) before running guarded scripts.

## Primary: GIAS2TestdB

Start with [000 — Shared run lock](../../../ADF/gias2-readmodel/incremental/000-run-lock.sql). It keeps the incremental and full-refresh routes from running against this primary at the same time.

1. [05 — Snapshot loader](../../../ADF/gias2-readmodel/migrations/05-establishment-snapshot.sql): creates staging and the function that loads normalised records.
2. [06 — Valid-record apply](../../../ADF/gias2-readmodel/migrations/06-apply-valid-establishment-snapshot.sql): records rejections, handles optional-detail issues and applies accepted records.
3. [07 — Structure checks](../../../ADF/gias2-readmodel/migrations/07-verify-establishment-snapshot.sql): checks loaded counts and required relationships; records a batch summary.
4. [08 — Value checks](../../../ADF/gias2-readmodel/migrations/08-verify-establishment-values.sql): compares loaded values with staged data and summarises issues.
5. [09 — Read-model mapping](../../../ADF/gias2-readmodel/migrations/09-gias2-read-model-projection.sql): defines the view that reshapes GIAS2 records for the app.
6. [001 — Incremental control](../../../ADF/gias2-readmodel/incremental/001-rowversion-control.sql): tracks change windows, run status and the successful position.
7. [002 — Missing-record tracking](../../../ADF/gias2-readmodel/incremental/002-source-inventory.sql): compares source URNs and records missing/restored establishments.
8. [001 — Publication](../../../ADF/gias2-readmodel/replication/001-publication.sql): exposes the selected tables and checkpoint for logical replication.

## Subscriber: ReadReplicaTestFullE2E

1. [001 — ETL loader](../../../ADF/shared/read-model/001-etl.sql): creates the shared batch loader, run history and rejection tracking.
2. [09 — Mapping view](../../../ADF/gias2-readmodel/migrations/09-gias2-read-model-projection.sql): reshapes replicated tables into app payloads.
3. [002 — Projection triggers](../../../ADF/gias2-readmodel/replication/002-projections.sql): refreshes establishment/search aggregates when replicated records change.
4. [003 — Validation](../../../ADF/gias2-readmodel/replication/003-validation.sql): checks aggregate values, projection state and subscription readiness.

## Apply the run-safety changes to an existing setup

Stop both E2E routes and confirm their workers have finished. In the primary, apply `000-run-lock.sql`, then reapply migrations `05` and `06` and incremental scripts `001` and `002`. These retain existing data, run history and bookmarks. Publish the matching pipeline definitions together before running again.

In each app read database, reapply schema upgrade `004`. Reapply tactical `002-adf-staging.sql` in the tactical database and publish its updated pipeline. The tactical guard refuses a subscriber even while projections are paused.

Next: [connect replication](replication.md), then [configure ADF](adf.md).
