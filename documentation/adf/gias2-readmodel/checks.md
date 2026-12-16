# Check a run

See the [latest Azure results](#provider-schema-rename-9-december-2026) and [app compatibility notes](../schema-compatibility.md). Earlier test runs are kept below for reference.

Use the **parent pipeline run ID**, not the worker ID.

In **GIAS2TestdB**:

```sql
SELECT run_id, status, copied_rows, finished_at, error_message
FROM etl.bau_incremental_run
ORDER BY started_at DESC
LIMIT 2;
```

Expect `complete`. An unchanged follow-up should copy zero providers.

For a run that copied providers, inspect `etl.establishment_snapshot_run_summary` using its run ID as `batch_id`. Check accepted/rejected counts and `validation_passed`. Rejection reasons are in `etl.establishment_snapshot_rejection`. Success does not mean every BAU record was accepted.

## Rejections and missing records

Checked on **30 November 2026**, baseline batch `ea2bcad7-cd36-4afc-896a-51db3c93d834`: 83,094 staged, 50,835 accepted and 32,259 rejected.

Each rejected record is counted once below:

| Cause | Records | Explanation |
| --- | ---: | --- |
| Unsupported status | 31,988 | Target statuses are codes 1–4 only. Includes 30,238 archived, 1,469 pending approval, 259 created in error and 22 other records. |
| Geography/jurisdiction | 246 | Reference rows exist, but lack the required English/Welsh jurisdiction: 239 offshore/overseas authority records and seven with authority “Not recorded”. |
| Closure before opening | 20 | Staged dates violate the target date order. E.g. URN 135469 opens in 2008 but closes in 1945. |
| Unsupported closure reason | 5 | Three use “Created in Error - coversion not going ahead”; two use “No longer meets accreditation standards”. Neither label exists in target reference data. |

Another reported reason, `missing_type_or_phase` (29,848), overlaps entirely with the unsupported-status group. Most are archived early-years settings or legacy types; do not add that count to the total above.

Next decisions: agree which BAU statuses/provider types belong in GIAS2, how offshore authorities should map, and whether to add the two closure reasons. Date corrections need source-data review. Agree who owns these mapping decisions and source corrections. This investigation did not change the rules or source records.

In **GIAS2TestdB**, replace `PARENT_RUN_ID` with a run that copied providers:

```sql
SELECT reason, count(*) AS records
FROM etl.establishment_snapshot_rejection r
CROSS JOIN LATERAL unnest(r.reasons) AS reasons(reason)
WHERE r.batch_id = 'PARENT_RUN_ID'
GROUP BY reason
ORDER BY records DESC, reason;
```

One record can have several reasons, so these counts can exceed the rejected total. Optional-detail issues are recorded separately in `etl.establishment_snapshot_detail_issue`; they do not necessarily reject the establishment.

For imported records missing from BAU:

```sql
SELECT source_name, urn, first_missing_at, last_missing_at
FROM etl.bau_missing_establishment
WHERE status = 'quarantined'
ORDER BY last_missing_at DESC, urn;
```

Quarantine is a review register: the establishment remains in GIAS2 and visible in the app. A later source return marks it restored.

## Read model and app

In **ReadReplicaTestFullE2E**:

```sql
SELECT * FROM projection.validate();
```

Expect `validation_passed = true`, zero mismatches and all 27 tables ready for the current model. Historical runs below used 20.

Point the web app's `eprweb_dotnet_db_connection` at **ReadReplicaTestFullE2E**. Keep credentials out of source control. A local app needs network access or its database tunnel running.

Check a known URN in search and details, name/postcode search, filters and pagination.

## Pipeline verification: 24 November 2026

| Run | Outcome | Time |
| --- | --- | --- |
| Incremental | One new BAU establishment loaded | 8m 23s |
| Follow-up | Zero provider/reference copies | 4m 30s |

GIAS2 and both app projections held **50,836** establishments. All 14 business-table checksums matched, existing app rows were not rewritten, and 31 HTTP checks passed. There were no new rejections. The baseline's **32,259 rejected records** remain retained for review; the investigation above explains their causes. Those rejections still need review with the mapping and data owners.

## App verification: 30 November 2026

Built the current local web app and connected it to `ReadReplicaTestFullE2E` with read-only sessions. Used the latest completed E2E run, `59078aea-3a9b-475d-b794-98cf370f4c69` (24 November); no new load was triggered.

All **41 functional checks** and **14 field checks** passed: search by URN/name/postcode, pagination, provider-type filter, empty/missing results, establishment details, type/phase, closed status, IDs and age range. Eleven establishments covered mainstream, specialist, overseas and children's-centre records. The subscriber had 50,836 establishments/search records, the matching checkpoint, 15 ready tables and zero projection mismatches.

Browser inspection and a pupil-count check found these gaps:

| Issue | Evidence / follow-up |
| --- | --- |
| Pupil count missing | URN 100000 has 229 pupils in GIAS2 but a blank app field. The replication publication omits `capacity_and_pupil_measures`. The supplied read-model schema and .NET aggregate contract have no pupil-count field, and the core query mapper does not populate `Pupils`. This needs an upstream contract/mapping change before our projection can deliver the value. |
| Internal filter label | Search displays `searchprovidertypename`; use a readable provider-type label. Filtering itself passed. |
| Missing page title | Establishment pages display only “- Find education provider information - GOV.UK” in the browser title. Include the establishment name. |

Checked the packages used by the app: `DfE.EducationProviderRegistry.Data.DatabaseModels` **1.0.97** and `DfE.EducationProviderRegistry.Core.Query` **0.0.45**. At that time, the live `core` schema also had no pupil-count column. The [2 December comparison](../schema-compatibility.md) confirms that the newer packages now support this field; the database and projection upgrade was completed on 2 December (see below).

These checks did not change code or data. Projection validation checks the mapped fields; it does not check every field in the primary.

## Verification: 2 December 2026

Both routes succeeded against BAU after the schema, mappings and projections were upgraded:

| Route/run | Result |
| --- | --- |
| Tactical `6c39e61b-fcf9-4948-aa8e-c552499bd399` | 83,171 source rows copied; apply and validation passed. Read model holds 88,796 establishments. |
| E2E `b1cb616e-1858-473a-83f0-09583cff7f31` | 399 changed rows; 383 accepted, 16 rejected for unsupported statuses. 23 inserted, 3 updated, 357 unchanged. |
| E2E follow-up `81217199-7376-4875-8456-4cc26da016da` | Complete; zero providers copied, bookmark advanced. Full URN inventory still checked. |

Tactical accepted 83,168 of the 83,171 copied rows; three were rejected for missing names. Its 88,796 target records comprise those 83,168 plus 5,628 retained URNs absent from that extract. The tactical upsert does not remove older records.

The primary and E2E read model hold **50,859** establishments. All **19 business-table counts and checksums match**; all 20 replication tables are ready. Projection validation has zero mismatches and existing read-model IDs are unchanged. Neither inventory run found missing imported establishments. Rejected rows remain available for review.

The current app passed **84 checks** across the two databases: pupil totals, details, URN/name/postcode searches, supported filters, pagination, closed-provider toggle and empty/missing results. URN 100000 shows **229 pupils** in both. The earlier pupil-count gap is resolved; [remaining field limits](../schema-compatibility.md#field-coverage) still apply.

A slow JSON-to-row conversion found during backfill was changed to evaluate once per row. A local 1,000-row comparison improved from 2,591 ms to 39 ms; production performance still needs measuring. The failed/cancelled attempts were retained, then both routes were rerun successfully.

Temporary app processes, database relay and local test container were stopped after verification. The integration-runtime VM was deallocated; native database replication continues independently.

## Local safety checks: 2 December 2026

The four review fixes passed 23 checks in disposable PostgreSQL 17 databases, plus eight pipeline wiring checks: direct legacy upgrade, tactical subscriber refusal, shared run ownership, stale-batch rejection, bookmark/failure recovery, permission preflights and failed subscription cleanup. A simultaneous full/incremental acquisition allowed one owner only. Existing subscription retries preserved the slot and password.

These fixes were applied to the Azure test databases and published on 2 December. Follow the [existing-setup deployment steps](databases.md#apply-the-run-safety-changes-to-an-existing-setup) for another environment. SQL regression tests are not yet part of CI.

## Azure safety verification: 2 December 2026

| Run | Result |
| --- | --- |
| Incremental `e6b41297-e617-4eed-8fd3-4bbf5249c37d` | Succeeded in 7m 52s; zero providers copied, inventory checked, bookmark advanced and lock released. |
| Tactical `aecc4e8a-1379-4926-ac74-6aa7071f61cb` | Succeeded in 3m 10s; 83,168 unchanged records and three missing-name rejections. IDs preserved. |
| Full refresh `9e049eb4-2f9f-4392-acb0-f06320ea462c` | Succeeded in 20m 7s; 83,171 staged, 50,881 accepted, 32,290 rejected. 22 inserted, two updated, 50,857 unchanged. |
| Competing full refresh `d43f0bf7-1452-4830-b7d1-a8004d9b6123` | Expected failure at lock acquisition, before copying. Cleanup left the incremental owner's lock intact. |

A read-only probe through the subscriber's existing connection confirmed that the tactical role guard refuses it before starting a batch. The temporary probe pipelines were removed. Only the four maintained pipelines remain.

The primary and E2E aggregates hold **50,881** establishments. All **19 business-table counts and checksums match**; projection validation passed with 20 ready tables and zero mismatches. Existing app IDs and the 229-pupil sample are unchanged. Full refresh left the incremental bookmark unchanged and released its lock. The runtime VM was deallocated.

The full refresh also found 22 records absent from previous staging. Their source rowversions predate the saved bookmark. The development BAU database is periodically refreshed, so bookmarks must not be reused across refreshes without a new baseline. See [source refreshes](how-it-works.md#when-the-bau-copy-is-refreshed).

A target-switch test exposed the VM runtime's database-bound encrypted credentials. [Target changes](targets.md) now include re-saving credentials for the new target. Current targets and credentials were preserved.

[Something failed?](troubleshooting.md)

## Upstream schema update: 8 December 2026

Tested upstream `1984ee1` (4 December) with disposable PostgreSQL 17 and SQL Server 2022 containers, using synthetic fixtures. No BAU/Azure databases or published ADF definitions were changed. These are functional checks, not a full-volume performance result.

- All 14 PostgreSQL checks passed: fresh installation, refusal of the previous schema, 27-table initial synchronisation, empty activation, dictionary/code resolution with deliberately different identity values, exclusions, census/classification fields, projections, stable IDs, unchanged reruns, updates, cached-reference deltas and retained out-of-scope records.
- All seven SQL Server checks passed: full and rowversion SELECTs, dictionary extraction, scoped inventory, census-only change detection and both diagnostic queries.
- Both Copy definitions map all 88 SELECT fields plus the batch ID. Offline validation checks full-refresh SQL and capture/fingerprint copies too; an intentional SQL-copy mismatch was rejected.

The Azure pair was rebuilt on 9 December. Its old schemas were kept for rollback; the load results are recorded below.


## Azure schema release: 9 December 2026

Reused `GIAS2TestdB` and `ReadReplicaTestFullE2E` for upstream `1984ee1`. Their previous schemas remain under `release_*_20261209` for rollback. The tactical database and pipeline were unchanged.

Baseline `3248e0ae-304a-47a0-a6b0-9d90b7000456` succeeded: **50,996 copied, 50,730 accepted, 266 rejected**. Primary value checks found zero mismatches; all 27 publication table counts and checksums matched the subscriber.

- Rejections: 246 geography mappings and 20 closure dates before opening. Original staged rows and reasons remain available for review.
- Optional details: 1,757 accepted establishments have 1,760 recorded issues, mostly missing specialist-provision measures. The establishment is retained; invalid optional detail is withheld.
- The new source scope excludes 156 previously loaded establishments. They remain in the archived schemas rather than the rebuilt active dataset.

The bulk load exposed slow address/site trigger lookups and repeated scans of the drained projection queue. Both were corrected and the subscriber replayed from its retained slot; the primary was not reloaded. Fourteen local replication checks passed. Separate bulk checks covered 5,000 address/site inserts (0.43s), 50,000 deferred queue entries (0.58s), linked-address updates and repeated flushes in one transaction. These are local timings. The Azure baseline's apply and value verification still took about 25 and 12 minutes respectively; production performance remains to be measured.

Restored the previously approved `pgcrypto` and `btree_gist` extension allowlist entries alongside `pg_trgm`; no server restart was required. Deployment kept the existing database targets and ADF credentials. Web UI checks have not been repeated for this release.

Baseline acceptance also confirmed unchanged primary UUIDs and app/search IDs for matching URNs, zero projection mismatches, an empty queue, 27 ready tables and no held run lock. URN 100000 still has 229 pupils. The temporary ID-preservation helpers were then removed; normal ETL no longer depends on the archived schemas.

Unchanged follow-up `b0a071fc-0a1d-4d41-a0d2-fb6f2d319a0d` succeeded: **zero providers and references copied**, 50,996 URNs inventoried, bookmark advanced and lock released. All 27 table counts and checksums matched again. Only the four maintained pipelines remain; the three published E2E definitions match the repository.

The runtime VM was deallocated after both runs. Native replication remained active with 27 ready tables and an empty projection queue. Repository validation passed for 19 ADF resources; local documentation links resolve. Changes remain uncommitted.


## Provider schema rename: 9 December 2026

Updated to upstream `5d7d520`: `education_provider` schema, provider tables/IDs and source aliases. The app contract, ETL audit/function names and ADF activity names stay unchanged. The tactical route was untouched.

| Run | Result |
| --- | --- |
| Baseline `31cf967e-7c80-43c4-8eb6-e5aa4906a9cc` | 50,996 providers and 96,830 reference rows copied; 50,730 accepted, 266 rejected. Zero inserts/updates, 50,730 unchanged. |
| Follow-up `9fa1ce16-283d-44f5-9f53-09a13fca734e` | Zero providers/references copied; 50,996 URNs inventoried. Non-full incremental window completed and lock released. |

Both runs passed field/inventory/projection checks. All 27 published table counts and checksums match. Provider and both aggregate ID fingerprints are unchanged; URN 100000 still has 229 pupils. The rename itself preserved all 81 target-table fingerprints in each database, including IDs, and retained the existing subscription/slot. App values were unchanged.

Kept the original BAU source identifier, `t1dv-edubase/establishment`. A temporary renamed identity was consolidated while idle: its verified rowversion was identical and all run history was retained. No bookmark position was changed. The follow-up confirmed zero-copy extraction through the original identity.

Initial attempt `abc593e2-3b3d-46eb-8bb3-82873d9b0e01` passed apply/value checks but failed inventory because a retained-payload audit column had not been renamed. The correction is in `10-provider-terminology.sql`. It was applied with the loader idle; the failed window did not advance its bookmark. Failed staging and rejections remain available for review.

Local checks passed: 14 for a fresh provider pair, seven SQL Server checks and 24 for the populated upgrade, post-upgrade loading/inventory, safe reruns and ETL definitions matching a fresh install. The source-identity reconciliation also refused unequal bookmarks and preserved matching positions/history. All four upstream schema/mapping copies match the pinned revision.

Only the four maintained pipelines remain. All three published E2E definitions match the repository. Web UI checks have not been repeated for this release; verification covered database fields and projections.

The runtime VM was deallocated after verification. Native replication remained active with 27 ready tables and an empty projection queue. Offline validation passed for 19 ADF resources; 143 local links across 20 documentation pages resolve. Changes remain uncommitted and unpushed.
