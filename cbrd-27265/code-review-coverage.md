# Coverage: CUBRID/cubrid#9650 at d290f8ad1f13aa6055dec367c585130456bb5610

Evidence levels: 2 = source location, 3 = complete path argument, 4 = executed probe, 5 = reproduced in a running database or utility.

| Path or invariant | Reviewer (model) | Invariant checked | Evidence (level) | Result | Remaining action |
|---|---|---|---|---|---|
| `page_buffer.c` guard macro, copy buffer | engine (opus) | guard lies inside every allocation and off the watermark | source (3), debug unit test (4) | correct; F4 for a changed page size | optional fix |
| `page_buffer.c` `pgbuf_unfix ()`, unlogged-page branch | engine (opus), coordinator | page LSA and `oldest_unflush_lsa` stay valid for checkpoints | live server with control (5) | F1 | optional fix |
| `page_buffer.c` `pgbuf_unfix ()`, mutex around the dump | engine (opus), coordinator | no self-deadlock, no stale state | source (3), live server (5) | correct | none |
| `page_buffer.c` `pgbuf_unfix ()`, unchanged invalidate and scramble code | engine (opus), coordinator | page can be invalidated after unfix | gdb backtrace with control (5) | F2; scramble race unverified | separate issue |
| `page_buffer.c` `pgbuf_dump_if_any_fixed ()`, `pgbuf_dump ()`, `pgbuf_unfix_all ()` | engine (opus), coordinator | safe on a partial pool; correct fields and formats | compile matrix (4), gdb fault injection (5) | F3, F5 | optional fix |
| `page_buffer.c` `const` latch accessors | engine (opus), coordinator | same atomic load | object comparison (4) | no code change | none |
| `page_buffer.c` `pgbuf_rv_dealloc_undo_compensate ()` | recovery (sonnet) | VPID valid in redo; page effects unchanged | source (3), unit test and mutant (4) | correct | none |
| `page_buffer.c`, `page_buffer.h` unit-test helper | both | absent from normal builds | CMake source (2), object comparison (4) | correct | none |
| `unit_tests/page_buffer/*` | recovery (sonnet), coordinator | fails without the fix, for the stated reason | two mutants (4) | F6, F7 | optional fix |
| `unit_tests/CMakeLists.txt`, `unit_tests/AGENTS.md` | recovery (sonnet), coordinator | option builds alone; table matches | `-DUNIT_TEST_PAGE_BUFFER=ON` build and `ctest` (4) | consistent | none |
| HA | recovery (sonnet) | log and replication contracts unchanged | source (3) | not affected | none |
| Shared question: can a normal build change? | engine (opus) and recovery (sonnet), independently | only the TDE debug log may differ | source (3) from both, object comparison (4) | both: no, except that log line | none |
| TC PRs (cubrid-testcases#5588, private-ex#6388) | coordinator | rulebook | `cubrid-tc-rules-check` PASS (4) | 0 changed files | none |

Not covered: a whole-engine `CUBRID_DEBUG` build, a full Release engine build, live crash recovery of the compensation record, SQL, medium and shell suites, Clang builds.
