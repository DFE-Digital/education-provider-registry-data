# New database setup template

Copy this page for each setup and fill in the values. A new database normally reuses one of our routes. You do not need to design another pipeline for each database.

## Setup record

| Setting | Value |
| --- | --- |
| Route | Tactical / Full E2E |
| ADF factory | `<factory>` |
| PostgreSQL server(s) | `<hostname>` |
| Primary database — E2E only | `<primary>` |
| App database | `<read-model>` |
| Settings file | `ADF/environments/new-test.json` |
| Setup owner | `<name>` |

This template switches an existing route. A parallel deployment needs its own resource names or factory; publishing the same names into the same factory replaces existing definitions. Keep separate connections and databases. The current E2E replication script uses fixed role/slot names: another pair on the same publisher server needs a planned cutover or unique replication names first.

## 1. Create the databases

Create the empty database(s), then follow [schema setup](../databases.md). Use an administration login for installation, then grant the ADF login access to the required staging, target tables, sequences and functions. Test those permissions as the ADF login.

- **Tactical:** app schema only.
- **Full E2E:** primary schema and reference seed; app schema plus empty GIAS2 tables in the subscriber. Do not seed the subscriber's GIAS2 tables.

Use the [network and connection requirements](connections.md) if the server is new. Creating a database does not configure runtime access or database permissions.

## 2. Install the loader

Follow the script order for [tactical](tactical/README.md#set-up-the-etl) or [full E2E](gias2-readmodel/databases.md).

For non-default E2E database names, run this in each installation connection, using that connection's actual database name:

```sql
SET epr.expected_database = '<database-name>';
```

For E2E, [connect replication](gias2-readmodel/replication.md), wait for 20 ready tables, then run `004-activate.sql`. Expect `activation_ready=true`. On a fresh empty pair, `validation_passed=false` is expected until the first load; populated pairs must pass validation.

## 3. Set the targets

From the repo root:

```powershell
Copy-Item ./ADF/environments/development.json ./ADF/environments/new-test.json
```

Edit the new file. Change `Tactical` or `FullE2E` as needed; retain the other route's settings. Keep passwords out of this file.

```powershell
./ADF/scripts/Set-AdfTargets.ps1 -EnvironmentFile ./ADF/environments/new-test.json
./ADF/scripts/Validate-Adf.ps1
```

Review the diff and [publish to the intended factory](connections.md#publish-json). Re-enter and save/test the PostgreSQL credentials for each changed target; the old encrypted credential is database-bound. These commands do not provision databases or deploy ADF.

## 4. Run and check

Start the runtime VM, then follow the [run flags](cheat-sheet.md#run):

| Route | Entry point |
| --- | --- |
| Tactical | `BauToReadModel_FullRefresh` |
| Full E2E | `BauToGias2_Incremental` — first run establishes a baseline |

Check the database ledgers, rejections and a known establishment in the app. For E2E, expect projection validation to pass, the run lock to be clear and an unchanged rerun to copy zero providers. Do not copy an old bookmark into a fresh primary.

If BAU is refreshed, follow the [rebaseline procedure](gias2-readmodel/how-it-works.md#when-the-bau-copy-is-refreshed). Update the app connection after verification, then deallocate the runtime VM.

## If the data flow needs a new pipeline

Copy the closest route, give its JSON file and resource the same new name, and update any caller references. Confirm the source SELECT, datasets, staging/apply SQL and validation match the new data. Keep load flags disabled by default. Publish connections and datasets first, then workers, then entry points; verify one batch before scheduling it.
