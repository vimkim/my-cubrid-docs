# Coverage: CUBRID/cubrid#8369 round 2 at e6775d8697

| Path / invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| PR patch identity against round 1 | coordinator | The `+`/`-` lines of the `a76b0c0f68..1c88c9da61` patch match those of `7c02f03bcb..e6775d8697` except one added line ([evidence/patch-delta.txt](evidence/patch-delta.txt)) | Delta is one line | none |
| New `assert (elo_p != NULL)` in `heap_attrvalue_copy_lob` | coordinator | Source: both callers return early on a NULL ELO before the call, so the assert cannot fire on current paths. In release builds `assert` compiles to nothing. | Correct; no behavior change | none |
| Develop merge `6f5d2a175a` effect on the helper and its callees | coordinator | `git diff --quiet 1c88c9da61 6f5d2a175a -- src/storage/heap_file.c src/storage/heap_file.h src/compat/db_elo.c src/object/elo.c` passes. No touched line mentions the helper's callees. | Not affected | none |
| Equivalence, error paths, double-copy guard, LOB lifecycle, concurrency, WAL/HA | round-1 reviewers (opus, sonnet) | Round-1 report. The underlying code is unchanged apart from the assert. | Carried over | none |
| Compile, server and SA targets | coordinator | `ninja .../cubrid.dir/.../heap_file.c.o .../cubridsa.dir/.../heap_file.c.o`, exit 0. The 2 warnings in the log are bison grammar conflicts, none from `heap_file.c`. | Clean | none |
| Static analysis | coordinator | `cubrid-static-check`: 0 new findings | Clean | none |
| Linked TC PRs (testcases#3991, private-ex#4700) | coordinator | 0 changed files; checker PASS on both | No TC change needed | none |
| Runtime OOS ctest | — | Not run, same environment limit as round 1 | Not run | optional |
