# Code review: CUBRID PR #9436 at `ba41e7c96a` (CBRD-28818)

> **Correction (2026-12-23):** the GCC 11.5 and 14.2 builds below used bison 3.0.5. With RHEL 9's bison 3.7.4, the GCC 11.5 Release build fails, with or without this PR. See F-02 in the [review of `f7e87e51d0`](code-review-pr9436-f7e87e51d0.md#findings), which also supersedes this report.

**Question:** does [PR #9436](https://github.com/CUBRID/cubrid/pull/9436) make the Release build (`-Werror`) pass with GCC 8, 11 and 14 without changing engine behavior?

**Answer:** yes, within the inspected scope. Clean Release builds of the pinned head with every unit test finish with 0 compiler errors and 0 GCC warnings on GCC 8.5, 11.5 and 14.2. No blocking defect was found. One P3 documentation gap remains.

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` for blocking severities: P0 0, P1 0, P2 0, P3 1 |
| Follow-up review required | No |
| Head | `ba41e7c96a78a8932b544b80a36a169d134cfdb2` |
| Base and merge base | `0669e05cb19e23dfc9ef05b59f1c91d8c1c12ee6` (`develop`) |
| Comparison | `git diff 0669e05cb19e23dfc9ef05b59f1c91d8c1c12ee6 ba41e7c96a78a8932b544b80a36a169d134cfdb2`, 41 files, +135/-85, SHA-256 `c30307907ecb6a6d1de5190e019b734ab68e76b3dc722a07167e319f9a53af75` |
| Review date | 2026-12-23 (Asia/Seoul), attempt 2 |
| Author | `vimkim`. The reviewing account is the same, so no formal GitHub review is submitted |

## Change since the previous head

Attempt 1 was pinned to `bbbf6e8d8ef67396fcb621c7b5ff65a14b898b70`. It was superseded before it gave a verdict, so there are no earlier findings to verify.

The new head is a merge of `develop` into the branch, without conflict resolution. The PR's own patch has the same patch-id at both heads (`e577a548af2c7995c239fc31e8eaa8a233353f95`). The merge adds three `strncpy_bufsize` uses (`src/query/dblink_scan.c:914`, `:918`, `src/query/query_manager.c:2662`), which this review includes. All build and test results below come from the new head.

## Findings

### F-01 (P3, documentation): the unit test guide still describes a Catch2 main file that does not compile on glibc 2.34 or later

- **Location:** [`unit_tests/AGENTS.md:46`](https://github.com/CUBRID/cubrid/blob/ba41e7c96a78a8932b544b80a36a169d134cfdb2/unit_tests/AGENTS.md#L46). The PR does not change this file.
- **Problem:** the guide says that `test_main.cpp` "holds only `#define CATCH_CONFIG_MAIN` and the include". The PR adds `#define CATCH_CONFIG_NO_POSIX_SIGNALS` to every such file that is built, because Catch2 2.11.3 needs it on RHEL 9 and later. The guide does not mention it.
- **Consequence:** a new module written from that sentence fails to compile on RHEL 9. The same step says to copy `scope_exit/`, which now has the define, so the exposure is small.
- **Origin:** the gap existed before. The PR makes the define a rule for these files without recording it.
- **Reproduction and coordinator replay:** two files, compiled with `g++ -std=c++17 -I<catch2 2.11.3 single_include> -c`.

| File content | GCC 11.5 | GCC 14.2 |
| --- | --- | --- |
| As the guide says | exit 1, `catch.hpp:10763:58: error: call to non-'constexpr' function 'long int sysconf(int)'` | exit 1, same error |
| With `CATCH_CONFIG_NO_POSIX_SIGNALS` | exit 0 | exit 0 |

- **Suggested fix:** name the define in that sentence.

## Verification

All results are from a detached worktree at the pinned head. The build type is `RelWithDebInfo` with `UNIT_TESTS=ON`, `-O2 -DNDEBUG -Wall -Wextra -Werror`, and no added warning suppression.

| Check | Result |
| --- | --- |
| GCC 14.2.1, bundled libraries also built with GCC 14.2.1 | 0 compiler errors, 0 GCC warnings |
| GCC 11.5.0 | 0 compiler errors, 0 GCC warnings |
| GCC 8.5.0 (Rocky Linux 8 container), engine and all unit tests linked | 0 compiler errors, 0 GCC warnings |
| Debug build, GCC 11.5.0 | passed |
| Release `ctest`, GCC 14.2.1 build | 133 tests: 128 passed, 3 skipped, 2 failed (existing failures, see below) |
| Debug `ctest`, GCC 11.5.0 build | 133 tests: 131 passed, 1 failed (existing failure, see below), 1 timed out (`test_writeset`, see below) |
| oneTBB v2021.11.0 alone with GCC 14.2.1 | `TBB_STRICT=ON`: 4 `-Werror=stringop-overflow` errors. `OFF`: 0 errors |
| `;read` and `;write` without a file name in `csql -S`, Release build | exit 0, the remembered file name is intact |

Notes on these runs:

- Bison reports its grammar conflicts (864 shift/reduce, 1575 reduce/reduce). They come from the grammar, not from GCC.
- The Java step `pl_build` first failed on the host builds because the host has Java 27, which Gradle 8.1.1 does not support. With the JDK 8 that the build downloads, it passed and the builds exited 0.
- The GCC 8.5 image first lacked Git metadata and Perl modules that the OpenSSL build needs. After both were supplied, the build exited 0.

### Failing tests that the PR did not cause

| Test | Evidence |
| --- | --- |
| `test_oos_vacuum_server` | Fails at `test_oos_vacuum_server.cpp:361` with -1 instead of -1396. This is the defect tracked by CBRD-29089 (PR #9389). The PR changes neither the test nor `heap_recdes_get_oos_refs ()` |
| `test_oos_reference_errors`, case `GrowthFailureDiscardsPartialOutput`, Release only | The base version of the test file, compiled against the same library, fails in the same case |

### `test_writeset` timeout in the Debug run

`test_writeset` includes benchmarks and has a 600 s limit. The whole test passed in the Release run in 495 s, but it timed out in the Debug run. The host load average was above 130 for much of that time. The groups were then run separately on the same Debug build:

| Group | Debug result |
| --- | --- |
| `[writeset]`, 43 functional cases | Passed in under 1 s |
| `[benchmark]`, 5 cases | Passed in 43 s |
| `[stress]`, 10 cases | The first 9 cases ran to the end without a reported failure. The last case, `F5`, did not finish: it reached a 590 s cap in its largest step (250,000 rows), also when run alone |

`F5` is slow, not blocked. Four stack samples over 88 s showed steady progress: one thread published keys while the others waited for the history write lock. That step publishes about 400 million keys under one lock.

No link to the PR was found. The PR adds one Catch2 define to `test_main.cpp` and changes no writeset code, and no sampled frame is in changed code. A direct comparison with the base was not possible, because the base version of this test does not compile on this host.

### Static analysis

`cubrid-static-check 0669e05cb19e23dfc9ef05b59f1c91d8c1c12ee6 ba41e7c96a78a8932b544b80a36a169d134cfdb2`, with the GCC 11.5 compile database, exited 3.

| Check | New findings |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0, incomplete |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0 flagged. The largest growth is +2 (`logwr_reinit_copylog`, `set_auto_increment_serial_name`) |

**Coverage limit:** clang-tidy could not fully analyze `src/query/numeric_opfunc.c`. It rejects variable length arrays there (19 errors, first at line 2145), in the base as well as the head. The PR changes one `static_assert` in that file. A separate probe showed that the assert still rejects an unhandled type on GCC 11.5 and 14.2.

### Testcase PRs

[cubrid-testcases#5332](https://github.com/CUBRID/cubrid-testcases/pull/5332) and [cubrid-testcases-private-ex#6097](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6097) both have 0 changed files, so there is no testcase to judge against the rulebooks. The checker output for each repository:

```text
cubrid-tc-rules-check origin/tc/pr-9436 (603b49ade3) vs origin/develop (merge-base 8e8bb504aa)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped

cubrid-tc-rules-check origin/tc/pr-9436 (c8b341920e) vs origin/develop (merge-base b7d02cc86b)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

The absence of a testcase is reasonable: the change targets compilation, and unit tests cover the changed test code.

## Safety facts

Evidence levels: 3 is a complete source argument, 4 is an executed probe, 5 is the running product.

### `strncpy_bufsize` and `strncpy_size`

Two reviewers examined this question independently.

| Fact | Level |
| --- | --- |
| The new helpers write the same bytes as the old macros, including the zero-filled tail. Reviewer 1 compared 141,960 cases on GCC 11.5. Reviewer 2 compared five sizes on GCC 11 and 14 and three on GCC 8.5. No mismatch | 4 |
| A source without a terminator is read up to `size - 1` bytes. The old macro read up to `size` | 4 |
| All 119 call sites compile as C++. `strncpy_bufsize` now accepts only a real `char` array, and the three `strncpy_size` calls pass the size of their buffer | 3, compiled |
| No call site is the unbraced body of an `if` or `else`. The new form is one expression, so it would also be safe there | 3 |
| Two call sites copy a buffer onto itself: `src/executables/csql.c:1891` and `:1970`, when `;read` or `;write` has no file name. The result is correct | 5 |

The self-copy is not a finding. It existed before the PR, and the old `strncpy ()` had the same overlap: AddressSanitizer reports it for the old macro and not for the new helper. ISO C leaves `memcpy (p, p, n)` undefined, so `memmove ()` in the helper would be stricter, but the change is optional.

### Other behavior

| Area | Why it is safe | Level |
| --- | --- | --- |
| `heap_operation_context` holds its own time tracker | No context is copied, zeroed or shared between threads. Each logical operation sets the pointer to its own buffer before use. The tracker adds 40 bytes to a 16,784-byte structure | 3 |
| Backup header, volume labels, `spacedb` reply | Bytes are the same for every name shorter than `PATH_MAX` | 3 |
| Checkpoint log record | Bytes are the same for user names up to 32 characters. A 33-character name used to be stored without a terminator, although recovery reads it as a string | 3 |
| `logwr_reinit_copylog ()` | The new skip cannot be reached with valid paths: the buffer is twice `PATH_MAX`. No archive is left behind | 3 |
| `cfg_create_host_list ()`, `admin_getid_cmd ()`, `process_pl ()` | Output and exit status are the same for valid input. The out-of-bounds read, the buffer overflow and the unchecked allocation are gone | 3 |
| `encrypt_password_sha2_512_salt ()` | The old buffer already held the whole string, so stored hashes do not change | 3 |
| `tp_domain_resolve_value ()` | `domain` already equals `dbuf` when `dbuf` is given | 3 |
| `btree.c`, `query_graph.c`, `execute_statement.c` initial values | Every path assigns the variable before it is used | 3 |
| `db_get_string_codeset ()` | The exported function now returns `int`, as its header declares. The enum also has 4 bytes | 4 |
| `operator delete` in the OOS tests | `malloc ()` and `free ()` remain paired. Failure injection is in `operator new`, which is unchanged | 4 |

## Coverage

| Paths | Reviewer | Result |
| --- | --- | --- |
| `3rdparty/CMakeLists.txt`, `src/base`, `src/object`, `src/compat`, `src/optimizer`, `src/parser`, `src/query`, `src/thread`, `unit_tests` | Systems (opus) | Complete |
| `src/storage`, `src/transaction`, `src/executables`, `src/broker` | Storage, concurrency, recovery and HA (sonnet) | Complete |
| `strncpy_bufsize` and `strncpy_size` at all call sites | Both, independently | Same conclusion |
| Builds, unit tests, static analysis, replay of F-01, the TBB probe and the existing test failure | Coordinator | Complete |

Roles were combined into two reviewers because the change is small and does not alter synchronization, log records, or replication logic.

**Dropped candidates:** the systems reviewer rejected four hypotheses and the storage reviewer five, each by probe or source argument. Neither reviewer left an unverified candidate defect in the changed code.

**Existing issue outside this PR (source only, not run):** `admin_getid_cmd ()` at `src/broker/broker_admin_pub.c:1757` prints the shard key from the command line into a `LINE_MAX` buffer with `sprintf ()`. A very long key would overflow it.

**Not verified:**

- The largest step of the `F5` stress case in `test_writeset` did not finish in a Debug build. It passed in Release.
- Windows was not compiled. The helpers use only `strnlen`, `memcpy` and `memset`.
- SQL, medium, shell and HA regression suites were not run in this review. CI was requested on the PR (`/run all`).
- No broker, `cub_master` or HA pair was run, so the changes there rest on source arguments.

These limits are optional evidence and do not require another review.

## Budget

Bounded mode without a hard cap. Two reviewers ran once each, with a target of about 25 minutes. They took 8 and 9 minutes and used about 273,000 and 267,000 tokens. Coordinator usage was not measured.
