# Governance load — draft

`BauToGias2_Governance_Draft` is an outline for the next slice. It is not published or connected to a database. Running it intentionally fails at the first activity. The remaining activities are Wait placeholders, not implemented ETL.

```text
BAU appointments → staging → GIAS2 governance → replication/projection → validation
```

Martin's starting points are the [governance schema](https://github.com/DFE-Digital/education-provider-registry-docs/blob/main/models/schema/governance/governance-schema.sql) and [BAU transform](https://github.com/DFE-Digital/education-provider-registry-docs/blob/main/models/schema/governance/transforms/governance-appointment-from-bau.sql). They cover establishment appointments, roles, terms and chair assignments. People/names and appointing bodies are not modelled yet, so this is not enough to populate the app's governor pages.

Before replacing the stop and placeholders:

- Adapt the local-only schema without its drop/recreate behaviour.
- Agree the source scope, handling of ended/deleted appointments and access to any future personal data. The current transform selects one URN and current appointments; it is not an incremental feed.
- Preserve source appointment keys in ETL state and target IDs across reruns; the fixture loader generates new UUIDs and is not an upsert.
- Add run-scoped staging, validation/rejections and apply SQL. Share the E2E run lock when writing the same primary.
- Decide which tables to replicate and how to project the completed model into the app. The current 20-table publication and readiness checks do not include governance.
- Configure connections, prove a first load, an unchanged rerun and an update, then review before publishing. No trigger or schedule is configured.

The existing establishment routes are unchanged.
