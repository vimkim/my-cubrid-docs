# Coverage Matrix: CUBRID/cubrid-testcases-private-ex#4913 (CBRD-26086) at `31b7ff5a2c`

- **Snapshot:** base `1b098ce428dcffbb5ef7d59594b891656064e6f4` / merge-base `1b098ce428dcffbb5ef7d59594b891656064e6f4` / head `31b7ff5a2cbe99dcf44945296f659f77b15a2369`
- **Prior approved snapshot:** `0785e219c1fdddc45db71bbca3529446142a8114` (`tc-4913-review.md`)

## Changed Paths and Delta Coverage

| Path / Scope | Owner | Invariant / Check | Evidence | Result | Remaining Action |
|---|---|---|---|---|---|
| `shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh` (`41be96a2d3`: `new_db` `tv_dir` setup & Case 4 headerless `_t32766`) | Coordinator | `mkdir -p ${tv_dir}` runs in `new_db()` before `createdb`/`start_server` (clears prior `N-1`); Case 4 writes 1 MiB zero-filled `_t32766` after `kill -9` and checks removal on `start_server` (clears prior `N-2`) | Delta diff `0785e219c1..31b7ff5a2c`, `cbrd_26086.sh:74-83,162-173`, `gha-ci` run `51803356822` shard 36 `PASS` | Complete (`PASS`) | None |
| `shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh` (`ef518f3281`: Case 4 setup guard & header format) | Coordinator | `[ -f ${dbdir}/${db_name}_t32766 ] \|\| write_nok ...` right after `dd` prevents vacuous pass if `dd` fails; `:<<'DESCRIPTION'` placed directly on line 2 | `cbrd_26086.sh:1-2,164-165`, `cubrid-tc-rules-check` `PASS` | Complete (`PASS`) | None (user may resolve open thread `#discussion_r5068541183`) |
| `shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh` (`3e8ce1a24b`: Case 5 `deletedb` gap cleanup & `addvol2.log`) | Coordinator | `deletedb` after `kill -9` and `_t32766` gap removal cleans `_t32765` in `temp_volume_path` without starting server (JIRA A/C 6); `change_db_parameter` writes `[common]` read by `sysprm_load_and_init(NULL, ...)` in `boot_remove_all_volumes`; `logpb_delete` does not prompt; trailing `cubrid deletedb` is safe under CTP wrapper | `cbrd_26086.sh:106-120,182-197`; `boot_sr.c:5521-5613`; `util_sa.c:888-948`; `CTP/shell/init_path/cubrid`; `gha-ci` shard 36 `PASS` | Complete (`PASS`) | None |
| `shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh` (`1b43bd3784`: path move to `_40_guava`) | Coordinator | JIRA `CBRD-26086` Type `Refactoring`, Fix Version empty, Planned Version `guava` → `shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh` per `shell/rules/writing-rules.md#place-and-files` | `cubrid-jira search CBRD-26086`; `cubrid-tc-rules-check` `PASS` | Complete (`PASS`) | None |
| `31b7ff5a2c` (`develop` merge `1b098ce428dc`) | Coordinator | Merge introduces no stray files or unintended changes | `git diff --name-status 1b098ce428dc 31b7ff5a2c` (`A shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh`) | Complete (`PASS`) | None |
| `shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh` (syntax & rulebook) | Coordinator | Shell syntax, verdict reachability (17 verdicts across Cases 1–5), cleanup, bounded waits, rulebook checks | `bash -n` (`rc=0`), `cubrid-tc-rules-check` (`error: 0`, `warning: 8`: 7 historical commit-subject, 1 `shell-sleep-no-comment` at line 54) | Complete (`PASS`) | None (`N-R1`..`N-R3` minor notes only) |

## Testcase Change Checks (`reviewers.md#testcase-change-checks`)

| Check | Status | Notes |
|---|---|---|
| Original failure preservation | Verified | Cases 1, 3, and 5 reproduce the gap bug and fail on pre-fix `develop` (`3396d4dee339`: NOK 7/17 per PR evidence & source analysis); Case 2 & Case 4 preserve permanent/foreign/link protections while verifying crash-range headerless cleanup. |
| Answer-file change justification | Not applicable | No `.answer` files exist or changed; all 17 verdicts use direct shell checks (`write_ok`/`write_nok`). |
| Unstable-move restoration | Not applicable | Not previously quarantined under `shell/_25_unstable/`. |

## Not-Applicable Engine Review Domains

| Domain | Reason Not Applicable |
|---|---|
| Systems (C/C++) / Concurrency / Storage & Performance / Recovery / HA | PR #4913 adds only a shell testcase (`cbrd_26086.sh`) in `CUBRID/cubrid-testcases-private-ex`. Engine changes in paired PR `CUBRID/cubrid#8539` were already reviewed and `APPROVED` at head `dd7866c743` (`pr8539-rereview-dd7866c7.md`). |
