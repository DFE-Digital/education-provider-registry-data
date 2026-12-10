# How the load works

Before reading BAU, either E2E route claims a shared database lock for its run ID. It holds ownership through apply, replication and validation. Another load is refused until the owner finishes or is recovered.

1. **Choose a safe window.** SQL Server rowversion identifies inserts and updates. The upper bound excludes changes still being committed.
2. **Read and map.** The source SELECT applies Martin's mapping rules and returns 88 fields. ADF copies them into PostgreSQL staging.
3. **Apply.** PostgreSQL validates the staged records and inserts or updates the normalised tables. Existing IDs are kept. Rejected rows keep their reasons.
4. **Check missing URNs.** ADF copies the complete key list for source statuses 1, 2 and 3. Missing or newly out-of-scope imported records enter a review register; their data and app visibility remain unchanged.
5. **Replicate and project.** PostgreSQL copies committed changes to the subscriber. Subscriber triggers update the provider and search aggregates.
6. **Complete.** ADF waits for a replicated checkpoint and passing checks, then saves the successful position.

Apply and replication run inside PostgreSQL. If a later step fails, earlier primary commits remain; the saved bookmark lets us replay the load safely.

## How incremental extraction works

Think of the saved position as a bookmark. BAU's `dbo.Establishment.[timestamp]` is a SQL Server **rowversion**: a changing number, not a date/time. An insert or update gives the row a new number.

```text
Saved bookmark → capture safe upper bound → copy rows in that range
                                                 ↓
                                      stage → apply → replicate → check
                                                                    ↓
                                                        save new bookmark
```

- **First run:** no bookmark exists, so load a baseline.
- **Later runs:** read rows with `rowversion >= bookmark` and `< upper bound`.
- **Safe upper bound:** `MIN_ACTIVE_ROWVERSION()` keeps changes still being committed for a later run. Reads use SNAPSHOT isolation.
- **Success:** save the upper bound as the next bookmark, after apply, inventory and replicated checkpoint/validation checks pass.
- **Failure:** keep the previous bookmark. Rerun the parent after resolving the failure; existing IDs are retained and unchanged values are skipped. Primary commits already made are not rolled back.

For example, with bookmark **100** and upper bound **150**, read versions **100–149**. After success, the next run starts at **150**. These numbers illustrate the range; the scripts use hexadecimal values.

This reads current changed rows, not a history of every edit. Unchanged runs skip provider/reference copies, but still read the complete URN inventory and check projections. Rowversion cannot detect deleted rows; the inventory records missing or out-of-scope providers for review and retains their data and app visibility. A status change outside 1, 2 and 3 therefore cannot disappear silently from the reconciliation.

A changed lookup fingerprint or `MappingVersion` forces a full refresh, because an unchanged provider may now map differently. The fingerprint includes all 19 dictionaries, geography and `IndependentSchools.CensusDate`; a census-date edit is detected even when the provider rowversion does not change. Otherwise the loader reuses its saved reference batch.

Rejected records retain their reasons and can be part of a completed run. They are reconsidered when their source row changes or a full refresh runs; an unchanged incremental rerun does not retry them automatically.

This applies to the **full E2E route**. The tactical route still extracts the full selection each run.

[Source → transformation → target mappings](mappings.md).

## When the BAU copy is refreshed

Rowversion bookmarks apply to one continuous source history. Our development BAU copy is periodically refreshed; records can then appear behind an existing bookmark. Do not treat an unchanged incremental run as proof that a refreshed copy has been fully loaded.

After a refresh, update the parent pipeline's `MappingVersion` default with a new baseline identifier and publish it. The next incremental run then performs a full baseline. Keep that same value for subsequent runs until the next refresh or mapping change. The refresh process must tell the load owner when this is needed; automatic refresh detection is not configured.

If the source counter has moved backwards, the pipeline stops instead. Review the source replacement and establish a new baseline before resuming; do not manually advance or rewind the saved position to bypass the check.

The separate full-refresh pipeline can reconcile the current data, but it does not reset or advance the incremental bookmark.

## Mapping changes

Edit the [static SQL](../../../ADF/gias2-readmodel/incremental/establishments-rowversion.sql), update the matching worker SQL variable, bump `MappingVersion` and publish together. ADF does not read the SQL file at runtime.

## Current scope

This route selects source statuses 1, 2 and 3, matching upstream's development scope. It does not load groups, headteachers, named SEN provision, inspection records or additional sites. Religion, diocese, further-education type, section 41 status and special-class flags now resolve from source codes. The Ofsted URL is a derived search link, not an inspection result. Mandatory failures reject records; invalid optional details are retained for review and omitted from the loaded detail.

Pupil totals and FSM numbers load into GIAS2 and project into the app. Boys/girls counts and FSM percentage are not stored by the current primary loader, so the full route leaves those app values NULL.

The subscriber receives 26 business/reference tables plus a checkpoint (27 total). It is a selected feed, not a full database mirror or an Azure physical read replica. Schema changes need deployment to both databases.

[Back to running the load](README.md)
