# Review coverage: CUBRID/cubrid#9456

Head `7e5b34542b186a398190e110d7542058acf97dae`, base and merge base `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb`. The report is [code-review.md](code-review.md).

| Path or question | Reviewer | What was checked | Evidence | Result |
| --- | --- | --- | --- | --- |
| `src/query/vacuum.c`, `xvacuum` | Engine (Opus) | Restore on every exit, kept and saved blocks, error after cleanup | Source, 15 injection cases on the PR | No defect |
| `src/query/vacuum.c`, `vacuum_process_log_block` | Engine (Opus) | Record check, partial block, OOS deferral | Source; record and partial-block injections. OOS deferral from source only | No defect |
| Crash after an interrupted `VACUUM` | Engine (Opus) | Restart, remaining blocks, `checkdb` | SIGKILL before shutdown, then `vacuumdb -S` and `checkdb -S` | No defect |
| Callers: csql, `vacuumdb`, boot, server | Boundary (Sonnet) | Error path, autocommit on and off | Source; csql runs in both modes | No defect |
| `unit_tests/oos/test_vacuum_sa_interrupt.cpp` | Boundary (Sonnet) | Bug path, determinism, debug assertions, gaps | Runs on the PR, the old library and three mutants | Suggestion S-2 |
| `unit_tests/oos/CMakeLists.txt` | Boundary (Sonnet) | Registration, timeout, isolated database, cleanup | Source, `ctest` runs | No defect |
| PR description | Boundary (Sonnet) | Claims against the code | Injection cases | Suggestion S-1 |
| Shared question: who takes an interrupt that arrives after the last check? | Both, independently | Commit, next statement, comparison with the base | Source; late injections on both libraries | Same answer from both, not a defect |
| HA and replication | Boundary (Sonnet) | Whether the change can reach them | Source: stand-alone builds only | Not applicable |
| `tc/pr-9456` in both testcase repositories | Coordinator | Rulebook check | Both branches are empty | Nothing to review |
