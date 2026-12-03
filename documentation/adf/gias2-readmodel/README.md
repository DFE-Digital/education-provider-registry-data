# Full E2E: BAU → GIAS2 → read model

BAU SQL Server → ADF → GIAS2 → PostgreSQL replication → app read model.

ADF loads the primary. PostgreSQL keeps the read model up to date.

## Run the existing setup

Follow the [cheat sheet](../cheat-sheet.md#run), then [check the databases and app](checks.md). Run the parent, `BauToGias2_Incremental`.

The first run loads a baseline. Later runs load changes. An unchanged rerun should copy zero providers. Run only one BAU loader at a time.

## Set up from scratch

1. [Create the databases and schemas](../../databases.md).
2. [Install the ETL objects](databases.md).
3. [Connect replication](replication.md).
4. [Configure and publish ADF](adf.md).
5. Follow the [cheat sheet](../cheat-sheet.md#run).

[Change database targets](targets.md) · [How it works](how-it-works.md) · [Mappings](mappings.md) · [Troubleshooting](troubleshooting.md)

[Back to routes](../README.md)
