# Working on this ETL with an AI assistant

Give your assistant this file and access to the repository. It should be able to follow the work without the original chat history.

This is a guide to the implementation, not permission to deploy or run a load. Check the user's task, repository instructions and intended environment before making changes. The results below describe past tests; inspect the live environment when current state matters.

## Start here

1. Read [the routes and pipelines](README.md), then [how the E2E load works](gias2-readmodel/how-it-works.md).
2. For setup or operation, use the [cheat sheet](cheat-sheet.md). For a code change, find the files below and read their implementation.
3. Check the branch and working tree. If `ADF/` is missing, find the ETL feature branch or PR rather than recreating it from this guide. Preserve existing work. Keep source changes, deployment and running a pipeline as separate actions.

## The two routes

```mermaid
flowchart LR
    BAU[BAU SQL Server] --> ADF[ADF]
    ADF --> ST[Primary ETL staging]
    ST --> PG[GIAS2 provider tables]
    PG --> REPL[Native logical replication]
    REPL --> PROJ[Subscriber projection triggers]
    PROJ --> APP[E2E app aggregates]
    ADF --> TS[Tactical staging and apply]
    TS --> TAPP[Separate tactical app aggregates]
```

- **Full E2E:** `BauToGias2_Incremental` calls `BauToGias2_IncrementalWorker`. First load is a baseline; subsequent loads use rowversion windows. Use the parent as the entry point.
- **Full-refresh fallback:** `BauToGias2_FullRefresh` rereads and upserts the source selection. It does not empty the target or advance the incremental bookmark.
- **Tactical:** `BauToReadModel_FullRefresh` loads the app model directly. It still extracts the full selection each time.

Use different app databases for the two routes. The tactical loader refuses an E2E subscriber. The governance pipeline is an unpublished draft that deliberately fails; it is not a working load.

ADF extracts, copies and orchestrates. PostgreSQL functions validate and apply staging data. Native PostgreSQL replication copies committed changes; subscriber triggers build the app aggregates. There is no primary staging trigger that applies incoming rows automatically.

The subscriber is a selected-table logical feed, not a complete database copy or Azure physical read replica. Both databases need compatible schemas.

## Names that matter

- BAU is SQL Server, using tables such as `dbo.Establishment`. Read the real BAU contract, not the earlier CSV-export prototype structure.
- The primary schema is `education_provider`; the main table is `education_provider.provider`. URN is the business key. `provider_id` is a generated UUID retained on updates.
- Reference codes are looked up to obtain generated target IDs. A source type or phase code is not necessarily its target ID.
- App tables keep their separate contract: `core.establishment_aggregate` and `core.search_aggregate`.
- ETL tables/functions and several filenames deliberately retain `establishment` in their names. Do not globally rename them to match the target schema.
- Keep the source identifier `t1dv-edubase/establishment` stable. It identifies bookmark and quarantine history, not the target model.

## Find the implementation

Paths below are relative to the repository root.

| Area | Files |
| --- | --- |
| Fresh primary schema and small target-owned seed | `db/schema/gias2/001-provider-schema.sql`, `002-reference-data.sql` |
| App schema | `db/schema/read-model/` — owned separately from the provider model |
| Upstream reference copies | [source-sql](../../ADF/gias2-readmodel/source-sql/README.md) — records the pinned upstream commit and adaptations |
| Full and incremental source SELECTs | `ADF/gias2-readmodel/queries/establishments-bau.sql`, `incremental/establishments-rowversion.sql` |
| Reference extraction and change detection | `queries/references-bau.sql`, `incremental/capture-window.sql` |
| Primary staging and writes | `migrations/05-establishment-snapshot.sql` |
| Valid-record wrapper and optional-detail handling | `migrations/06-apply-valid-establishment-snapshot.sql` |
| Structure and field-value checks | `migrations/07-verify-establishment-snapshot.sql`, `08-verify-establishment-values.sql` |
| Provider-to-app mapping | `migrations/09-gias2-read-model-projection.sql` |
| Ownership, bookmarks and missing-record checks | `incremental/000-run-lock.sql`, `001-rowversion-control.sql`, `002-source-inventory.sql` |
| Native replication and subscriber projections | `replication/001-publication.sql`, `002-projections.sql`, `003-validation.sql`, `004-activate.sql` |
| ADF definitions and embedded SQL | `ADF/gias2-readmodel/pipeline/` |
| Tactical implementation | `ADF/tactical/`, with shared app loading in `ADF/shared/read-model/` |

Unless a full path is shown, the ETL paths in this table are under `ADF/gias2-readmodel/`.

The upstream fixture scripts are reference material, not ADF entry points. Our queries are static SQL; there is no query-generation project to run. The checked-in source SELECTs are also embedded in pipeline JSON. ADF does not open the SQL files at runtime.

## Changing a mapping

Read the [mapping guide](gias2-readmodel/mappings.md). Follow the field from the BAU SELECT through staging, normalisation, target writes and validation. If it reaches the app, also check mapping `09` and the subscriber projections.

Update both source SELECTs and their embedded pipeline copies when relevant. Keep the capture/fingerprint SQL and its embedded copies in sync too. Bump `MappingVersion` for changed mapping rules, then deploy the matching SQL and pipeline definitions together.

Fresh schema creation and ETL installation are separate steps. For an existing `1984ee1` model, the [rename procedure](gias2-readmodel/databases.md#rename-the-1984ee1-model) uses schema migration `003` and ETL migration `10`. These do not upgrade the earlier fixed-ID model. Publishing JSON does not install database functions or schemas.

## Incremental loading and recovery

- SQL Server `[timestamp]` is a rowversion, not a date. The range is `>= saved position` and `< safe upper bound`, using `MIN_ACTIVE_ROWVERSION()` and snapshot reads.
- A shared run lock covers extraction through replication and validation. Both E2E routes use it. Do not release another run's lock to force a load through.
- The bookmark is saved only after the load, inventory, replicated checkpoint and projection checks pass. A later failure does not undo primary transactions that already committed.
- Reference fingerprints include dictionaries, geography, County and census-date data. A changed fingerprint or mapping version forces a baseline; other deltas reuse the saved reference batch.
- An unchanged run skips provider/reference copies but still reads the complete URN inventory and validates projections.
- Missing or out-of-scope records enter a review register. Their target data and app visibility are retained; quarantine does not mean moving or deleting those rows.
- Rejected rows can be part of a successful run. They retain reasons and are retried on a relevant source change or full load, not on every empty incremental run.

The development BAU copy is refreshed periodically. Its old bookmark may then miss records. Follow the [rebaseline procedure](gias2-readmodel/how-it-works.md#when-the-bau-copy-is-refreshed); automatic refresh detection is not configured. Do not change bookmark values just to get past a failure.

For failures, use the [troubleshooting guide](gias2-readmodel/troubleshooting.md). Preserve batch evidence. The 9 December rebuild kept older schemas under `release_*_20261209` for rollback; check the run evidence and dependencies before considering cleanup. Do not drop a replication slot or reset a subscription as a routine retry: another subscription may depend on it.

## Targets, credentials and runtime

Read [development.json](../../ADF/environments/development.json) for target defaults. The recorded test layout is:

| Route | Databases |
| --- | --- |
| Full E2E | `GIAS2TestdB` → `ReadReplicaTestFullE2E` |
| Tactical | `ReadReplicaTest` |

Use [Set-AdfTargets.ps1](../../ADF/scripts/Set-AdfTargets.ps1) and the [target guide](gias2-readmodel/targets.md) to change defaults. The script edits files only. Preparing databases, configuring replication, updating credentials and publishing are separate work. Existing self-hosted-runtime credentials are bound to their server/database context.

The factory is `s189t01-eprdat-development-adf`. The VM `s189t01-eprdat-dv-shir-test` hosts `AzureVmIntegrationRuntimeTest`. BAU lookups use `BauManagedVnetIntegrationRuntime`; Copy and PostgreSQL activities use the VM runtime. See [connections](connections.md) and [VM setup](vm.md) before changing networking.

VM control is manual in this setup. Wait for its runtime node to be online before loading. Deallocate it after the relevant runs finish; native database replication continues independently. Check for other users of the VM first.

Keep passwords, tokens and runtime registration keys out of prompts, logs and source control. Linked-service templates contain placeholders; do not overwrite working published credentials with them. Use an authorised connection method rather than inventing credentials.

## Verify changes

From the repository root:

```powershell
./ADF/scripts/Validate-Adf.ps1
```

This checks ADF references, embedded SQL copies and PowerShell syntax without connecting to databases. It is not a SQL integration test or a deployment.

For an authorised live run, use the [cheat sheet](cheat-sheet.md) and [checks](gias2-readmodel/checks.md). Use the parent run ID when inspecting primary batch evidence:

- Primary: `etl.bau_incremental_run`, `etl.establishment_snapshot_run_summary` and rejection/detail-issue tables.
- Subscriber: `SELECT * FROM projection.validate();` — expect passing validation, no mismatches or pending queue entries, and 27 ready tables for the pinned model.
- Follow-up: expect zero provider/reference copies when source and mapping are unchanged, with the run complete and its lock released.

The last recorded provider-schema Azure verification was **9 December 2026**, using upstream `5d7d520`: 50,996 selected providers, 50,730 accepted, 266 rejected. All 27 published table counts/checksums matched, IDs were preserved, and the unchanged follow-up copied zero providers/references. These are dated results, not a guarantee of current data or live configuration. Read the [run evidence](gias2-readmodel/checks.md#provider-schema-rename-9-december-2026) for details.

SQL regression checks were run locally; they are not yet part of CI. Web UI checks were not repeated for that schema release. Production performance, automatic ADF deployment, production monitoring and further dataset coverage remain separate work. Groups, governance and additional sites are not loaded by this route. Check [field coverage](schema-compatibility.md#field-coverage) before assuming an app field is populated.

## Starter prompt

```text
Read documentation/adf/ai-handover.md in this checkout, then the linked
files relevant to my task. Use repository code and dated evidence rather
than assuming access to the original chat. Check the branch, local changes
and intended environment. Explain what you find, carry out the requested
work within my scope, and report exactly what you changed and verified.

Task: [describe the change, investigation or setup I need]
```
