# Source to target mappings

Mappings for the **full E2E route**. Source names are BAU SQL Server columns. Target tables are in the `education_provider` schema.

| BAU source | Transformation | GIAS2 target |
| --- | --- | --- |
| `URN`, `UKPRN`, `EstablishmentNumber`, `EstablishmentName` | Match/upsert by URN; rename fields. PostgreSQL generates `provider_id` on first insert and retains it on reruns. | `provider` |
| `type_code`, `EstablishmentType.group_code` | Resolve the detailed type by code and check its category. Converter and sponsor-led types remain distinct; academy route is retained. | `provider.provider_type_id` |
| `educationPhase_code` | Resolve by dictionary code. Intentional exclusions become NULL; missing dictionary entries are rejected. | `provider.education_phase_id` |
| `status_code` | Look up target status by code. | `provider_lifecycle.provider_status_id` |
| `OpenDate`, `CloseDate`, `lastChangedDate`, opening/closure reason codes | Convert dates; resolve source reason names to target reason IDs. | `provider_lifecycle` |
| `LA_code`, `GOR_code`, district, ward, constituency, LSOA, MSOA, urban/rural codes | Load source geography reference rows; resolve their target IDs by code. Local authority now uses `local_authority_area`. | `provider_geography` |
| `WebsiteAddress`, `TelephoneNumber` | Trim text; blanks become NULL. | `provider_contact` |
| `Street`, `Locality`, `Address3`, `Town`, `County_code`, `Postcode` | Rename address fields; resolve county name. | `address` |
| `siteName`, `UPRN` | Create/reuse the main site and address IDs; link to the education_provider. | `site`, `provider_to_site` |
| `gender_code`, `admissionsPolicy_code`, `boarders_code`, `nurseryProvision_code`, `officialSixthForm_code`, `specialClasses_code` | Resolve dictionary IDs by code; map the special-class flag. | `education_admissions_and_provision` |
| Further-education, section 41, religious character/ethos and diocese codes | Resolve included source dictionary codes to generated IDs. | `provider` |
| `StatutoryLowAge`, `StatutoryHighAge` | Validate the age range; retain invalid optional details for review. | `statutory_age_range` |
| `SchoolCapacity`, `NumberOfPupils`, `freeSchoolMeals`, `IndependentSchools.CensusDate` | Parse counts, validate optional measures and retain the recorded census date. | `capacity_and_pupil_measures` |
| `typeOfReservedProvision_code`, resourced/SEN capacity and roll counts | Map provision type; load the applicable detail rows. | `specialist_provision`, `resourced_provision`, `sen_unit_provision` |

Type and phase codes are **not copied straight into target IDs**. Their meaning is translated first. Source-owned reference IDs are generated when ADF imports the complete dictionaries; source codes are the lookup keys. The [small seed](../../../db/schema/gias2/002-reference-data.sql) contains only target-owned academy routes.

The [source SELECT](../../../ADF/gias2-readmodel/incremental/establishments-rowversion.sql) produces the staged fields; [05](../../../ADF/gias2-readmodel/migrations/05-establishment-snapshot.sql) writes target tables, wrapped by [06](../../../ADF/gias2-readmodel/migrations/06-apply-valid-establishment-snapshot.sql) for validation and rejection handling. Source labels/codes are also kept in staging for checks. `percentageOfPupilsReceivingFsm` is staged but has no percentage column in the primary tables.

## From GIAS2 to the app

Logical replication copies the selected tables. The [mapping view](../../../ADF/gias2-readmodel/migrations/09-gias2-read-model-projection.sql) joins them into one payload per URN; subscriber triggers update `core.establishment_aggregate` and `core.search_aggregate`. DfE number is derived from local authority and provider number; address lines 2 and 3 are combined for the app.

Pupil counts project from `capacity_and_pupil_measures.pupil_count` into `core.establishment_aggregate.number_of_pupils`. Provision lookup labels also populate the search filters. Religion/ethos, diocese, further-education type, section 41 and special classes now project from the primary. The Ofsted URL is a derived search link. Groups, governors, headteachers, named SEN memberships, inspection records and additional sites are not populated by this route. Missing app fields remain NULL. The [tactical route](../tactical/README.md) has its own [direct BAU-to-app SELECT](../../../ADF/tactical/queries/establishments-bau.sql); it bypasses these normalised mappings.

[How the load works](how-it-works.md) · [Database/schema creation](../../databases.md) · [ETL setup](databases.md)
