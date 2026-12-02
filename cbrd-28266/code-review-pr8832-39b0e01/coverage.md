# Coverage — CUBRID/cubrid#8832 @ 39b0e012260c (merge base 743afa76c3e9)

| Path / invariant | Primary reviewer (model) | Evidence | Result | Remaining |
|---|---|---|---|---|
| `src/base/system_parameter.c` unpack bounds (prm_id, int list count), ownership on failure | Systems (sonnet) | L3 source | safe | — |
| `system_parameter.c` `prm_check_stored_range` vs `prm_check_range` parity | Systems (sonnet) + Compat (opus) — shared challenge A | L3 source; F1 L4 replay | parity except table-divergent `max_request_*` (F1) | author decision on F1 |
| `system_parameter.c` client parser guards (isfinite, int list ≤1023, `*s = save`) | Systems | L3 source; L4 via TC #4568 csql run | safe | — |
| `system_parameter.c` `prm_check_range` time-unit INT64 branch, INT_MIN guard | Systems | L3 source; L4 via TC #4568 Case 6 | safe | — |
| `system_parameter.h` declarations, SERVER/SA/CS compile variants | Systems; coordinator build | L4 build of cubrid/cubridsa/cubridcs | pass | — |
| `src/communication/network_interface_sr.cpp` handlers (reply codes, apply only on success, GET unpack failure) | Systems + Compat | L3 | safe | — |
| `src/executables/util_common.c` size/time overflow guards + non-sysprm callers | Systems | L4 standalone probe of verbatim production functions | safe | — |
| `src/transaction/log_manager.c` catalog read snapshot, release pairing, borrowed tran | Concurrency (opus) — shared challenge B | L3 source | safe | second independent seat missing (budget) |
| `src/transaction/log_tran_table.c`, `log_impl.h` DBA group check, NULL user | Concurrency | L3 | safe (fails closed) | — |
| `db_user` lock side-effect on SET path | Concurrency candidate → coordinator | L4 replay head vs base | pre-existing, not introduced | — |
| Producers: csql, SQL SET, SET NAMES/TZ/TRACE, CAS, HA applier, utilities, reconnect, PL | Compat (opus) | L2-3 | none newly refused (except F1 for DBA explicit values) | MULTI_CONN sub-client not traced |
| Mixed-version compatibility | Compat | L2 | safe | — |
| `unit_tests/system_parameter/*`, `unit_tests/CMakeLists.txt` | Systems; coordinator run | L4 (8 cases / 44 assertions with workaround) | pass; template compile issue on glibc 2.34 (F3); AGENTS.md table (F2) | — |
| Storage/performance | n/a | no page/IO change; one extra catalog read per non-DBA server-param SET | not applicable | — |
| Recovery / WAL | n/a | no log record, redo/undo or page change | not applicable | — |
| HA | Compat | SET not replicated; applier runs as DBA | safe | no HA runtime run |

Shared challenge A ("can a legitimate request be newly refused?"): Systems (sonnet) and Compat (opus) investigated independently; both found the `max_request_*` table divergence; replay confirmed (F1).
Shared challenge B (catalog snapshot side-effects): Concurrency (opus) only — independent second seat not funded; covered partly by coordinator lock replay.
