# Coverage: CUBRID/cubrid#8972 (CBRD-28571) @ eace3b777d9dfd91b2ffefdfc121841878eb6740

Merge base `03d0e4e6f7893c1220d8ccaaacffce7407a90522`. TC PR cubrid-testcases-private-ex#5479 @ `66b578f952935c5d3f48f9a183c6dee53dec86f5`.

| Path / invariant | Primary | Second | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| `page_buffer.c` `pgbuf_search_hash_chain`: lock state on each return; flag reset | Concurrency (opus) | Systems (sonnet), shared question | L3 source trace, both independent | OK | — |
| `pgbuf_fix_release` new early return; `OLD_PAGE_IF_IN_BUFFER`; claim path | Concurrency | Systems, Storage | L3 base vs head | OK | U-1 gdb injection (optional) |
| `pgbuf_claim_bcb_for_fix` `er_errid` check removed | Concurrency | Systems | L3, single caller | OK | — |
| `pgbuf_simple_fix` skip + FI hook | Concurrency | Systems | L3 + L5 (debug TC 3/3 OK, coordinator replay) | OK | — |
| `pgbuf_copy_to_area`, `pgbuf_copy_temp_page_to_area_and_discard` (propagate) and their consumers | Systems | Concurrency | L3 (`btree_sort.c:4946`, `external_sort.c:5891`) | OK | — |
| `pgbuf_copy_from_area` (`ENABLE_UNUSED_FUNCTION`) | Systems | Concurrency | L2, not built | OK (dead code) | — |
| `pgbuf_flush_page_and_neighbors_fb` skip; flush daemon consumers | Storage/perf | Concurrency | L3 | OK | U-3 (optional) |
| Ordered-fix release loops (2) skip; `er_status` consistency | Storage/perf | Concurrency | L3 (release-only reachability) | OK; M-1 comment nit; P-1 pre-existing | — |
| Error manager push/set/pop semantics, FATAL logging, thread-local context | Systems | Concurrency | L3 + L5 (TC assertion 1) | OK | — |
| errno for `er_set_with_oserror` after unlock | Systems | — | L3 | OK (pre-existing stale-errno text, noted in PR) | — |
| `pgbuf_fix (OLD_PAGE_IF_IN_BUFFER)` `er_errid` consumers | Systems | — | L2 (`bestspace.cpp:953`, `file_manager.c:4183`, `btree.c:37246`) | OK; M-4 doc | — |
| Hot-path cost / inlining | Storage/perf | — | L2 code-based; static-check complexity | OK | optional release A/B |
| `fault_injection.h` ID, `FI_INSERTED` semantics, release fold, SA include | Systems | Storage | L3 + debug build | OK | U-4 release build by CI only |
| Static analysis (cppcheck, clang-tidy, CPD, lizard) | Coordinator | — | `cubrid-static-check` exit 0, 0 new | OK | — |
| Build (debug_gcc) | Systems | Coordinator | build log; P-3 attributed to merge base | OK for all PR-touched code | — |
| TC `cbrd_28571.sh` rulebook | Storage/TC | Coordinator (rule text check) | rules-check PASS (shell not implemented) + manual | OK; M-2, M-3 | — |
| TC logic and base-failure trace | Storage/TC | Systems (executed) | L3 trace + L5 head pass | OK | U-2 base+hook NOK replay (optional) |
| cubrid-testcases#4750 emptiness | Storage/TC | — | grep of SQL/medium answers (checkout dated 2026-10-07) | OK | — |
| Recovery | n/a | — | no log/WAL/undo/redo change | n/a | — |
| HA | n/a | — | no log/replication/protocol change | n/a | — |

Shared challenge: concurrency (opus) and systems (sonnet) independently answered "yes" for all 8 call sites.
