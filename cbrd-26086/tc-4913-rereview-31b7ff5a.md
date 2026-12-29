# Re-review of CUBRID/cubrid-testcases-private-ex#4913 (CBRD-26086) at `31b7ff5a2c`

- **Review date (`Asia/Seoul`):** `2026-12-29`
- **PR:** [CUBRID/cubrid-testcases-private-ex#4913](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4913) (`[CBRD-26086] Add a shell TC: server start and stop remove the temporary volume files a crash left behind a gap in their numbers, and keep other {dbname}_t{N} files`, author `app/cubrid-tc-sync-bot`, TC author `hornetmj`, `develop` ← `tc/pr-8539`)
- **Jira:** [CBRD-26086](https://jira.cubrid.org/browse/CBRD-26086) (Type: `Refactoring`, Planned Version: `guava`)
- **Paired engine PR:** [CUBRID/cubrid#8539](https://github.com/CUBRID/cubrid/pull/8539) (`APPROVED` at head `dd7866c74321808af1b3e78b033bf75f4b0ca98b`; see [pr8539-rereview-dd7866c7.md](pr8539-rereview-dd7866c7.md))
- **Pinned Snapshot:**
  - `base_sha` = `1b098ce428dcffbb5ef7d59594b891656064e6f4`
  - `merge_base_sha` = `1b098ce428dcffbb5ef7d59594b891656064e6f4`
  - `head_sha` = `31b7ff5a2cbe99dcf44945296f659f77b15a2369`
  - Comparison: `git diff --no-ext-diff --binary --full-index 1b098ce428dcffbb5ef7d59594b891656064e6f4 31b7ff5a2cbe99dcf44945296f659f77b15a2369 --` (`shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh`, `+201/-0`, patch SHA-256 `463e7ccf611cb1c2c25166b39543f0d80abb73d92a11a311de99088f2d3f6adf`)
- **Prior approved snapshot (preserved separately):** [tc-4913-review.md](tc-4913-review.md) (`0785e219c1fdddc45db71bbca3529446142a8114`, 2026-12-02, `no-confirmed-findings`, `APPROVE`)

**Goal & main result:** Re-review PR #4913 after updates pushed since the prior `APPROVED` snapshot (`0785e219c1` → `31b7ff5a2c`): addressing prior review remarks (`N-1`, `N-2`, and `@vimkim`'s Case 4 setup guard), adding Case 5 (`deletedb` gap cleanup per `@YeunjunLee`), moving the TC to `shell/_40_guava/cbrd_26086/`, and merging `develop` (`1b098ce428dc`). All delta changes are verified, `cubrid-tc-rules-check` passes with zero errors, and `gha-ci` `test_shell` (run `51803356822`, shard `36`) passed on the exact TC head `31b7ff5a2c` paired with engine PR #8539 (`dd7866c743`). Zero blocking defects remain.

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed defects (`P0`/`P1`/`P2`/`P3`) | `0` |
| Non-blocking minor notes | `3` (`N-R1`, `N-R2`, `N-R3`) |
| Follow-up review required | **no** |
| Formal GitHub review event | `APPROVE` |
| Coverage | Complete for the delta and full TC at `31b7ff5a2c`; see [tc-4913-coverage-31b7ff5a.md](tc-4913-coverage-31b7ff5a.md). |

## Delta since prior `APPROVED` snapshot (`0785e219c1` → `31b7ff5a2c`)

1. **[`41be96a2d3`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/41be96a2d3a3d340255c18df1d0281da66e6aabb) (N-1 & N-2 fixes):**
   - Moved `mkdir -p ${tv_dir}` into `new_db()` right after `rm -rf` and before `cubrid_createdb` / `start_server` (`cbrd_26086.sh:78-82`), removing the ineffective `mkdir` lines in Case 3 (`N-1` resolved).
   - Added the Case 4 crash-range headerless file sub-case: after `crash_server`, writes 1 MiB of zeros to `${dbdir}/${db_name}_t32766`, checks `[ ! -e ${dbdir}/${db_name}_t32766 ]` after `start_server`, and cleans up `_t32766` with `rm -f` (`cbrd_26086.sh:164-173`, `N-2` resolved).
2. **[`ef518f3281`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/ef518f3281c7e0f51980ed5153d898ea256c43b6) (Case 4 setup guard & header cleanup):**
   - Added `[ -f ${dbdir}/${db_name}_t32766 ] || write_nok "case 4: setup, no header-less _t32766"` (`cbrd_26086.sh:165`) right after `dd`, addressing `@vimkim`'s review comment so a failed `dd` cannot vacuously pass `[ ! -e ... ]`.
   - Removed the blank line between `#!/bin/bash` and `:<<'DESCRIPTION'` (`cbrd_26086.sh:1-2`), matching `shell/rules/writing-rules.md#script`.
3. **[`3e8ce1a24b`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/3e8ce1a24bc56fc40e93a2642fa870f37bd0ced1) (Case 5 `deletedb` gap cleanup & log split):**
   - Added Case 5 (`cbrd_26086.sh:182-194`) per `@YeunjunLee`'s suggestion: starts `db26086` with `temp_volume_path=${tv_dir}`, creates two temp volumes (`_t32766`, `_t32765`), runs `crash_server`, removes `_t32766` to form a gap, checks setup `[ "$left" = "${db_name}_t32765 " ]`, runs `cubrid deletedb ${db_name}` without starting the server, and verifies `[ -z "$left" ]` (covering JIRA A/C 6).
   - Verified against engine source: `change_db_parameter` writes `temp_volume_path=${tv_dir}` into `[common]` in `$CUBRID/conf/cubrid.conf`, which `deletedb` (`util_sa.c:888-948`) loads via `boot_remove_all_volumes` (`boot_sr.c:5530`, `sysprm_load_and_init(NULL, NULL, SYSPRM_LOAD_ALL)`), and `logpb_delete` does not prompt on stdin when no backup exists. The trailing `cubrid deletedb ${db_name}` cleanup (`cbrd_26086.sh:197`) runs safely through CTP's `cubrid` wrapper (`do_check_more_errors` runs first and the non-zero exit on the already-deleted DB does not write a NOK).
   - Split the second `addvoldb` output in `gap_case()` into `addvol2.log` (`cbrd_26086.sh:106-120`) and cleans up both `addvol.log` and `addvol2.log`.
4. **[`1b43bd3784`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/1b43bd3784dff12155b39989f0bb73986acc830a) (directory placement per rulebook):**
   - Moved `shell/_06_issues/_26_1h/cbrd_26086/cases/cbrd_26086.sh` to [`shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/31b7ff5a2cbe99dcf44945296f659f77b15a2369/shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh). Verified against JIRA `CBRD-26086` (`Type: Refactoring`, empty `Fix Version/s`, `Planned Version/s: guava`) and `shell/rules/writing-rules.md#place-and-files`.
5. **[`31b7ff5a2c`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/31b7ff5a2cbe99dcf44945296f659f77b15a2369) (`develop` merge):**
   - Merged `develop` (`1b098ce428dc`); `git diff --name-status 1b098ce428dc 31b7ff5a2c` shows only `A shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh`.

## Confirmed findings

None (`0` `P0`, `0` `P1`, `0` `P2`, `0` `P3`).

## Non-blocking minor notes

1. **`N-R1` (`cbrd_26086.sh:54`, rulebook warning):** `sleep 1` inside `crash_server`'s bounded 60-second loop triggers `cubrid-tc-rules-check` warning `shell-sleep-no-comment`. Adding an inline `#` comment explaining the 1-second poll interval (or switching to `wait_until 60 eval ...`) would clear the warning.
2. **`N-R2` (`cbrd_26086.sh:188-193`, Case 5 flow):** If `crash_server` fails or `[ "$left" = "${db_name}_t32765 " ]` writes NOK, Case 5 still runs `cubrid deletedb` and the final `[ -z "$left" ]` check rather than skipping them. Harmless to CTP verdicts because `.result` already records the setup NOK.
3. **`N-R3` (PR title):** The PR title (`...server start and stop remove...`) does not mention `deletedb` added in Case 5, though the `<!-- squash-message -->` block accurately documents `deletedb` and Cases 1–5.

## Safety facts and effects outside the diff

| Safety fact | Owner | Evidence | Level | Result |
|---|---|---|---|---|
| Original bug path preserved across Cases 1, 3, and 5 (17 total verdicts) | Coordinator | `cbrd_26086.sh:87-121,176-194`; author measurements in PR body (`5c0d95ac1747` optdebug: `OK 17/17`; pre-fix `develop` `3396d4dee339` debug: `NOK 7/17`); `boot_sr.c` source check | 4 | Holds |
| Case 4 setup guard fails closed if `dd` fails and preserves `_t100`/`_t200`/`_lgat` checks | Coordinator | `cbrd_26086.sh:152-173` | 3 | Holds |
| Case 5 `deletedb` reads `temp_volume_path` from `[common]` and deletes non-interactively | Coordinator | `CTP/shell/init_path/init.sh:935-945`; `boot_sr.c:5530`; `util_sa.c:888-948`; `gha-ci` run `51803356822` shard 36 `PASS` | 4–5 | Holds |
| Rulebook compliance and shell syntax | Coordinator | `bash -n` (`rc=0`); `cubrid-tc-rules-check` (`PASS`, `error: 0`, `warning: 8`) | 4 | Holds |

## Coverage and verification

See [tc-4913-coverage-31b7ff5a.md](tc-4913-coverage-31b7ff5a.md).

**Checks run and CI evidence at pinned `31b7ff5a2c`:**

| Check | Result | Notes |
|---|---|---|
| `bash -n shell/_40_guava/cbrd_26086/cases/cbrd_26086.sh` | **pass** (`rc=0`) | Valid shell syntax. |
| `cubrid-tc-rules-check --repo ... --branch HEAD --base 1b098ce428dcffbb5ef7d59594b891656064e6f4 --json` | **pass** (`error: 0`, `warning: 8`) | 7 historical `commit-subject` warnings on already-pushed commits + 1 `shell-sleep-no-comment` warning at line 54 (`N-R1`). |
| `gha-ci` `test_shell` ([run `51803356822`](https://github.com/CUBRID/cubrid/actions/runs/51803356822), shard `36`, `linux_shell_64bit_optdebug.xml`, `testcase[82]`) | **pass** (`PASS`, completed `2026-12-25T15:44:19Z`) | Executed on engine PR #8539 merge commit `05cb3fccb50e` (head `dd7866c743`) with TC head `31b7ff5a2c`. The sole `test_shell` failure in that run (`shard 31`) was the strict-flaky `_06_partition_extend.sh` (`CUBRIDQA-1821`). |
| Open review threads check | **1 open thread** | `#discussion_r5068541183` (Case 4 `_t32766` setup check requested by `vimkim`, implemented by `hornetmj` at line 165; left open for `vimkim` to resolve per thread-ownership policy). |

**Limitations:** No separate local CTP build/run was executed in this re-review pass; runtime pass evidence rests on the pinned `gha-ci` `test_shell` execution (`51803356822`, shard `36`) plus the author's recorded `OK 17/17` (optdebug `5c0d95ac1747`) and `NOK 7/17` (pre-fix develop `3396d4dee339`) measurements and source verification.

**PR movement check:** Base (`1b098ce428dcffbb5ef7d59594b891656064e6f4`) and head (`31b7ff5a2cbe99dcf44945296f659f77b15a2369`) remained unchanged through report generation.

## Budget accounting

- **Mode:** Bounded default; no user-supplied absolute ceiling and no harness-enforced hard cap (overshoot possible, disclosed).
- **Agents:** Single coordinator pass (no subagents launched for this 1-file shell TC delta re-review).
- **Usage telemetry:** Per-session token telemetry is unavailable from the harness (disclosed).

## Local archive provenance

Local patch, rulebook JSON, manifest, coverage, and draft comments are stored outside Git at `/tmp/cubrid-tc-pr-4913-rereview-31b7ff5a2c/`.
