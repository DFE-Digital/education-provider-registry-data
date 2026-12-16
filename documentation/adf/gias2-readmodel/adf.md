# Configure ADF

Use factory `s189t01-eprdat-development-adf`. Complete the [shared connection/runtime setup and publishing steps](../connections.md) first.

BAU needs read access and SNAPSHOT isolation enabled. Target execution needs staging/apply permissions; database installation uses an administration login.

## Publish this route

Configure `BauSqlServer`, `Gias2Postgres` and `Gias2ReadModelPostgres` as described in [connections](../connections.md). Preserve working credentials.

Upload these [datasets](../../../ADF/gias2-readmodel/dataset):

- Gias2BauSource
- Gias2SnapshotStage
- Gias2ReferenceStage
- Gias2BauInventoryStage

Then upload these [pipelines](../../../ADF/gias2-readmodel/pipeline), in order:

1. BauToGias2_IncrementalWorker
2. BauToGias2_Incremental

`BauToGias2_FullRefresh` is a separate full-load fallback; it is not required for the incremental route.

Test connections and check the targets. Run the parent, `BauToGias2_Incremental`; it handles worker failures. ADF does not install schemas or start the VM. No schedule is configured.

Next: [run the load](../cheat-sheet.md#run).
