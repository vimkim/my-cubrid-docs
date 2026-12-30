# Code review: CUBRID/cubrid#9539 (CBRD-29139)

**Goal of the review:** decide whether PR [#9539](https://github.com/CUBRID/cubrid/pull/9539), "Keep macros with standard library names out of the headers that follow them", is correct and safe to approve. The PR moves macros such as `malloc`, `free`, `ratio` and `strlen` so that they no longer change headers included after them.

**Result:** no defect was found. The preprocessed code of all 354 server compile units was compared between the base and the head, with debug and with release-style defines. No block is allocated with tracking and freed without it, or the reverse. The memory monitor loses only the two places that the PR names.

- **Verdict:** `no-confirmed-findings` (P0 0, P1 0, P2 0, P3 0)
- **Follow-up review required:** no. One optional note about a CI check is listed below.

## Snapshot

| Item | Value |
| --- | --- |
| Base branch at review and merge base | `develop`, `391590645966b2aec335514c301c7fc8b7799692` |
| Head | `caf7e4dd84603c7dc56a394e4ed66cdd81918df9` |
| Comparison | `git diff 391590645966b2aec335514c301c7fc8b7799692 caf7e4dd84603c7dc56a394e4ed66cdd81918df9` (24 files, +136/-103) |
| Patch SHA-256 | `a5acd205d97b18d6873a23f8625d7f51debc25a6c94596cebf69bb230eebd73f` |
| Specification | [CBRD-29139](https://jira.cubrid.org/browse/CBRD-29139) and the PR description |
| Date | 2026-12-30 (Asia/Seoul) |

## What could go wrong

The memory monitor adds a small record to each block that `cub_alloc ()` returns, and `cub_free ()` subtracts the block from the total. At the base, any server file that included `memory_alloc.h` got the `malloc` and `free` macros. At the head only `memory_wrapper.hpp` defines them. A file without that header now calls the C library without any message from the compiler.

The two directions do not have the same effect. A probe against the built `libcubrid.so` measured both:

| Allocated by | Freed by | Effect on the monitor |
| --- | --- | --- |
| `malloc` (5,000 sizes, 0 to 4,999 bytes) | `cub_free` | none: the magic number does not match, so the block is ignored |
| `cub_alloc` | `free` | the total stays too high for the life of the server |

The review therefore looked for the second case in every server compile unit.

## Comparison of the preprocessed code

Each file was preprocessed with its real compile command, once with the base sources and once with the head sources, and the texts were compared without white space and line numbers. The set was all 354 server compile units, plus the changed files in the SA and CS libraries: 389 in total. None failed. A second pass used `-O2 -DNDEBUG` and gave the same list for the allocation functions.

| Difference between base and head | Files | Effect |
| --- | --- | --- |
| None | 346 of 389 | - |
| `std::_Jv_ratio` is `std::ratio` again | the 8 objects named in the issue | intended |
| `XXH_malloc` and `XXH_free` use the C library | `load_common.cpp` | both sides changed together, and nothing calls them: the file uses only `XXH32 ()` |
| `~trace_context ()` is no longer inline | the 5 files that include `px_query_job.hpp` | the `calloc` and the `free` are now in one file, and both are tracked |
| All allocations use the C library | `unittests_snapshot.c` | test program, named in the PR |
| Fewer `(int)` casts around `strlen` in inline functions of headers | `db_macro.c`, and `authenticate.c` in SA mode | same values. In `dbtype_function.i:1956` the argument is now `size_t`, which is what its message format `%zu` expects |
| Declarations of `mprec.h` are gone | `object_domain.c`, `object_domain_convert.cpp` | unused there |
| Only the macro definitions or unused inline functions moved | the other files | none |

`dtoa.c` and `mprec.c` have no difference in their own code, so every short name still has its `_Jv_` name. `nm` shows no unprefixed symbol in either object. The lexer was compared as generated from the head; its `yyalloc`, `yyrealloc` and `yyfree` expand to the `cub_*` functions.

## Runtime check

Debug build of the head (`debug_gcc` preset) with its own installation and database, and `enable_memory_monitoring=yes`.

| Check | Result |
| --- | --- |
| `cubrid loaddb -C`, 200,000 rows | loaded. The lexer's blocks are in the monitor and are freed. |
| 16 runs of a traced `UNION ALL` of three grouped subqueries | the trace shows two parallel workers. The block of `px_query_task.cpp:269`, which the moved destructor frees, is in the monitor and is back at 0 bytes. |
| Server log and core files | no assertion, no core |

The monitor shows the lexer as `xer.cpp:3007`. It removes a fixed number of characters from each path, and the generated file is not under `src/`. The base does the same.

## Safety facts

Evidence levels: 3 = complete path argument, 4 = executed probe on the real code, 5 = seen in the running server.

| Fact | Evidence | Level |
| --- | --- | --- |
| Every server file that allocates still gets the macros. The files without the header do not call these functions, or are the monitor itself, or are test programs. | comparison above | 4 |
| Allocation macros used from headers, such as `free_and_init`, still expand to `cub_free`, because they expand in the source file after its last include. | comparison above | 4 |
| `db_make_method_error ()` in `dbtype_function.i` cannot mix the two families. | the block is under `#if !defined(SERVER_MODE)` | 4 |
| The lifetime of `trace_context` did not change. | it is still a member of `query_executor`; runtime check | 5 |
| The `pthread_mutex` macros removed from `perf_monitor.c` were not used. | no difference in its code in SA or CS mode | 4 |
| The new CI step passes on the head and finds the old problems. | on the base it reports all six files that the PR reordered, and `perf_monitor.c` | 4 |

## Optional note (not blocking)

**N1: the CI check for the last include does not see the three files that this PR adds the header to.** The PR moves the `malloc` macros to `memory_wrapper.hpp` because "the CI already checks that this header is the last include". The gap in that check is older than the PR, and no file breaks the rule at the head.

| File | Why the check skips it |
| --- | --- |
| `heartbeat.c` | `check.yml:270` needs the file name at the end of a line in `cubrid/CMakeLists.txt`. Line 658 has a `)` after it. |
| `server.c` | it is not listed in `cubrid/CMakeLists.txt` |
| `load_lexer.l` | the check reads only `.c` and `.cpp` files |

The check was run on copies with `#include <list>` added after the header. It passed `heartbeat.c` and `server.c`, did not look at `load_lexer.l`, and failed `perf_monitor.c`, which was the control. `tcp.c`, `vacuum.c`, `variable_string.c`, `es_owfs.c`, `log_commit_batch.cpp` and `cubrid_getopt_long.c` are skipped too.

This matters a little more after the PR. If one of these files loses the header, its allocations silently leave the memory monitor. A simple fix is to let the new CI step, which reads every source file, also report an `#include` after `memory_wrapper.hpp`, except `strict_warnings_on.hpp` and `strict_warnings_off.hpp`. That would catch a wrong order, but not a missing header.

## Coverage

| Paths | Reviewer | Checked | Result |
| --- | --- | --- | --- |
| `memory_cwrapper.h`, `memory_wrapper.hpp`, `memory_wrapper.cpp`, `memory_alloc.h`, `heartbeat.c`, `server.c`, `load_lexer.l`, `px_query_job.hpp`, `px_query_task.cpp`, `unittests_area.c` | Systems; coordinator | allocation pairs, include order, lifetime, linking | complete |
| `check.yml`, both `AGENTS.md`, `mprec.*`, `dtoa.c`, `perf_monitor.c`, `db_macro.c`, `authenticate.c`, `object_domain*.c*`, `schema_manager.c`, `parse_dbi.c`, `boot_cl.c` | Build; coordinator | renames, `strlen` types, CI step, comments | complete |
| Mixed allocation families (shared question) | both reviewers, independently, and the coordinator | see above | all three found no mixed pair |
| Concurrency, storage, recovery, HA | not applicable | no lock, page, log record or protocol changes | - |

**Checks that ran:** `cubrid-static-check` (cppcheck, clang-tidy, duplicate code, complexity: nothing new), a full debug build, the CI step on head and base, the comparisons and the runtime check above.

**CI at the head.** Builds, `memory-monitor-check`, `test_medium`, `test_sql` and `test_sql_by_cci` pass. `test_shell` fails in one test, `cbrd_28403.sh`. The develop test history lists it as flaky: it failed for 33 different PRs in 14 days.

**Limits.** The base was not built or run; it was compared as preprocessed text. The release configuration was compared as text and was not run. Windows and AddressSanitizer builds were not checked. Heartbeat registration, which needs an HA setup, was not run.

**Budget.** Bounded mode with no hard cap: two reviewers (Opus, Sonnet) with a target of about 10 minutes each, and the coordinator (Opus). No retries of a reviewer.
