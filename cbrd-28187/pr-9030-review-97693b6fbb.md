# Code Review Report — CUBRID/cubrid#9030 (CBRD-28187, Option-A Minor Verification)

- **Review Goal**: Option-A minor/Greptile cleanup verification of [CUBRID/cubrid#9030](https://github.com/CUBRID/cubrid/pull/9030) (`[CBRD-28187] Harden sector cache bounds arithmetic and concurrency test`) at pinned head `97693b6fbba9db4b15a56c09517f431d391980a2`, verifying the resolution of Attempt 2's 3 optional hardening notes (`D-1`, `D-2`, `D-3`) and confirming zero new `P0`/`P1`/`P2` regressions.
- **Repository**: `CUBRID/cubrid` (Draft PR `#9030`, author `vimkim`, ticket [CBRD-28187](https://jira.cubrid.org/browse/CBRD-28187))
- **Prior Reviews** (preserved intact):
  - Attempt 1 at `e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1`: [cbrd-28187/pr-9030-review.md](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28187/pr-9030-review.md)
  - Attempt 2 at `1193790daf60c80d3253579ac890179aa8c2da9c`: [cbrd-28187/pr-9030-review-1193790daf.md](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28187/pr-9030-review-1193790daf.md)
- **Delta Comparison**: `git diff 1193790daf60c80d3253579ac890179aa8c2da9c 97693b6fbba9db4b15a56c09517f431d391980a2` (2 files changed, +13 / -5)
- **Full PR Comparison**: `git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c 97693b6fbba9db4b15a56c09517f431d391980a2` (9 files changed, +999 / -8)
  - **Base SHA**: `1232b013953eefdba0fafe2610ded23443a572a2` (`develop`)
  - **Merge-base SHA**: `e228a2a9d0342c4c0c04950932300f467a1d3a5c`
  - **Head SHA**: `97693b6fbba9db4b15a56c09517f431d391980a2`
- **Linked TC PRs**:
  - [CUBRID/cubrid-testcases#4830](https://github.com/CUBRID/cubrid-testcases/pull/4830) (`tc/pr-9030`, `813ed6e2faf1a83ea1f69caff5b3c7bcb7c634ce` vs `develop` `bbf7e68f8445ce23cb87f920c8b62db77ad1b029`): 0 changed files.
  - [CUBRID/cubrid-testcases-private-ex#5560](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5560) (`tc/pr-9030`, `4f4012a39539297c7ada9eb5d3272e8c74b0603d` vs `develop` `ec88118bf4716ccca894413b37f06f6694efb8ef`): 0 changed files.
- **Review Date**: 2026-12-08 (Asia/Seoul)

---

## Verdict and Follow-up

- **Verdict**: `no-confirmed-findings`
- **Blocking Defects**: `0` (`P0: 0, P1: 0, P2: 0, P3: 0`)
- **Follow-up review required**: `no` (this Option-A minor-verification round confirms all 3 Attempt-2 hardening notes are cleanly addressed with zero regressions).
- **Principal Result**: The 13-line delta (`1193790daf..97693b6fbb`) resolves Attempt 2's optional hardening items `D-1`, `D-2`, and `D-3` accurately, introduces no regressions across `src/storage/disk_manager.c` or `unit_tests/oos/test_oos_server.cpp`, passes `cubrid-static-check` (`0` new `cppcheck`, `0` new `clang-tidy`, `0` PMD CPD duplicates), passes the `debug_gcc` rebuild and all 13 core OOS/`pgbuf` CTest cases (`20.28 s`), and passes all GitHub PR checks including `Greptile Review`. A zero-finding result reflects no confirmed defects in the inspected scope and does not by itself guarantee merge safety across untested configurations.

---

## Option-A Hardening Verification (`1193790daf..97693b6fbb`)

### Attempt-2 Notes Disposition

| ID | Attempt-2 Note | Change at `97693b6fbb` | Verification Result | Status |
|---|---|---|---|---|
| `D-1` | INT64 `unit_index` arithmetic in `disk_stab_cache_store_unit` | [`src/storage/disk_manager.c:3161,3181-3182`](https://github.com/CUBRID/cubrid/blob/97693b6fbba9db4b15a56c09517f431d391980a2/src/storage/disk_manager.c#L3161-L3182): widens `unit_index` to `INT64`, computes `(INT64) (stab_pageid - (DISK_VOLHEADER_PAGE + 1)) * (INT64) DISK_STAB_PAGE_UNITS_COUNT + unit_offset`, and compares against `(INT64) snap->n_units` | Prior guard guarantees `stab_pageid > DISK_VOLHEADER_PAGE` (`>= 1`) and `0 <= unit_offset < DISK_STAB_PAGE_UNITS_COUNT`, so `stab_pageid - (DISK_VOLHEADER_PAGE + 1) >= 0` without signed underflow, and 64-bit multiplication/addition cannot wrap past `snap->n_units` in Release (`-DNDEBUG`) builds | **Resolved** |
| `D-2` | Overflow-safe loop condition in `disk_stab_cache_load_volume_with_header` | [`src/storage/disk_manager.c:3031`](https://github.com/CUBRID/cubrid/blob/97693b6fbba9db4b15a56c09517f431d391980a2/src/storage/disk_manager.c#L3031): replaces `stab_pageid < volheader->stab_first_page + volheader->stab_npages` with `stab_pageid - volheader->stab_first_page < volheader->stab_npages` | Preconditions (`volheader->stab_first_page == DISK_VOLHEADER_PAGE + 1` and `volheader->stab_npages > 0`, line `3006`) ensure `stab_pageid >= volheader->stab_first_page >= 1` throughout the loop, so `stab_pageid - volheader->stab_first_page` stays in `[0, INT32_MAX - 1]` with no signed overflow UB, and `unit_idx < n_units` plus post-loop `if (unit_idx != n_units)` (`3059`) preserve identical normal-path and mismatch behavior | **Resolved** |
| `D-3` | Scheduler-starvation hardening in `test_oos_server.cpp` | [`unit_tests/oos/test_oos_server.cpp:1992,2012-2018`](https://github.com/CUBRID/cubrid/blob/97693b6fbba9db4b15a56c09517f431d391980a2/unit_tests/oos/test_oos_server.cpp#L1992-L2018): expands churn loop ceiling from `15` to `60` iterations and breaks early when `iter >= 14` and either `reader_errors.load(acquire) != 0` or both `reader_reads[0]` and `reader_reads[1]` exceed `reads_before` | Ensures at least 15 churn iterations on healthy runs, exits immediately upon reader error after iter 14, bounds worst-case churn to 60 iterations if a reader stalls completely, and avoids deadlocks or orphaned cleanup (`reads_after` is still sampled before `stop.store(true, release)`) | **Resolved** |

---

## Confirmed Findings

None. Zero confirmed defects (`P0`/`P1`/`P2`/`P3`) remain within the inspected scope at `97693b6fbb`.

---

## Minor / Non-Blocking Notes

None.

---

## Safety Facts Outside the Diff

- **Unchanged Attempt-1 & Attempt-2 engine scope**: All remaining changes across `src/storage/disk_manager.c` (except lines `3031`, `3161`, `3181-3182`), `src/storage/disk_manager.h`, `src/storage/oos_file.cpp`, `src/storage/oos_file.hpp`, `src/storage/page_buffer.c`, `src/transaction/boot_sr.c`, `unit_tests/oos/test_oos_identity_stamp.cpp`, and `unit_tests/oos/test_oos_server_crash_recovery.cpp` are byte-identical to `1193790daf`, and were rebuilt and retested in `debug_gcc` on `97693b6fbb`.

---

## Coverage and Verification

### Coverage Summary

| Scope | Verification | Result |
|---|---|---|
| Incremental diff `1193790daf..97693b6fbb` (`D-1`, `D-2`, `D-3`) | Line-by-line bounds & concurrency audit + `debug_gcc` rebuild & test execution | **Pass** (all 3 resolved, 0 regressions) |
| Carried-forward full PR scope (`e228a2a9d0..1193790daf`) | Attempt-1 4-specialist + Attempt-2 2-specialist + Level-5 `restoredb` replay + `97693b6fbb` rebuild & CTest | **Pass** |
| Linked TC PRs (`#4830`, `#5560`) | `cubrid-tc-rules-check` + `gh pr view` | **Pass** (`0` changed TC files, exit `0`) |

### Checks Executed on `97693b6fbb`

1. **`cubrid-static-check`**:
   - Command: `cubrid-static-check --compile-db build_preset_debug_gcc/compile_commands.json 1232b013953eefdba0fafe2610ded23443a572a2 97693b6fbba9db4b15a56c09517f431d391980a2`
   - Observed result: `cppcheck`: `0` new; `clang-tidy` (`bugprone-*`): `0` new; Duplicated code (PMD CPD): `0` new; `lizard`: `2` flagged (`disk_stab_cache_load_volume_with_header` CCN 20, `disk_stab_cache_check_volume` CCN 16). Exit `1` solely due to pre-existing lizard thresholds.
2. **`debug_gcc` Build & OOS/`pgbuf` CTest**:
   - Rebuilt explicit engine binaries/libraries and OOS/`pgbuf` tests (`test_oos_vacuum_server` and `test_oos_real_vacuum_server` excluded due to pre-existing `develop` `heap_alloc_new_pages` signature mismatch) and installed into scratch `$CUBRID`.
   - CTest command:
     ```bash
     ctest --test-dir "$CUBRID_BUILD_DIR" --no-tests=error --output-on-failure \
       -R "^(oos_setup_db|oos_cleanup_db|oos_setup_server_crash_db|oos_cleanup_server_crash_db|test_oos_identity_stamp|test_oos_server|test_oos_server_crash_recovery|test_oos_remove_file|test_oos_remove_file_server|test_oos|test_oos_delete|test_oos_delete_server|test_pgbuf_conditional_latch_server)$"
     ```
   - Observed result: Exit `0`, **13/13 passed** (`100% tests passed, 0 tests failed out of 13`, `20.28 sec`).
3. **GitHub Checks (`statusCheckRollup` on `97693b6fbb`)**:
   - `license`, `pr-style`, `code-style`, `cppcheck`, `memory-monitor-check`, `Greptile Review`: all `COMPLETED` (`SUCCESS`). (`Check TC PRs` fails while TC draft PRs remain open prior to merge; `Re-check stale verdicts` `SKIPPED`.) No new Greptile review comments posted on `97693b6fbb`.
4. **Linked TC PR Rulebook Checks (`cubrid-tc-rules-check`)**:
   - `CUBRID/cubrid-testcases#4830` (`813ed6e2fa` vs `origin/develop` `bbf7e68f84`, `0` changed files):
     ```text
     cubrid-tc-rules-check origin/tc/pr-9030 (813ed6e2fa) vs origin/develop (merge-base bbf7e68f84)
     PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
     Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
     ```
   - `CUBRID/cubrid-testcases-private-ex#5560` (`4f4012a395` vs `origin/develop` `ec88118bf4`, `0` changed files):
     ```text
     cubrid-tc-rules-check origin/tc/pr-9030 (4f4012a395) vs origin/develop (merge-base ec88118bf4)
     sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
     PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
     Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
     ```
5. **Coverage Limits**:
   - `release_gcc` (`-Werror`, `-DNDEBUG`) full build and live multi-node HA cluster execution were not separately executed in this verification round (Release bounds safety audited by source inspection; `gha-ci` handles full release/regression verification).

---

## Budget Accounting

- **Mode**: Bounded (Option-A minor-verification round on a 2-file, +13/-5 delta).
- **Hard-Cap Enforcement**: Coordinator direct audit (`0` subagents launched for this minor delta).
- **Usage Telemetry**: Per-agent token telemetry unavailable from harness (`unknown`); scope and verification completed cleanly in 1 round.
