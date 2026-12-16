# Pipeline cheat sheet

New to ADF? Start with the [two-minute tour](adf-tour.md).

Factory: **s189t01-eprdat-development-adf**.
VM: **s189t01-eprdat-dv-shir-test**.

For new databases, use the [setup template](new-database-template.md). For an existing E2E pair, check the [upgrade steps](gias2-readmodel/databases.md#rename-the-1984ee1-model) first.

## One-time setup

1. Prepare the [VM](vm.md), [runtimes, private endpoint and connections](connections.md).
2. [Create the databases and schemas](../databases.md), then install the ETL: [tactical](tactical/README.md#set-up-the-etl) or [full E2E](gias2-readmodel/databases.md). For E2E, also [connect and activate replication](gias2-readmodel/replication.md).
3. Follow the [publishing steps](connections.md#publish-json): shared setup, route connections, datasets, then pipelines. Preserve working credentials.
4. From the repo root, validate:

```powershell
./ADF/scripts/Validate-Adf.ps1
```

5. Test connections and upload reviewed changes. REST uploads are live immediately. ADF does not install schemas or provision the VM.

## Run

1. Start the VM. Wait for `AzureVmIntegrationRuntimeTest` and its node to be Online with messaging connected.
2. Choose the pipeline and parameters ([what each pipeline does](README.md#pipelines)):

| Route | Pipeline | Set to true |
| --- | --- | --- |
| Tactical | BauToReadModel_FullRefresh | DestinationConnectionConfigured |
| Full E2E | BauToGias2_Incremental | EnableLoad, BauMappingVerified, ProjectionMappingReviewed |

3. Confirm the targets below. Select **Trigger now**, then follow the run in **Monitor** until it succeeds. The E2E routes share a database run lock; another load is refused while it is held.

| Route | Default targets |
| --- | --- |
| Tactical | ReadReplicaTest |
| Full E2E | GIAS2TestdB → ReadReplicaTestFullE2E |

Tactical copies the full selection each time. E2E loads a baseline first, then changes; it still checks all source URNs. [Change targets for either route](gias2-readmodel/targets.md).

If BAU has been refreshed or replaced, [establish a new baseline](gias2-readmodel/how-it-works.md#when-the-bau-copy-is-refreshed) before resuming incremental loads. Do not reuse the old bookmark without review.

## Check, then stop

**Tactical — ReadReplicaTest:**

```sql
SELECT status, validation_passed
FROM etl.load_run ORDER BY started_at DESC LIMIT 1;
```

Expect `applied`, `true`.

**E2E — GIAS2TestdB:**

```sql
SELECT status, copied_rows
FROM etl.bau_incremental_run ORDER BY started_at DESC LIMIT 1;
```

Expect `complete`. An unchanged rerun should copy zero providers.

**E2E — ReadReplicaTestFullE2E:**

```sql
SELECT * FROM projection.validate();
```

Expect `validation_passed=true` and zero mismatches.

Check a known URN in the web app against the chosen read database. Deallocate the VM afterwards; replication continues.

[Something failed?](gias2-readmodel/troubleshooting.md) · [Route guides](README.md)
