# ADF in two minutes

Azure Data Factory (ADF) runs a sequence of steps to move data between systems.

## The pieces

| Piece | What it does |
| --- | --- |
| Pipeline | The job: steps, order and settings. |
| Activity | One step: copy data, run SQL or check a result. |
| Dataset | Describes the data, usually a table. |
| Linked service | Holds the connection and authentication settings. |
| Integration runtime | The worker that reaches the systems and executes the work. |

```text
Pipeline
  └─ Copy activity
       ├─ Source dataset → linked service → BAU
       └─ Sink dataset   → linked service → PostgreSQL
            ↑
       Integration runtime moves the data
```

A Script activity uses a linked service directly to run SQL. A Lookup reads a result, such as the next change window. Success/failure links decide which activity runs next.

## Our two routes

```text
Tactical
BAU → Copy → staging → apply SQL → app read model

Full E2E
BAU → Copy → staging → apply SQL → GIAS2
                                    ↓ logical replication
                              subscriber tables
                                    ↓ projection triggers
                              app read model
```

**Where the work happens:**

- **BAU:** the source SELECT applies the mapping rules without writing to BAU.
- **ADF:** coordinates Copy, apply and validation. Parameters supply targets and run settings; Monitor shows runs and activity errors.
- **PostgreSQL:** apply SQL validates records and inserts or updates them. Replication and projection triggers run inside PostgreSQL.

Our Copy and PostgreSQL activities use the **VM runtime**. BAU Lookups use the **managed Azure runtime**. The databases stay in Azure; the VM provides network access.

[Run it: pipeline cheat sheet](cheat-sheet.md) · [Connections](connections.md)
