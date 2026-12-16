# Choose a data load

New to ADF? Read the [two-minute tour](adf-tour.md).

Working with an AI assistant? Give it the [AI handover guide](ai-handover.md).

Start with the [pipeline cheat sheet](cheat-sheet.md) for setup order, run flags and checks. For a new target, fill in the [database setup template](new-database-template.md).

| Route | Flow | Setup and run |
| --- | --- | --- |
| Tactical | BAU → staging → app read model | [Tactical guide](tactical/README.md) |
| Full E2E | BAU → GIAS2 → logical replication → app projections | [Full E2E guide](gias2-readmodel/README.md) |

## Pipelines

| Pipeline | What it does | When to use it |
| --- | --- | --- |
| `BauToGias2_Incremental` | Runs the E2E worker and records failures. Loads a baseline first, then changes. | Normal E2E entry point. |
| `BauToGias2_IncrementalWorker` | Loads and checks GIAS2 changes, reconciles missing URNs, validates replication and projections, then saves the bookmark. | Called by the incremental parent; do not run directly. |
| `BauToGias2_FullRefresh` | Copies the full source selection into staging, applies valid records to GIAS2 and checks replication and app projections. | Manual full refresh for investigation or reconciliation. Leaves the incremental bookmark unchanged. |
| `BauToReadModel_FullRefresh` | Copies the full source selection into staging, then validates and upserts the app aggregates directly, bypassing GIAS2 and replication. | Tactical route. |

ADF folders: **Full E2E**, **Full E2E/Workers** and **Tactical**. Full refresh means re-read and upsert; it does not clear the target database.

Use separate read-model databases. The two routes must not write the same app aggregates.

Both routes use the same [runtime VM](vm.md).

The [governance outline](../../ADF/governance/README.md) is separate future work. `BauToGias2_Governance_Draft` intentionally fails before any placeholder steps. It is not published and must not be used for a load.

[Connections and runtimes](connections.md) lists the shared setup and credential requirements. Check [app/schema compatibility](schema-compatibility.md) before running the latest web app.
