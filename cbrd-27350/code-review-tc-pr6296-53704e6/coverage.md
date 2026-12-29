# Review Coverage: CUBRID/cubrid-testcases-private-ex#6296

- **PR:** https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6296 (`[CBRD-27350] Extend testcase for cbrd_27350`)
- **Author:** `sjkimxxx`
- **Comparison:** `git diff 56d08e3e32830da01cbad14fd38f614d0b294c75 53704e64eff948881baab4ae72884820c44bac71`
  - **Base (`develop`):** `7256a6b198b8cfc70b6e16358cd3422d652fcbba`
  - **Head (`cbrd_27350_ext`):** `53704e64eff948881baab4ae72884820c44bac71`
  - **Merge-base:** `56d08e3e32830da01cbad14fd38f614d0b294c75`
- **Reviewed at:** `2026-12-29T21:42:00+09:00`

## Changed File Coverage

| Path / Subsystem | Reviewer | Invariant Checked | Evidence | Result | Remaining Action |
|---|---|---|---|---|---|
| [`shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh) (verdicts 1–15 & deletions) | `shell-tc` + coordinator | Original failure preservation (no weakened assertions, preserved verdict numbering, `deletedb < /dev/null`, trace suppression) | Diff inspection (`+263/-14`) + live `testkit` run | Pass (Level 5) | None |
| [`shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/53704e64eff948881baab4ae72884820c44bac71/shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh) (verdicts 16–26 & helpers) | `shell-tc` + coordinator | Rulebook compliance, unit conversion math vs `spacedb_get_size_str`, multi-table & partition `OOS` aggregation, SA/CS OOS page reuse, `wait_until` vacuum reclaim, synchronous `TRUNCATE`/`DROP` file destruction, pre-fix NOK behavior | `cubrid-tc-rules-check`, `bash -n`/`sh -n`, `prefix-probe.sh`, engine source trace (`util_cs.c`, `oos_file.cpp`, `heap_file.c`, `file_manager.c`), native `testkit` shell run (`26/26 OK`, `50s`) | Pass (Level 5) | None |
| PR metadata & rulebook placement | `shell-tc` + coordinator | PR title (`[CBRD-27350] Extend testcase...`), commit word `Extend`, JIRA link on line 1, release/debug/pre-fix evidence, out-of-scope justifications | `pr.json`, `git log`, `shell/AGENTS.md`, `CBRD-27350.md` | Pass (Level 4) | None |

## Domain Applicability

| Role | Status | Reason |
|---|---|---|
| `shell-tc` (Shell Testcase Reviewer) | Complete (`Gemini Hydrogen (High)`) | Inspected full TC script, rulebooks, PR/JIRA metadata, and engine `spacedb`/`OOS` contracts; coordinator executed native `testkit` and probes. |
| `systems` (C/C++) | Not applicable | No C/C++ engine source files modified in this PR. |
| `concurrency` | Not applicable | No engine locking/concurrency code modified; TC concurrency/vacuum wait verified via `init.sh` + `testkit` run. |
| `storage-and-performance` | Not applicable | No engine storage files modified; OOS page reuse and `spacedb` size formatting cross-checked read-only against `develop`. |
| `recovery` | Not applicable | No WAL/recovery files modified; synchronous `file_postpone_destroy` on commit cross-checked read-only against `log_manager.c`. |
| `ha` | Not applicable | No replication/HA files modified. |
| `cubrid-static-check` | Not applicable | Shell-only testcase repository; `cubrid-tc-rules-check`, `bash -n`, `sh -n`, and `shellcheck` used instead. |

## Verification Checks Executed

| Check | Exact Command / Revision | Configuration / Environment | Exit Status | Outcome |
|---|---|---|---|---|
| `cubrid-tc-rules-check` | `cubrid-tc-rules-check --repo ... --branch 53704e64eff948881baab4ae72884820c44bac71 --base 7256a6b198b8cfc70b6e16358cd3422d652fcbba --json` | `shell/rules/writing-rules.md` synced `88df2985` | `0` | **PASS**: `0 error(s), 0 warning(s), 1 checked` |
| Syntax checks (`bash -n`, `sh -n`) | `bash -n .../cbrd_27350.sh` & `sh -n .../cbrd_27350.sh` | Local shell (`bash`, `sh`) | `0` / `0` | **PASS** |
| `shellcheck` (advisory) | `shellcheck -s bash .../cbrd_27350.sh` | Local `shellcheck` | `1` (info/warning only) | Informational only (`SC2154` on `$init_path`, `SC2164` on `cd $db`, `SC2086` unquoted vars in existing pattern) |
| Pre-fix / unit edge probe | `bash .../evidence/prefix-probe.sh` | Simulated pre-fix `spacedb` output (no `OOS` row) & edge page counts (`0, 1, 16, 64, 65535, 65536`) | `0` | **PASS**: checks 16, 17, 19 return NOK without `OOS` row; `rows_in_unit` matches `spacedb_get_size_str` |
| Native `cubrid-testkit` shell execution | `TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1 testkit shell -c $ATTEMPT_DIR/conf/shell_ci.conf` | Clean engine `CBRD-28464-nofix` (`6626f31b3b`, `debug_gcc`, includes `CBRD-27350` `a2e7633c6e`), `CTP` `3c2e991`, contained `slot0`, `scenario_disk=on` | `0` (`testkit-focused.py verify` exit `0`) | **PASS**: `total=1, success=1, fail=0`, all 26 verdicts (`cbrd_27350-1 : OK` .. `cbrd_27350-26 : OK`), TC runtime `50s` (total wrapper `72s`) |

## Limitations & Coverage Notes

- Native `cubrid-testkit` execution ran against a `debug_gcc` engine build (`6626f31b3b`, post-`CBRD-27350`); a separate local `release_gcc` or pre-fix `develop` binary run was not re-executed by the coordinator (pre-fix NOK behavior for checks 16–26 was verified via `prefix-probe.sh` and static inspection, and the PR description documents both `11.5.0.3699` release `26/26 OK (33s)` / debug `26/26 OK (32s)` and pre-fix `11.5.0.3331` `25 NOK / 1 OK`).
- A second independent reviewer model was not spawned because only one shell script changed and bounded review policy assigns one specialist (`shell-tc`) plus coordinator runtime replay.
