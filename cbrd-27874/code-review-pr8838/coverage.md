# Coverage: PR #8838 (CBRD-27874) at `43ad462780e7167754ea6423d7a667c81904727c`

Base and merge base: `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`.

| Path / invariant | Primary owner | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `heap_file.c` `heap_midxkey_get_oos_extra_size`: NULL/OOS equivalence, bounds, no undersized midxkey buffer | systems-storage (opus) | coordinator | Macro probe (replayed), bound model (replayed), source trace of `heap_midxkey_key_generate` → `heap_midxkey_get_value` → `heap_attrvalue_point_variable`, new unit test passed | Cleared | Optional: M-2 sanitizer or guard-page test |
| `heap_file.c` `bridge_heap_midxkey_get_oos_extra_size`: compile guard | systems-storage | coordinator | Inside `#if defined(CUBRID_UNIT_TEST_ENABLED)` (31177-31224). Build passed. | Cleared | None |
| `locator_sr.c` `locator_fixup_oos_oids_in_recdes`: bounds, OOS OID accounting, error contract | concurrency-recovery-ha (sonnet) | systems-storage | Source trace to `xlocator_repl_force` and `log_applier.c` flush-error handling. New unit test passed. | Cleared | Optional: M-1 4-byte-offset success test |
| Replica 4-byte offset VOT behaviour (base: assert_release/ER_FAILED; head: applies) | concurrency-recovery-ha | systems-storage | Source (level 2-3), with independent agreement | Improvement, untested | Optional: M-1 |
| Representation used for `location` | concurrency-recovery-ha | systems-storage | Source (level 2-3) | Cleared, not worse than the base | None |
| `unit_tests/oos/test_oos_server.cpp`: the new tests exercise the bounds | systems-storage | coordinator | Header/offset-size assumptions checked. `ctest -R ^test_oos_server$` passed (43 tests). | Passed. M-2 weakness noted. | Optional: M-2 |
| Concurrency (latches, shared state) | concurrency-recovery-ha | none | Private buffer, no new synchronisation | Not applicable | None |
| Recovery (WAL, undo/redo, vacuum) | concurrency-recovery-ha | none | No callers from recovery, undo, redo or vacuum (grep) | Not applicable | None |
| Performance | systems-storage | none | The same O(1) reads per attribute, now with one fewer table read in midxkey | No concern | None |
| Documented standards (GNU indent markers, C++ in `.c`) | coordinator | none | New C++-only syntax is confined to the test `.cpp`. The `heap_file.c` and `locator_sr.c` hunks are plain C. | Conforms | None |

**Shared challenge question:** "Can any well-formed or production-reachable
record be handled worse after this change: a false error, a wrong OOS count, or
an undersized midxkey buffer?"
- **systems-storage (opus):** no. The rejection set equals the base's
  out-of-bounds-read set.
- **concurrency-recovery-ha (sonnet):** no. 0 false rejects in 572,400 modelled
  cases, and the midxkey result is identical to the base.
