# Coverage: CUBRID/cubrid#8977 @ 748a332fd2ad and CUBRID/cubrid-testcases-private-ex#5484 @ 13641eaef581

| Path or invariant | Primary reviewer (model) | Invariant | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/object/work_space.c`, `work_space.h` | client (opus) | I1: the bit is 1 exactly when every change since the last clean came from a trigger. I5: build and link. | Source level 3 (SF1, SF6); CI debug and release build | pass; N3 hardening note | none |
| `src/object/trigger_manager.c` | client (opus) | I2: the trigger depth covers every trigger condition and action, and it is RAII | level 3 (SF2, SF3) | pass | none |
| `src/query/execute_statement.c`, `execute_statement.h`, `src/query/query_cl.c` | client (opus); cross-checked by server (sonnet) | I3: removing `cdc_Trigger_involved` leaves the server flag unchanged | level 3 | pass | none |
| `src/transaction/locator_cl.c` | client (opus) | I4: after a failed flush, the object keeps the bit that was sent | level 3 (SF4) | pass | none |
| `src/transaction/locator_sr.c` | server (sonnet) | S1: lifecycle of `thread_p->trigger_involved`. S2: the per-row bit. | level 3 | pass; the base leak is fixed; N4 nit | none |
| `src/transaction/flashback_cl.c` | server (sonnet) | S5: type encoding and byte layout | level 3 | pass; N1 and N2 nits | none |
| Recovery, vacuum, and HA consumers | server (sonnet) | S3, S4: no consumer reads the bit or the DML type | level 3 | not applicable (reason given in the report) | none |
| Storage and performance | coordinator | no page, I/O, or buffer change | diff inspection | not applicable | none |
| Shared Q1: a change reported with the wrong kind | client (opus) and server (sonnet), answered independently | no new wrong-kind path in either direction | level 3 from each reviewer; the two agree | pass; pre-existing items P-1 to P-6 | optional follow-up (CBRD-27956) |
| TC `cbrd_27922.{sh,c,answer}` | tc (sonnet) | follows the shell rulebook; detects the regression; deterministic | rules check (shell skipped), manual rulebook pass, CI PASS at the exact heads | pass; T1 to T5 are P3 | none blocking |
| Static analysis | coordinator | — | `cubrid-static-check` not runnable without configure | gap (requester's constraint) | optional |
| Runtime probe of O1 (debug assert on `REC_ASSIGN_ADDRESS`) | — | — | level 2 | unverified, low reachability | optional debug CS run |

**Missing second checks.** None for Q1. The TC review and the flashback encoding each had a single reviewer; the coordinator spot-checked the CDC `REC_ASSIGN_ADDRESS` branch.
