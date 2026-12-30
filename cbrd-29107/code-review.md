# Code review: CUBRID/cubrid#9538 (CBRD-29107)

**Goal of the review:** decide whether PR [#9538](https://github.com/CUBRID/cubrid/pull/9538), "Remove or check four links that depend on the C/C++ linkage rules", is correct and safe to approve.

**Result:** no defect was found. For each of the four items, the dependency is gone, or breaking it on purpose now fails the build or the new unit test.

- **Verdict:** `no-confirmed-findings` (P0 0, P1 0, P2 0, P3 0)
- **Follow-up review required:** no. The PR has a merge conflict with `develop`, which the author must resolve before the merge. See [Merge conflict](#merge-conflict-with-develop).

## Snapshot

| Item | Value |
| --- | --- |
| Base | `429bbcdc595930d94bf61b7fc33eb8c0d276365b` |
| Head | `a0654018db710cda5d98cbf5c63697cfb37fe262` |
| Merge base | `746253cf29ce9867247c8796c132b577c72db087` |
| Comparison | `git diff 746253cf29ce9867247c8796c132b577c72db087 a0654018db710cda5d98cbf5c63697cfb37fe262` (12 files, +188/-18) |
| Patch SHA-256 | `b57471ebd666df83568f45b0bfd110f1afce91fdc1f1fb5a6406efc58ad66f19` |
| Trial merge | head + `develop` at `c0ae457cf0dc63f04acfec386c10f491e82ec4af`, conflict resolved by the reviewer, not committed |
| Specification | Acceptance criteria of [CBRD-29107](https://jira.cubrid.org/browse/CBRD-29107) and the PR description |
| Toolchain | GCC 11.5.0, GNU ld 2.47, CMake 3.26.5, Rocky Linux 9.6 |
| Date | 2026-12-30 (Asia/Seoul) |

## Each item, broken on purpose

| Item | Before the PR | With the PR | Check |
| --- | --- | --- | --- |
| 1. [`chartype.h`](https://github.com/CUBRID/cubrid/blob/a0654018db710cda5d98cbf5c63697cfb37fe262/src/base/chartype.h#L61) inline functions | `csql_grammar.c.o` and `csql_lexer.c.o` have `U char_isspace` in a debug build | Both have a local `t char_isspace` in `cubridsa`, `cubridcs` and `cubridcs_mc` | `nm` on the objects of both builds |
| 2. Generated timezone and locale files | `g++ -fpermissive` compiles `timezones.c`, and only 1 `tz_` symbol stays global | `g++` stops at the `#error`. `gcc` compiles the file, and the library exports the same 16 symbols as before | Compiled the generated files of both builds |
| 3. `--no-undefined` | `libcmstat` links when it calls `uc_start` by its C name, which no library defines | The same link fails: `undefined reference to 'uc_start'` | Renamed one symbol in `cm_broker_admin.c.o` and repeated the real link command of each build |
| 4. [`unit_tests/utility_map`](https://github.com/CUBRID/cubrid/blob/a0654018db710cda5d98cbf5c63697cfb37fe262/unit_tests/utility_map/test_utility_map.cpp) | No check | Exit code 1 and `does not export createdb` when `createdb` has a C++ name | Renamed the symbol in `util_sa.c.o` and linked `libcubridsa` again |

A second test for item 4 moved the `lockdb` declaration out of `extern "C"` in a copy of `utility.h`. The compile and the link both passed, also with `--no-undefined`. Only the new unit test reported the error. The test is therefore needed in addition to the linker flag.

## Builds and runs

| Check | Result |
| --- | --- |
| Head, debug, XA off, `UNIT_TESTS=ON` | All 9 shared libraries link with `--no-undefined`, 0 undefined references |
| `ctest --no-tests=error -R utility_map`, head, without `$CUBRID` | 3 of 3 pass: 28 utilities in `cubridsa`, 25 in `cubridcs`, 25 in `cubridcs_mc` |
| Trial merge, debug, XA on, `UNIT_TESTS=ON` | All 9 shared libraries link, 0 undefined references, 3 of 3 `utility_map` tests pass |
| Trial merge, release, XA on | All 9 shared libraries link, 0 undefined references, 3 of 3 `utility_map` tests pass |
| Trial merge, `make_locale.sh` and `make_tz.sh` | Both libraries are built and load. `createdb`, `spacedb`, `checkdb`, `unloaddb`, `compactdb`, `dumplocale`, `dump_tz` and `deletedb` exit with 0. SQL with a time zone, a German month name and a `utf8_de_exp_ai_ci` comparison gives the right values |
| Head, `make_locale.sh` and `make_tz.sh` | Same result as for the trial merge. `make_locale.sh` took 3 minutes; a first run was stopped by a time limit of the reviewer |
| CI at the head | Debug and release builds, `test_sql`, `test_medium` and `test_sql_by_cci` pass. `test_shell` fails on `cbrd_28971.sh` only, which the TC health data classifies as flaky (97 failures in 61 PRs in 14 days) |

These failures are not caused by the PR:

- `pl_engine` did not build on this host, also at the merge base, because Gradle 8.1.1 does not support the installed JDK 27. The runtime checks therefore ran with `stored_procedure=no`.
- The release build of the head stops on `-Werror` warnings with GCC 11.5. Six of the failing files were compiled at the merge base too and fail in the same way. `develop` fixed this in #9436, so the release check uses the trial merge. The CI release build of the head passes.
- Some Catch2 test runners of the head do not compile with the glibc of this host. The error is in `catch.hpp`. `test_utility_map` does not use Catch2.

## Safety facts

Evidence levels: 2 = source location, 3 = complete path argument, 4 = executed check, 5 = seen in a running utility.

| Fact | Level |
| --- | --- |
| No code took an address of a `chartype.h` function, declared one again, or imported one from a library. No true C unit still depends on a weak C++ copy. | 4 |
| `porting_inline.hpp` defines only macros, so including it from C and C++ files has no other effect. | 2 |
| Every way to generate the files writes the `#error` before the first definition: the build, `gen_tz` and `genlocale`. The Windows makefiles pass `/TC`, so the check stays inactive there. | 5 (Linux), 2 (Windows) |
| The linker flag is set after `add_subdirectory(3rdparty)`, so third-party builds do not get it. `cubrid-cci` gets it and links. | 4 |
| `libcmstat` uses 7 symbols of `libcubridcs`, as the PR says. `libbrokeradmin` already loads `libcubridcs`, so no process loads a new library, and none loads two engine libraries. | 4 |
| The unit test covers every name and library that `cub_admin` can choose today. No dependency of the libraries exports one of these names, so a dependency cannot hide a missing symbol. | 4 |

## Merge conflict with develop

The PR conflicts with `develop` in `src/base/locale_support.c`, function `locale_prepare_C_file ()`. CBRD-29354 (#9488) rewrote that function. To resolve it, keep the `develop` version and put the two added lines (the comment and the `#error` `fprintf`) directly after the line that writes `#include "locale_lib_common.h"`. The check must come before the new `#include "locale_array.c"`. The trial merge above used this resolution.

## Notes (not findings)

- CI does not build or run the unit tests, as the PR says. Item 4 protects only when somebody runs `ctest`. This meets the acceptance criterion.
- `csql_launcher.c` also finds functions by name (`csql`, `csql_get_message`, `utility_get_generic_message`). They are not in `ua_Utility_Map`, so they are outside item 4 and the test.
- Clang builds on Linux do not get `--no-undefined`. The PR limits the flag to GCC.
- Do not backport the flag to `release/11.4` without changes. `libcubridesql.so` of an 11.4 build has 169 undefined references with it. `develop` no longer has that library.
- Greptile reported that the test includes `<dlfcn.h>` and cannot compile on Windows. The author answered that the unit tests are built only on Linux. Other unit tests already use POSIX headers in the same way, so this review does not count it as a defect.

## Limits

- Windows and AIX were read, not built.
- No Coverage or Profile build of the full tree was made. Small shared libraries with `--coverage`, `-pg` and `-fsanitize=address` link with the flag.
- dblink 2PC was not run here. The trial merge builds with XA on link `cci_xa_prepare` and `cci_xa_end_tran` with the flag, and the CI suites cover the feature.
- Two trees that define `xid_t` with the same name and different fields would still link, because the C++ name contains only the type name. The issue lists one shared definition as an option, not as a criterion.

## Coverage

| Paths | Reviewer | Result |
| --- | --- | --- |
| `chartype.h`, `tz_compile.c`, `locale_support.c`, `timezones/`, `locales/` | Systems (Opus) | Complete, no finding |
| `CMakeLists.txt`, `cm_common/CMakeLists.txt` and all shared libraries | Build/link (Sonnet) | Complete, no finding |
| `unit_tests/` | Both, as the shared question "can the test pass when it must fail?" | Both broke exports independently, and the test failed each time |
| Concurrency, storage, recovery, HA | Not applicable | The diff changes no shared state, page, log record or protocol |

The coordinator repeated the decisive checks of items 1 to 4. No candidate finding was reported, so none was dropped. `cubrid-static-check` reports 0 new findings from cppcheck, clang-tidy and the duplicate-code check.

**Budget:** bounded mode, two reviewers with a target of 25 minutes each (18 and 19 minutes used, about 443,000 tokens together). No hard cap was enforced. Coordinator usage was not measured.
