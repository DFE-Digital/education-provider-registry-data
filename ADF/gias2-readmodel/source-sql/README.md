# Upstream mapping

Copied from [education-provider-registry-docs at `5d7d520`](https://github.com/DFE-Digital/education-provider-registry-docs/tree/5d7d520cc2d890e4dd42254ed77b4ce02fd4e3a7/models/schema/education-provider), checked on 9 December 2026:

- `provider-from-bau.sql`: SQL Server extract for one provider and its additional sites.
- `load-reference-data-fixture.sql`: dictionary inclusion and code-based identity resolution.
- `load-provider-fixture.sql`: PostgreSQL mappings for the normalised tables.

These are reference copies, not ADF entry points. The MIT licence is included.

Our [full SELECT](../queries/establishments-bau.sql) removes the fixture-selection variables and keeps source statuses 1, 2 and 3. The [incremental SELECT](../incremental/establishments-rowversion.sql) adds the rowversion window. Both retain our County-name lookup; County changes are included in the fingerprint. ADF embeds these SELECTs rather than reading the files at runtime.

The loader adds run ownership, upserts, rejection history and optional-detail handling. Target IDs resolve through dictionary codes. The target schema is `education_provider`; operational activity/function names and the separate app aggregate contract remain unchanged.

Additional sites, SEN memberships, governance, groups, maintenance and reorganisation loads remain separate work. The [fresh schema](../../../db/schema/gias2/001-provider-schema.sql) is pinned to the same revision.
