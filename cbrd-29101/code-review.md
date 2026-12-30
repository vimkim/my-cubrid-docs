# Code review: CUBRID/cubrid#9535 (CBRD-29101)

**Goal of the review:** decide whether PR [#9535](https://github.com/CUBRID/cubrid/pull/9535), "Stop loaddb -S without longjmp over the C++ parser", is correct and safe to approve.

**Result:** no defect introduced by the PR was found. The base and the PR gave the same output, exit code and rows in 205 load runs and in four interrupt modes. The PR removes the parser leak.

- **Verdict:** `no-confirmed-findings` (P0 0, P1 0, P2 0, P3 0)
- **Follow-up review required:** no. Two optional notes are listed below.

## Snapshot

| Item | Value |
| --- | --- |
| Base branch at review | `develop`, `429bbcdc595930d94bf61b7fc33eb8c0d276365b` |
| Merge base | `746253cf29ce9867247c8796c132b577c72db087` |
| Head | `af895b799ff7f60a2595b11f25f89daab88170a0` |
| Comparison | `git diff 746253cf29ce9867247c8796c132b577c72db087 af895b799ff7f60a2595b11f25f89daab88170a0` (4 files, +103/-40) |
| Patch SHA-256 | `d4c692354d8c7535de82cb4ea13a3657551ee1e71fff64f6333c1ea7d9426772` |
| Specification | [CBRD-29101](https://jira.cubrid.org/browse/CBRD-29101) and the PR description |
| Date | 2026-12-30 (Asia/Seoul) |

## What changes

A standalone load (`cubrid loaddb -S`) reads the object file twice: a syntax check, then the load. When the load refused a row or got a Ctrl-C, the loader called `longjmp ()` over the C++ parser. The parser's destructor did not run.

Now `ldr_abort ()` and `check_commit ()` mark the driver as stopped and return. The grammar tests the mark after each row and each `%class` line, and leaves the parse with `YYABORT`. The risk of this design is the code that now runs between the stop and `YYABORT`, because the base never ran it. The review concentrated on that code.

## Runtime comparison

**Setup.** Debug builds (GCC, `debug_gcc` preset) of the merge base and of the head, each with its own installation and scratch databases. The symbols in `libcubridsa.so` confirmed that each installation had the intended code.

| Check | Runs | Result |
| --- | --- | --- |
| Stop paths: 41 object files, each with no option, `-c 1`, `-l`, `-v`, and `-l -c 1 --no-logging` | 205 on each build | output, exit code and rows are the same. The head ended 170 runs with exit code 3 and 35 with 0. No run crashed. |
| Ctrl-C, exact: gdb raises the interrupt flag at the third row. Abort and `--no-logging` commit, each with and without `-c 2` | 4 on each build | same messages, exit code 3 and rows (0, 2, 3 and 3 rows) |
| Ctrl-C, real `SIGINT` during a load of 400,000 rows, same four modes with `-c 1000` | 4 on the head | the reported count is the durable count each time (0, 1000, 1001, 2001) |
| Binary object file (`unloaddb --data-format=1`): duplicate key, missing column, damaged row, damaged `%format` line, good file | 16 on each build | same output, exit code and rows |
| valgrind on stops that free the loader context in the middle of a row, and on stops at a `%class` line | 10 on the head, 3 on the base | no invalid read, write or free on either build |
| Parser stack leak in those valgrind runs | same | base: 9,600 bytes lost in each run. Head: not lost. A `%constructor` line leaks a separate 16-byte record on both builds. |

The 41 files cover: wrong type, too few and too many values, duplicate key found in the middle and at the end of the file, missing class and attribute, NOT NULL, nested set, wrong set element, unknown class in a reference (as a value, in a set, in a class attribute, as a constructor argument, and followed by more references), class attributes, constructor lines, `-t`, and `--error-control-file`. Ten files used a control file: two ignored one error code, and eight ignored every error code. The last group checks that the error filter cannot hide a stop.

**Limits.** valgrind also reported uses of uninitialised values. They are in engine heap code (`heap_init_get_context ()`), and the base reports them too. valgrind does not see errors inside memory that the workspace allocator manages itself.

## Safety facts

Evidence levels: 3 = complete path argument, 5 = seen in the running utility. Lines are at the head, in `src/loaddb/load_sa_loader.cpp` unless a file is named.

| Fact | Evidence | Level |
| --- | --- | --- |
| No caller uses the descriptors that `ldr_internal_error ()` freed. The three functions that call it in the middle of a row now return `ER_FAILED`, and `CHECK_ERR` leaves before it asks the error filter. | `:136`, `:5190`, `:5262`, `:6748`; valgrind | 5 |
| The rest of a stopped row is ignored. `ldr_abort ()` makes the context invalid, and every value, attribute and reference action tests that first. | `:7849`, `RETURN_IF_NOT_VALID` | 5 |
| Nothing is written, committed or rolled back after a stop. `finish_line ()` returns first, and a second `ldr_abort ()` returns at once. A Ctrl-C with `--no-logging` therefore keeps its commit. | `:1247`, `:7836`; interrupt runs | 5 |
| The attribute loops do not follow a class that the rollback may have freed. | `:7058`, `:7978` | 3 |
| Every grammar action that can stop is followed by the test. A stop in the last action, at the end of the file, needs no `YYABORT`, because `ldr_sa_load ()` tests the mark. | `load_grammar.yy:253-262, 297-309, 342-371`; duplicate key at the end of the file | 5 |
| The syntax check still goes on after a refused row. The handler that enables the stop is registered only for the load. | `:7609`, `:7844`; runs without `-l` | 5 |
| The server is not affected. Only the standalone loader calls `stop ()`. | callers of `stop ()`; `test_shell` in CI covers `loaddb -C` | 3 |
| The cost for each good row is two reads of a flag. | grammar and `finish_line ()` | 3, not measured |

**Newer `develop`.** Three later commits change loaddb files (#9519, #9330, #9536). The merge has no conflict. Those commits add no new call of `ldr_abort ()` or `longjmp ()`, so they add no stop that this PR would miss. The merged tree was not built.

## Optional notes (not blocking)

1. **N1: leftovers of the old design.** `src/loaddb/load_db.c:555` still explains `volatile bool interrupted` with "clobbered by longjump". The `volatile` on `is_emptyfile` (`load_sa_loader.cpp:7500`) has the same origin. With `setjmp ()` gone, neither is needed.
2. **N2: wrong message for an unknown class in a reference (existed before the PR).** Message 38 takes three values: class, attribute, owner class. `ldr_invalid_class_error ()` (`load_sa_loader.cpp:2380`) passes only two. For `@nosuch` in column `o` of `dba.r`, both builds print `No class named o referenced by attribute dba.r of (null)`. The third value is read from an argument that was not passed, which is undefined behavior. This suits a separate issue.

## Coverage

| Paths | Reviewer | Checked | Result |
| --- | --- | --- | --- |
| `load_sa_loader.cpp` | both | every caller of `ldr_abort ()`, `ldr_internal_error ()` and `check_commit ()`, error macros, counters, commit and rollback, shutdown | complete |
| `load_grammar.yy` | Systems; stop order by both | bison `YYABORT`, ownership of semantic values, look-ahead, server use | complete |
| `load_driver.cpp`, `load_driver.hpp` | Systems | lifetime of the mark and of the driver | complete |
| HA and replication | not applicable | a standalone utility; no log record, replication item or protocol changes | - |

Both reviewers answered one shared question independently: after the loader returns instead of jumping, can any code before `YYABORT` touch freed memory, or load, count, report, commit or roll back anything that the base did not? Both answered no.

**Other checks**

| Check | Result |
| --- | --- |
| Debug build of the head and of the merge base | passed |
| `cubrid-static-check` on the two commits | 0 new cppcheck, clang-tidy or duplication findings |
| CI at the head | everything passed except `test_shell`. Its three failures are not related to this PR: `cbrd_28971` (known flaky, CBRD-29318), `cbrd_27217` (2 failures in 1370 runs), and `41_loaddb_compat_pkg_routine_name`. The last one loads only a schema file, which this PR does not touch, and it also fails on other PRs, for example the submodule update #9397. |

**Not covered:** Windows, a release build at runtime, a merged build with the newest `develop`, and a constructor method that runs and returns something other than an object. The constructor runs here failed because the method library did not exist. With every error code ignored, that failure reaches the same `ldr_internal_error ()` call in `construct_instance ()`.

## Review process

Two specialist agents reviewed the change (Opus for systems, Sonnet for transactions, recovery and storage). The five usual roles were combined because the diff is small and has one main invariant. The coordinator ran all builds and runtime checks. The budget was bounded by scope. No hard cap was enforced. The agents reported about 273,000 and 249,000 tokens; coordinator usage was not measured. Neither reviewer proposed a defect introduced by the PR.
