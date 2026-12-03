# Upstream mapping

`establishment-from-bau.sql` is copied from `models/schema/establishment/transforms/establishment-from-bau.sql` in [education-provider-registry-docs](https://github.com/DFE-Digital/education-provider-registry-docs).

Verified against upstream commit [`b4e8e48b9ccec695b013269d7b459a3b93cf0d5c`](https://github.com/DFE-Digital/education-provider-registry-docs/blob/b4e8e48b9ccec695b013269d7b459a3b93cf0d5c/models/schema/establishment/transforms/establishment-from-bau.sql) (8 October 2026). The local copy adds a one-line purpose comment.

Keep it for comparison. The runtime uses the adapted SELECT in `../incremental/establishments-rowversion.sql`, embedded in `BauToGias2_IncrementalWorker`.

The upstream MIT licence is included here. The loader uses BAU directly and needs this target reference seed: [db/schema/gias2/002-reference-data.sql](../../../db/schema/gias2/002-reference-data.sql).
