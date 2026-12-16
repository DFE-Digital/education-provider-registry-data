# ADF data loads

| Folder | Route |
| --- | --- |
| [tactical](tactical/) | BAU → app read model directly |
| [gias2-readmodel](gias2-readmodel/) | BAU → GIAS2 → replication → app projections |
| [governance](governance/) | Draft outline for BAU governance; intentionally blocked |
| shared | Shared connections, runtimes, private endpoint and read-model loader |
| scripts | Offline validation and target configuration |
| environments | Server/database settings used to update repo defaults |

Schemas and reference seeds live under `db/`; follow [database setup](../documentation/databases.md) first. `ADF/` contains the pipelines, connections, queries and SQL loaders for each route.

[Quick setup and run cheat sheet](../documentation/adf/cheat-sheet.md) · [Route guides](../documentation/adf/README.md).

From the repository root:

```powershell
./ADF/scripts/Validate-Adf.ps1
```

Validation does not connect to Azure or run a load. CI does not deploy ADF resources.
