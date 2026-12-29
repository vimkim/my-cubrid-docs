# Code Review Report: CUBRID/cubrid-testcases-private-ex#6296

- **Goal:** Review assigned CUBRID testcase PR `CUBRID/cubrid-testcases-private-ex#6296` (`[CBRD-27350] Extend testcase for cbrd_27350`) against the `shell/` rulebook, original failure preservation, and `CBRD-27350` engine behavior (`cubrid spacedb -p` `OOS` row).
- **Repository / PR:** [`CUBRID/cubrid-testcases-private-ex#6296`](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6296) (author: `sjkimxxx`)
- **Comparison (`merge-base-to-head`):** `git diff 56d08e3e32830da01cbad14fd38f614d0b294c75 53704e64eff948881baab4ae72884820c44bac71`
  - **Base (`develop`):** `7256a6b198b8cfc70b6e16358cd3422d652fcbba`
  - **Head (`cbrd_27350_ext`):** `53704e64eff948881baab4ae72884820c44bac71`
  - **Merge-base:** `56d08e3e32830da01cbad14fd38f614d0b294c75`
- **Changed file:** [`shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh) (`+263 / -14`)
- **Reviewed snapshot time:** `2026-12-29T21:42:00+09:00`

## Verdict and Follow-up

- **Verdict:** `no-confirmed-findings`
- **Confirmed blocking findings:** `0` (`P0: 0`, `P1: 0`, `P2: 0`)
- **Minor non-blocking notes:** `2` (`P3` informational observations; no PR change required)
- **Follow-up review required:** `no` — all planned static, rulebook, engine-contract, and native `cubrid-testkit` runtime checks passed on the pinned snapshot.

## Confirmed Findings

No confirmed blocking defects (`P0`/`P1`/`P2`) were found within the inspected scope.

### Minor Non-Blocking Notes (`P3`)

1. **`CBRDT-N1` (`P3` / informational) — Unquoted `$4` in `insert_oos_row`:** In [`cbrd_27350.sh#L151`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L151), `val=$(cat $4)` leaves `$4` unquoted. Currently every caller passes either empty `$4` or `oos_val.txt` (safe), so this has no functional impact; quoting `"$4"` is a minor hardening option.
2. **`CBRDT-N2` (`P3` / informational) — `rows_missing` omitted on check 22:** Unlike checks 16, 18, 19, 23, and 26, [`cbrd_27350.sh#L423-L424`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L423-L424) does not append `rows_missing` to `$3` in `check_eq`. On a pre-fix build without an `OOS` row, `$(row_col vacuumed.log OOS 2)` is empty while `$(oos_pages_sum t t2 t3)` is a positive integer, so check 22 still reliably writes `NOK` (`" / "` vs `" / <sum>"`). Adding `rows_missing` is only a consistency polish.

## Safety Facts and Effects Outside the Diff

| Behavior / Contract | Safety Fact & Engine Dependency | Source Locations | Evidence Level |
|---|---|---|---|
| **Original checks 1–15 preservation** | Existing 15 verdicts keep their original ordering, SQL/utility steps, and failure paths. The `-14` deletions only remove `(FILE_OOS)` from the description block, generalize `show_heap_oos` (`${3:-t}`) and `insert_oos_row` (`insert_${3:-t}_$2.log` with matching `check4.log`/`check15.log`), add `< /dev/null` to `cubrid deletedb`, and clean up `oos_val.txt`. | [`cbrd_27350.sh#L129-L160`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L129-L160), [`#L234-L326`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L234-L326) | Level 5 (executed in `testkit`, `1..15` OK) |
| **Size-unit formatting (check 18)** | `rows_in_unit` replicates C `spacedb_get_size_str`: reads integer KB page size from `with pagesize <N>.0K.` (matching `util_byte_to_size_string` for `IO_PAGESIZE`), multiplies by page count, divides by `1024^n` (`M`=1, `G`=2, `T`=3; `H` stops at `< 1024`), and formats `%.1f %s`. | [`cbrd_27350.sh#L174-L189`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L174-L189); `CUBRID/cubrid` `src/executables/util_cs.c:4555-4592`, `util_common.c:1289-1350` | Level 5 (`testkit` check 18 OK + edge-case probe) |
| **OOS page reuse & vacuum reclaim (checks 19, 22, 23)** | 150,000 random bytes via `/dev/urandom \| base64 -w0` (200,000 incompressible chars) bypasses string LZ4 compression and forces `FILE_OOS` storage. OOS files do not shrink on delete; `vacuum_reached` triggers log-block vacuum via 2000-row `filler` inserts (~400 KB per poll vs 31-page `VACUUM_LOG_BLOCK_PAGES_DEFAULT`) within `wait_until 120`, and SA/CS reinserts of the same size reuse emptied OOS pages without `file_alloc`. | [`cbrd_27350.sh#L147-L160`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L147-L160), [`#L221-L227`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L221-L227), [`#L363-L437`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L363-L437); `src/storage/oos_file.cpp:2227-2360,4216-4280` | Level 5 (`testkit` checks 19, 22, 23 OK) |
| **Partitioned OOS & synchronous `TRUNCATE`/`DROP` (checks 21, 24, 25)** | `SHOW ALL HEAP OOS OF tp` returns 4 rows (`tp` + 3 partitions `p0, p1, p2`). Both `TRUNCATE` (`sm_truncate_using_destroy_heap`) and `DROP` destroy the heap via `heap_oos_remove_file` -> `oos_remove_file` -> `file_postpone_destroy`, which `log_commit_local` executes synchronously via `log_tran_do_postpone` before returning to `csql`. | [`cbrd_27350.sh#L136-L143`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L136-L143), [`#L397-L452`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L397-L452); `src/storage/heap_file.c:7061-7065`, `src/transaction/log_manager.c:5963` | Level 5 (`testkit` checks 21, 24, 25 OK) |
| **`spacedb` default mode & flags (check 26)** | `SA_CS` utility `spacedb` without `-C` or `-S` defaults to CS mode (`util_get_cs_library_name`); `-s -p` omits per-volume/LOB sections while keeping the detailed file table; `-o <file>` redirects output to `<file>`. | [`cbrd_27350.sh#L454-L461`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh#L454-L461); `src/executables/util_admin.c:1330-1358`, `util_cs.c:1065-1225` | Level 5 (`testkit` check 26 OK) |

## Coverage and Verification

See [coverage.md](coverage.md) for the full per-path matrix and domain status. Summary of coordinator verification run on head `53704e64eff948881baab4ae72884820c44bac71`:

1. **Rulebook format check (`cubrid-tc-rules-check`):** `PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped` (exit `0`; commit subject `"Extend testcase for cbrd_27350: ..."` matches `shell/AGENTS.md`).
2. **Syntax checks:** `bash -n` and `sh -n` on `shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh` both exited `0`.
3. **Native `cubrid-testkit` shell execution (contained `slot0`, `scenario_disk=on`):**
   - Engine build: clean `develop` commit `6626f31b3b8274c32683bea81dfa16171020b65b` (`debug_gcc`, includes `CBRD-27350` commit `a2e7633c6eb93f6ac89babc08ee1b29005333c49`), `CTP` `3c2e991`.
   - `testkit-focused.py verify --suite shell`: `suite=shell total=1 success=1 fail=0` (exit `0`), `test-shell.xml` `tests="1" skipped="21"` (macro skips outside selection), `test_local.log` recorded **`cbrd_27350-1 : OK` through `cbrd_27350-26 : OK`** (`26/26 OK`, TC runtime `50 s`, wrapper `72 s`).
4. **Pre-fix & unit edge-case probe (`prefix-probe.sh`):** Confirmed that when `OOS` is absent from `spacedb` output (pre-`CBRD-27350` build), checks 16, 17, and 19 do not false-pass on empty fields because `rows_missing` and `NF == 5` force `NOK`, and verified `rows_in_unit` rounding across `M`/`G`/`T`/`H` at boundary page counts.

## Unverified Risks and Dropped Candidates

- **Unverified risks:** None blocking. Coordinator executed the full TC on a post-fix `debug_gcc` engine build (`6626f31b3b`) rather than separately re-running against a `release_gcc` or pre-fix binary; pre-fix failure behavior is established by `prefix-probe.sh` and static inspection, and matches the PR description's `11.5.0.3699` release/debug (`26/26 OK`) and `11.5.0.3331` pre-fix (`25 NOK / 1 OK`) evidence.
- **Dropped candidates:**
  - *Risk of `wait_until 120 vacuum_reached ...` lacking `eval`*: Disproven against `CTP/shell/init_path/init.sh:125-138` (`until "$@"` invokes the shell function with constant arguments on every poll).
  - *Risk of `DROP`/`TRUNCATE` leaving `FILE_OOS` pending until background vacuum*: Disproven against `heap_file.c:7061-7065` and `log_manager.c:5963` (`file_postpone_destroy` runs synchronously during `log_commit_local`).
  - *Risk of `set +x` staying disabled*: Disproven in `insert_oos_row` (`cbrd_27350.sh:149-158` has no early return before `set -x`).

## Budget Accounting

- **Budget mode:** `bounded` (default; no hard spending cap enforced, overshoot possible; no external token telemetry available).
- **Planned / actual agents:** `1` specialist reviewer (`shell-tc`, `Gemini Hydrogen (High)`) + coordinator verification (`testkit`, `cubrid-tc-rules-check`, syntax/edge probes).
- **Completion:** `1/1` specialist completed within scope, all findings adjudicated, `0` retries.
