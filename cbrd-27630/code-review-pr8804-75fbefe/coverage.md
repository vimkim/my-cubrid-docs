# Coverage — CUBRID/cubrid#8804 at 75fbefec84c2 (merge base 8a9da4defad6)

| Path / invariant | Primary owner | Second owner | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| `page_buffer.c` `pgbuf_simple_fix`: mutex accounting on each exit | Concurrency (opus) | Coordinator | L3 source; read of `pgbuf_search_hash_chain` 8243-8359 | holds; same as base need_fix=false | none |
| `page_buffer.c` `pgbuf_simple_fix`: direct-victim NULL | Concurrency | Callers (sonnet) | L3 | safe; victim is clean and unfixed, check is under the BCB mutex | none |
| `page_buffer.c` `pgbuf_claim_bcb_for_fix` / `pgbuf_fix` `already_locked` removal | Concurrency | Callers | L3, base grep | behavior unchanged | none |
| Page-lock lifetime (`pgbuf_lock_page`/`pgbuf_unlock_page`) | Concurrency | — | L3, feasible base schedule | new body takes no page lock; base defect real but unreachable | none |
| Unlatched fcnt++ visibility (half-loaded or victimized BCB) | Concurrency | — | L3 | nothing introduced | none |
| `file_manager.c:4023` `file_sector_map_dealloc_temp`, `:4253` `file_destroy`, and their callers (destroy, tempcache put, temp truncate) | Callers | Concurrency | L3 | need what they get; NULL is safe | none |
| `page_buffer.h` comment, `buffer-io-durability.md` | Callers | Coordinator | L2-3 | N1, N2 wording nits | optional author fix |
| Statistics / ioreads TODO removal | Callers | — | L3 | correct | none |
| Compile variants (SERVER/SA, release/debug, unit_tests) | Callers | Coordinator | L4 builds | pass | none |
| Recovery | n/a | — | temp volume, no WAL | not applicable | — |
| HA | n/a | — | temp volume, not replicated | not applicable | — |

**Shared challenge** (both seats, independent): "Does every caller still get what it needs now that `pgbuf_simple_fix` is lookup-only, and can a NULL return leave a harmful buffered page?"
- Concurrency (opus): yes, every caller still gets what it needs. A NULL return leaves no harmful page, and the behavior is identical to base.
- Callers (sonnet): yes. The same conclusion, reached through the direct-victim clean/unfixed asserts and the NEW_PAGE re-fix.
- The two seats agreed; neither reproduced at runtime.

**Coverage limits:**
- clang-tidy did not run on the changed files.
- No runtime replay by the coordinator.
