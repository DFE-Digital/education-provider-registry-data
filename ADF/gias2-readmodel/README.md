# Full E2E load

BAU → GIAS2 → logical replication → establishment/search aggregates.

Run `BauToGias2_Incremental`; it calls `BauToGias2_IncrementalWorker`. `BauToGias2_FullRefresh` remains the full-load fallback.

The database schema and seed live in [`db/schema/gias2`](../../db/schema/gias2/). `migrations` (05–09) and `incremental` install the GIAS2 loader. `replication` publishes committed changes and updates the subscriber's app projections.

[Setup and run](../../documentation/adf/gias2-readmodel/README.md).
