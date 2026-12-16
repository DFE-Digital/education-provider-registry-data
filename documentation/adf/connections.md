# Connections and runtimes

Checked against `s189t01-eprdat-development-adf` on 30 November 2026.

| Linked service | Database | Authentication | Runtime |
| --- | --- | --- | --- |
| BauSqlServer | t1dv-edubase | SQL username/password | BauManagedVnetIntegrationRuntime |
| ReadReplicaPostgresVmTest | ReadReplicaTest | Basic username/password | AzureVmIntegrationRuntimeTest |
| Gias2Postgres | GIAS2TestdB | Basic username/password | AzureVmIntegrationRuntimeTest |
| Gias2ReadModelPostgres | ReadReplicaTestFullE2E | Basic username/password | AzureVmIntegrationRuntimeTest |

BAU server: `s189t01-eprapi-dv-edubase-sql.database.windows.net`. Encryption is mandatory; `trustServerCertificate=false`.

PostgreSQL server: `s189t01-eprdat-dv-pg.postgres.database.azure.com`, port 5432, `sslMode=5`.

## Shared setup

The [shared JSON](../../ADF/shared/) includes both runtimes, the BAU connection, managed VNet `default` and SQL private endpoint `mpe-edubase-dev-sql`. That endpoint is currently approved.

Create the managed VNet, runtimes and private endpoint first; obtain endpoint approval. [Register the VM node](vm.md). Then configure connections, datasets and pipelines. BAU lookups use the managed VNet runtime; Copy runs on the VM runtime. Both are needed. For BAU connection tests, temporarily enable [interactive authoring](https://learn.microsoft.com/en-us/azure/data-factory/managed-virtual-network-private-endpoint#interactive-authoring) on `BauManagedVnetIntegrationRuntime` and wait until ready. Disable authoring after testing.

## Credentials and targets

The published connections store encrypted credentials in ADF. Templates retain the settings above but replace usernames/passwords with configuration markers. Enter authorised credentials in ADF; never publish placeholders over working credentials.

The VM runtime's encrypted credentials are bound to their server/database context. After changing targets, re-enter and save/test the password for the new target. Parameter bindings alone do not make that encrypted credential portable.

`Gias2KeyVault` exists in ADF but is not used by these routes. No Key Vault secret is required by the current templates.

All three published PostgreSQL services bind `Server` and `Database` parameters. The GIAS2 bindings were connection-tested on 30 November 2026; tactical bindings were added on 2 December with credentials and defaults preserved. Change targets through the route pipeline after preparing the new databases. [Target changes](gias2-readmodel/targets.md).

## Publish JSON

Pushing to Git does not deploy ADF. From the repo root, run `./ADF/scripts/Validate-Adf.ps1` before uploading changes.

For a fresh setup, create the runtimes/private endpoint and linked services in ADF Studio's **Manage** area using the checked-in settings. Enter credentials there and test connections. When configuring the PostgreSQL services, retain their parameter expressions. Publish Studio changes before uploading dependent datasets or pipelines.

For datasets and pipelines, use PowerShell 7 and Azure CLI. Sign in with `az login`, select the intended subscription with `az account set --subscription <id>`, then upload each file:

```powershell
$subscription = az account show --query id -o tsv
$factory = "https://management.azure.com/subscriptions/$subscription/resourceGroups/s189t01-eprdat-dv-rg/providers/Microsoft.DataFactory/factories/s189t01-eprdat-development-adf"
$kind = 'datasets'
$file = 'ADF/gias2-readmodel/dataset/Gias2BauSource.json'
$name = (Get-Content -LiteralPath $file -Raw | ConvertFrom-Json).name
az rest --method put --url "$factory/$kind/${name}?api-version=2018-06-01" --body "@$file" --output none
if ($LASTEXITCODE -ne 0) { throw "Upload failed: $name" }
```

Upload datasets first. For each pipeline, change `$kind` to `pipelines` and `$file` to its path; upload child pipelines before parents. Each upload replaces that named live definition immediately; it does not run it. There is no **Publish all** step for this REST method. See Microsoft's [create/update API](https://learn.microsoft.com/en-us/rest/api/datafactory/pipelines/create-or-update).

Do not use this example to upload linked-service placeholders over working credentials. Refresh ADF Studio after uploading. If the factory uses Git authoring, keep its branch in sync before a later Studio publish.

[Back to routes](README.md)
