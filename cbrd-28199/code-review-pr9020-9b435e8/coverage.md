# Coverage — CUBRID/cubrid#9020 at 9b435e8933 and cubrid-testcases-private-ex#5543 at 7109d164d0

| Path / invariant | Primary owner | Second owner | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/base/perf_monitor.h` `perfmon_tran_slot` (definition, mode guards, C/C++ compile) | engine-systems (opus) | engine-recovery (sonnet) | Source (level 3); `nm`/`objdump` of the head debug sa, server, and cs objects (level 4); CI release build passed | Correct: identity outside SA, `>0 → 1` in SA | none (nit: comment wording E-N1) |
| `perf_monitor.h` 6 inline stat accessors (1056, 1103, 1197, 1306, 1406, 1462) | engine-systems | engine-recovery | Site table and bounds argument f(x) ≤ x (level 3); TC replay (level 5) | All mapped; no new out-of-range index | none |
| `perf_monitor.c` 5 sites (988, 1008, 3359, 3393, 3552) | engine-systems | engine-recovery | Same as above; TC case3 and probe step 7 exercise `start_watch`/`stop_watch` (level 5) | Mapped | none |
| `boot_sr.c:3633` `xboot_unregister_client` memset | engine-recovery | engine-systems | `LOG_SET_CURRENT_TRAN_INDEX` precedes it; `NULL_TRAN_INDEX` guard; `perfmon_finalize` runs right after (level 3); TC cases 2-4 and `checkdb -S` exit with rc 0 (level 5) | Correct row; nothing needed is erased | none |
| Shared Q1: no raw per-transaction index ≥ `n_trans` remains; the SA row-1 mapping is safe | engine-systems and engine-recovery, answered independently | — | Both found exactly 12 wrapped sites and no other per-transaction perfmon array access (level 3) | Agreed: safe in SA; server mode unchanged | none |
| SA boot order, recovery, in-doubt index allocation | engine-recovery | engine-systems | `perfmon_initialize` comes before recovery; `n_watchers == 0` during recovery; allocation skips slot 0 (level 3); case5 and probe show one `(2PC1)` kept (level 5) | Not affected | none |
| SA 2PC `ATTACH` with a watch on | engine-recovery | engine-systems | Source path `log_2pc_attach_client` (level 3) | Improved (balanced start/stop) | optional TC case (E-N2) |
| SA threading and row-1 sharing | engine-systems | engine-recovery | SA has no worker pools; global `log_Tran_index` (level 3) | No new concurrency | none |
| Storage and performance | engine-systems | — | One `test`+`cmov` on paths already gated (source argument; not measured) | Negligible | none |
| HA, log, on-disk, protocol | engine-recovery | — | No log/protocol use of `pstat_Global` in SA; copylogdb and applylogdb are CS-only (level 2-3) | Not applicable | none |
| SERVER_MODE pstat sizing vs trantable expansion during recovery (OLD-1) | engine-systems | engine-recovery (noted) | Source only (level 2-3) | Pre-existing, not this PR | optional separate ticket |
| TC `cbrd_28199.sh` (bug path, determinism, cleanup, flakiness, placement) | tc (sonnet) | coordinator replay | Hand review against `shell/rules/`; CTP helper semantics; head debug replay OK 5/5; CI optdebug PASS | No P1 or P2; P3 items T-F1, T-F2, T-F3 | optional hardening and PR title/body before merge |
| TC `XaProbe.java` | tc | coordinator replay | Compiled with javac in scratch; replay ran it | Works; unused code (nit) | optional |
| TC fails on base without the fix | tc (source) | — | Author's base runs (debug rc 134, release rc 139); the path analysis reaches `perfmon_start_watch`/`stop_watch`/memset (level 3) | Supported by author evidence | not replayed by coordinator (no base build) |
| `checkdb -S` on an in-doubt DB | coordinator probe | — | Probe step 6 rc 0 (level 5) | OK | none |

Not-applicable domains: none were dropped. HA was assessed and found not applicable, for the code-based reasons above.
Missing independent checks: no base-build replay, no release/optdebug local run, and the `ATTACH` path was not executed.
