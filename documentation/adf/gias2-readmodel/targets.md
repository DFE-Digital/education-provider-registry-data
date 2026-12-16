# Change database targets

## Settings in the repo

Edit [development.json](../../../ADF/environments/development.json) to change the default targets for both routes. It contains server and database names only; keep credentials in ADF.

From the repo root:

```powershell
./ADF/scripts/Set-AdfTargets.ps1
./ADF/scripts/Validate-Adf.ps1
```

The first script updates target defaults in the pipeline and linked-service JSON. It does not connect, publish, create databases or run a load. Review the diff, then [publish the changes](../connections.md#publish-json). For existing linked services, update their parameters/defaults in Studio and retain the credentials; do not upload the template passwords.

For another environment, copy the settings file and pass its path:

```powershell
./ADF/scripts/Set-AdfTargets.ps1 -EnvironmentFile ./ADF/environments/production.json
```

The settings file is used by this local script, not read by ADF at runtime.

## ADF run parameters

All three PostgreSQL linked services use server/database parameters; see [connections](../connections.md). For a one-off run, override the pipeline parameters without changing the repo defaults.

Set these on the parent pipeline, `BauToGias2_Incremental`:

| Parameter | Meaning |
| --- | --- |
| TargetServer / TargetDatabase | GIAS2 primary |
| ReadModelServer / ReadModelDatabase | Subscriber and app projections |

The parent passes them to the worker and its PostgreSQL connections. The full-refresh pipeline accepts the same four parameters.

For tactical `BauToReadModel_FullRefresh`, set `TargetServer` and `TargetDatabase`. They apply to the copy, checks, apply and failure logging.

The current self-hosted runtime credentials are encrypted for a specific server/database. When changing either, re-enter the authorised password in that linked service and save/test it for the new target; keeping the old encrypted credential produces a signature/context error. The settings file changes addresses, not credential bindings. For frequent target switching, use a reviewed Key Vault password configuration; that is not configured by these templates.

Check database permissions and network access too. The BAU source connection is configured separately.

## Fresh database setup

Follow [database/schema creation](../../databases.md), then [ETL setup](databases.md). Before running the primary scripts, execute this in the **same connection**:

```sql
SET epr.expected_database = 'NewPrimary';
```

In the subscriber connection:

```sql
SET epr.expected_database = 'NewReadModel';
```

This configures the SQL guards; it does not change which database you are connected to. With no setting, the guards still expect `GIAS2TestdB` and `ReadReplicaTestFullE2E`.

Pass the new names as `SourceDatabase` and `TargetDatabase` when [connecting replication](replication.md). Set the subscriber's expected name again before activation if you open another connection.

## Existing installations

Changing ADF parameters does not move data or repoint an existing subscription. Install the new databases first. A same-server move needs a planned replication cutover: the fixed slot/subscription names prevent side-by-side bootstrap. The script refuses to overwrite existing replication.

A fresh primary establishes its own baseline. Do not copy the old saved position into an empty database.

Update the web app connection string to the new subscriber and [check the route](checks.md).
