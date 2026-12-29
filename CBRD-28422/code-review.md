# Code Review Report — `CUBRID/cubrid#8852` & `CUBRID/cubrid-testcases-private-ex#5291` (`CBRD-28422`)

- **Analysis / Review Date**: `2026-12-29` (`Asia/Seoul`)
- **Engine PR**: [`CUBRID/cubrid#8852`](https://github.com/CUBRID/cubrid/pull/8852) (`develop` ← `CBRD-28422-prepare-state-under-mutex`, author `hornetmj`)
  - Base / Merge-base SHA: `90176ec7d8bfb6c908568c68662817f4a358111d`
  - Head SHA: `f9710c4a5fee05487c66b7490ce7a37979276150`
- **Paired Testcase PR**: [`CUBRID/cubrid-testcases-private-ex#5291`](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5291) (`develop` ← `tc/pr-8852`, author `hornetmj`)
  - Base / Merge-base SHA: `b4375234c836e34e8f42256a9501ecc04df6d630`
  - Head SHA: `6f450a983da74ef5fadd8b0664c78d597ea707a0`

---

## 1. Verdict and Follow-Up

| Target | Verdict | Blocking Findings | Minor (`P3`) / Pre-Existing Notes | Follow-Up Review Required | Formal GitHub Review |
| --- | --- | --- | --- | --- | --- |
| `CUBRID/cubrid#8852` | `no-confirmed-findings` | `0` (`P0:0`, `P1:0`, `P2:0`) | `1` pre-existing HA switch omission (`REC-01`), `1` pre-existing non-atomic read pattern (`CF-1`) | `no` | `APPROVE` |
| `CUBRID/cubrid-testcases-private-ex#5291` | `no-confirmed-findings` | `0` (`P0:0`, `P1:0`, `P2:0`) | `3` (`TC-01`, `TC-02`, `TC-03`) | `no` | `APPROVE` |

No defects introduced by PR `#8852` or PR `#5291` were confirmed within the inspected and tested scope. Follow-up review is not required (`no`). This result covers the reviewed snapshots and tested configurations and does not guarantee merge safety across untested configurations.

---

## 2. Confirmed Findings

None (`0` confirmed defects introduced by either PR).

---

## 3. Safety Facts and Effects Outside the Diff

### 3.1 Atomic `LOG_2PC_PREPARE` Append and State Transition

- **Changed behavior**: [`prior_lsa_next_record_internal`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/transaction/log_append.cpp#L926-L933) assigns `tdes->state = TRAN_UNACTIVE_2PC_PREPARE` while holding `log_Gl.prior_info.prior_lsa_mutex` in the same critical section that assigns the `LOG_2PC_PREPARE` LSA and updates `tdes->tail_lsa` / `tdes->undo_nxlsa`. [`log_2pc_prepare_global_tran`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/transaction/log_2pc.c#L1999-L2021) initializes `tdes->prepare_time` and `tdes->prepare_restored = false` before `prior_lsa_next_record`, and replaces the post-unlock assignment with `assert (tdes->state == TRAN_UNACTIVE_2PC_PREPARE)`.
- **Safety fact**: `logpb_checkpoint` acquires `TR_TABLE_CS` and `prior_lsa_mutex` while calling `logpb_checkpoint_trans` and appending `LOG_END_CHKPT`, so no checkpoint snapshot can record `tail_lsa == prepare_lsa` with `state == TRAN_ACTIVE` (nor `TRAN_UNACTIVE_2PC_PREPARE` with an older `tail_lsa`). `FI_TEST_LOG_2PC_PREPARE_HOLD` (`500003`) runs after releasing `prior_lsa_mutex`, `TR_TABLE_CS`, `LOG_CS`, and page latches, and `prior_lsa_next_record` has no error path that skips the state assignment; no concurrent thread (`killtran`, interrupt, unilateral abort, or shutdown) mutates `tdes->state` during the hold.
- **Hot-path performance**: `else if (node->log_header.type == LOG_2PC_PREPARE)` sits after the `LOG_MVCC_*` branch, adding zero instructions to hot MVCC DML records.
- **Evidence**: Level 4 (`shell/_06_issues/_26_2h/cbrd_28422/cases/cbrd_28422.sh` `one_round rollback` and `one_round commit` in `debug_gcc`) and Level 3 source trace.

### 3.2 Checkpoint Interleavings and `prepare_restored` Redo Guard

- **Changed behavior**: [`log_recovery_redo`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/transaction/log_recovery.c#L4256-L4261) skips `LOG_2PC_PREPARE` when `tdes->prepare_restored` is `true`.
- **Safety fact**: When `LOG_2PC_PREPARE` falls between `START_CHKPT` and `END_CHKPT` (or before `START_CHKPT` with `start_redolsa <= prepare_lsa`), `log_recovery_analysis` calls `log_2pc_recovery_analysis_info` at the end of analysis (`log_recovery.c:3241`) — after any post-checkpoint `LOG_COMMIT`, `LOG_ABORT`, or `LOG_COMMIT_WITH_POSTPONE` has already updated or freed `tdes` — restoring `gtrid`, `gtrinfo.info_data`, `mvccinfo.id`, locks, and setting `tdes->prepare_restored = true`. Skipping `LOG_2PC_PREPARE` in redo prevents a second `log_2pc_read_prepare` call, avoiding the `!MVCCID_IS_VALID (tdes->mvccinfo.id)` assertion failure in debug builds and duplicate lock acquisition / `gtrinfo.info_data` leaks in release builds.
- **Evidence**: Level 4 (`prepare_in_checkpoint_round` with `FI_TEST_LOG_MANAGER_CHECKPOINT_HOLD = 500002` in `debug_gcc`) and Level 3 interleaving analysis across all 6 checkpoint/commit/abort cases.

### 3.3 Interrupted Rollback of a Prepared Branch (`log_recovery_undo`, `tail_lsa`, and `LOG_2PC_PREPARE` Scan)

- **Changed behavior**:
  - [`log_recovery_undo`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/transaction/log_recovery.c#L5418-L5425) moves `LOG_2PC_PREPARE` out of the analysis-error abort group into a no-op skip (`break;`), matching runtime `log_rollback`. Coordinator records (`LOG_2PC_START`, `LOG_2PC_ABORT_DECISION`) stay in the error group.
  - [`log_rv_analysis_compensate`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/transaction/log_recovery.c#L1302) updates `tdes->tail_lsa` to `log_lsa` before advancing `log_lsa` past the record header.
  - [`log_2pc_recovery_analysis_record`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/transaction/log_2pc.c#L2785-L2793) adds `LOG_SYSOP_ATOMIC_START`, `LOG_DUMMY_OVF_RECORD`, `LOG_DUMMY_GENERIC`, `LOG_SUPPLEMENTAL_INFO`, `LOG_DUMMY_OOS_RECORD`, and `LOG_DUMMY_WSET_LABEL` to the skip group.
- **Safety fact**:
  - When a prepared branch enters `log_abort_local` (`TRAN_UNACTIVE_ABORTED`, held via `FI_TEST_LOG_MANAGER_ABORT_PREPARED_HOLD = 500004` without locks/latches) and is checkpointed before its first CLR, `log_recovery_undo` skips `LOG_2PC_PREPARE` and undoes all prior changes, and `logtb_clear_tdes` frees `tdes->gtrinfo.info_data` on completion.
  - Updating `tdes->tail_lsa` on `LOG_COMPENSATE` ensures subsequent recovery appends (`prior_lsa_start_append`), checkpoints (`logpb_checkpoint_trans`), and 2PC restore walks start at the latest CLR rather than reverting to `LOG_2PC_PREPARE` and double-undoing compensated records.
  - Adding `LOG_SYSOP_ATOMIC_START` and `LOG_DUMMY_*` / `LOG_SUPPLEMENTAL_INFO` lets `log_2pc_recovery_analysis_info` traverse past overflow-page deallocation undo records back to `LOG_2PC_PREPARE` while both `search_2pc_prepare` and `search_2pc_start` remain `true`.
- **Evidence**: Level 4 (`rollback_hold_round` and `rollback_twice_round` in `debug_gcc`) and Level 3 post-analysis `tail_lsa` consumer trace.

### 3.4 Relocated-Row Mid-Rollback `prev_version_lsa` Restoration

- **Changed behavior**: [`log_recovery_2pc_restore_tran_prev_versions`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/transaction/log_recovery.c#L3488-L3516) walks `undone_lsa` backward from `rec_header.prev_tranlsa` down to `home_lsa = compensate->undo_nxlsa` when encountering `LOG_COMPENSATE` for `RVHF_DELETE`, redirecting `next_lsa` to the undone `RVHF_DELETE` record right after `home_lsa`.
- **Safety fact**:
  - `heap_update_relocation` (`src/storage/heap_file.c:33747-33827`) logs `RVHF_UPDATE_NOTIFY_VACUUM` (`home_lsa`) immediately followed by `RVHF_DELETE` (`deleted_lsa`, with `prev_tranlsa == home_lsa`); `LOG_POSTPONE`, `LOG_REPLICATION_DATA`, and `LOG_SUPPLEMENTAL_INFO` only follow `RVHF_DELETE`.
  - `log_page` is a caller stack-allocated `LOG_PAGE` copy buffer filled via `logpb_fetch_page` -> `logpb_copy_page` (holding no page pins or latches). `rec_header` and `compensate->undo_nxlsa` are copied before any refetch.
  - Non-relocation `RVHF_DELETE` compensations and `undo_nxlsa == NULL_LSA` terminate cleanly and cannot falsely pair with earlier `RVHF_UPDATE_NOTIFY_VACUUM` records (`OID_EQ(&forward_oid, &state->deleted_oid)` + every earlier relocation update's own `RVHF_DELETE` overwrites `state->deleted_oid`). Because each interval `(D_i, C_i]` is skipped on the outer loop, total traversal is `O(N)`.
  - While the branch remains in doubt, MVCC snapshot readers follow `prev_version_lsa = deleted_lsa` to the `RVHF_DELETE` undo image, `old_fwd_oid` is already restored as `REC_NEWHOME` (not reusable), and resumed rollback later undoes `RVHF_UPDATE_NOTIFY_VACUUM` and `RVHF_INSERT_NEWHOME`.
- **Evidence**: Level 3 dual-reviewer independent path analysis (**coverage limit**: not replayed at runtime via `gdb` on `f9710c4a5fee`).

### 3.5 Fault Injection, Build Modes, and HA / Replication

- `FI_TEST_LOG_2PC_PREPARE_HOLD` (`500003`) and `FI_TEST_LOG_MANAGER_ABORT_PREPARED_HOLD` (`500004`) in [`fault_injection.h`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/base/fault_injection.h#L105-L106) and [`fault_injection.c`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/base/fault_injection.c#L90-L91) have unique IDs across all 49 `FI_TEST_*` constants, use linear lookup (`fi_code_item`), match `fi_handler_hold`'s `int *` contract, and compile cleanly across `SERVER_MODE`, `SA_MODE`, `CS_MODE`, and Linux `Release` (`-DNDEBUG -Werror` with `-Wno-unused` in `CMakeLists.txt:645-646`).
- **HA / Replication (`log_applier.c`, `replication.c`)**: Not affected. No log record layout, checkpoint format, or replication payload changed; `la_coordinator_dispatch_log_record` (`log_applier.c:11766-11945`) ignores `LOG_2PC_*`, `LOG_COMPENSATE`, and `LOG_SYSOP_ATOMIC_START` via `default: break;`.
- **Formatting & headers**: `indent 2.2.11`, `astyle 3.1`, and `memory_wrapper.hpp` placement pass with zero issues across all 6 files.

---

## 4. Coverage and Verification

### 4.1 Scope & Shared Challenges

- All 6 modified engine files (`+96/-6`) and both added testcase files (`+635/-0`: `shell/_06_issues/_26_2h/cbrd_28422/cases/cbrd_28422.sh` and `xa28422.c`) were inspected at their pinned snapshots.
- **Shared Challenge #1** (atomic `LOG_2PC_PREPARE` + `prior_lsa_mutex` + `prepare_restored` + checkpoint interleavings + FI hold lock freedom) and **Shared Challenge #2** (`log_recovery_2pc_restore_tran_prev_versions` backward `RVHF_DELETE` walk + relocated-row MVCC/vacuum/rollback safety) were independently verified by two reviewers (`Gemini Neon (High)` and `Gemini Hydrogen (High)`). Both cleared all invariants.

### 4.2 Checks Actually Run

| Check | Configuration / Target | Revision | Result |
| --- | --- | --- | --- |
| Local build & install (`just configure-build-and-install`) | `debug_gcc` (`SUPPORT_XA=true`, `WITH_CCI=true`) | `f9710c4a5fee` | Passed (`exit 0`, 6m33s) |
| Static analysis (`cubrid-static-check`) | `compile_commands.json` (`debug_gcc`), 6 changed C/C++ files | `90176ec7d8`..`f9710c4a5fee` | Exit 1 (`cppcheck`: 0 new, `CPD`: 0 new; 2 benign `clang-tidy` `bugprone-branch-clone`, 2 expected complexity increases) |
| TC rulebook (`cubrid-tc-rules-check`) | `shell/_06_issues/_26_2h/cbrd_28422/cases/cbrd_28422.sh` | `b4375234c8`..`6f450a983da7` | Passed (`0` errors, `19` warnings: 11 `commit-subject`, 8 `shell-sleep-no-comment`) |
| Focused shell attempt 1 (`cubrid-testkit` contained) | `shell/_06_issues/_26_2h/cbrd_28422/cases/cbrd_28422.sh` (`debug_gcc`) | `f9710c4a5fee` / `6f450a983da7` | Setup failed (`RUNNER_EXIT=255`: `ip: command not found` from restricted `PATH`) |
| Focused shell attempt 2 (`cubrid-testkit` contained) | `shell/_06_issues/_26_2h/cbrd_28422/cases/cbrd_28422.sh` (`debug_gcc`) | `f9710c4a5fee` / `6f450a983da7` | **Passed** (`RUNNER_EXIT=0`, `total=1`, `success=1`, `fail=0`, `cbrd_28422-1`..`17` OK in 252s) |
| GitHub Actions CI (`gh pr checks`) | `CUBRID/cubrid#8852` | `f9710c4a5fee` | All checks passed (`build (debug)`, `build (release)`, `test_medium`, `test_sql`, `test_sql_by_cci`, `test_shell`, `code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style`, `Check TC PRs`) |

### 4.3 Coverage Limits

- Local build/test covered `debug_gcc`; `release` build (`-Werror`) is evidenced by `gha-ci: build (release)` on `f9710c4a5fee` (not rebuilt locally).
- Relocated-row mid-rollback `prev_version_lsa` restoration (`log_recovery.c:3488-3516`) is verified at Evidence Level 3 (not runtime-replayed with `gdb`).
- Pre-existing HA `LOG_DUMMY_HA_SERVER_STATE` gap (`REC-01`) is verified at Evidence Level 3 (not executed in an HA cluster).

---

## 5. Pre-Existing Notes, Minor Improvements, and Dropped Candidates

### 5.1 Pre-Existing Observations on `CUBRID/cubrid` (Non-Blocking / Outside PR Scope)

1. **`REC-01` — `log_2pc_recovery_analysis_record` omits `LOG_DUMMY_HA_SERVER_STATE` ([`log_2pc.c:2785-2841`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/transaction/log_2pc.c#L2785-L2841), Evidence Level 3)**:
   - Out of 43 active `LOG_RECTYPE` values, 41 are handled in `log_2pc_recovery_analysis_record`; `LOG_DUMMY_HA_SERVER_STATE` (enum 44) is the only active type still missing (all other recovery/rollback switches handle it).
   - If an XA client with a prepared branch is the last normal client (`logtb_count_clients == 1`) disconnecting while `ha_Server_state == HA_SERVER_STATE_TO_BE_STANDBY`, `xboot_unregister_client` (`src/transaction/boot_sr.c:3601,3624`) invokes `css_check_ha_server_state_for_client(thread_p, 2)` -> `css_transit_ha_server_state` (`src/connection/server_support.c:1543`) -> `log_append_ha_server_state` (`src/transaction/log_manager.c:3566-3585`) while `thread_p->tran_index` still points to the prepared branch's `tdes`. This appends `LOG_DUMMY_HA_SERVER_STATE` after `LOG_2PC_PREPARE`; after a checkpoint and restart (with `start_redolsa > prepare_lsa`), `log_2pc_recovery_analysis_record` hits `default:` (`ER_LOG_PAGE_CORRUPTED`) and stops before reaching `LOG_2PC_PREPARE`.
   - This is a pre-existing HA gap rather than a defect introduced or exposed by PR `#8852`; adding `case LOG_DUMMY_HA_SERVER_STATE:` to the new skip group in `log_2pc.c:2785-2793` would close it in one line if desired.
2. **`CF-1` — Non-atomic `tdes->state` / `prepare_time` read in `xlog_2pc_get_pack_global_tran_info` ([`log_2pc.c:4160,4228-4240`](https://github.com/CUBRID/cubrid/blob/f9710c4a5fee05487c66b7490ce7a37979276150/src/transaction/log_2pc.c#L4160), Evidence Level 3)**:
   - `cubrid tranlist --global` reads `tdes->state`, `tdes->prepare_time`, and `tdes->prepare_restored` under `TR_TABLE_CS_ENTER_READ_MODE` + `log_2pc_gtrinfo_lock` without `prior_lsa_mutex` or acquire/release atomics. Safe on x86-64 TSO (`prior_lsa_mutex` acts as a compiler barrier), though a formal C++17 data race (TSan) and lacking acquire ordering on weakly-ordered architectures (ARM64).
3. **Unrelated pre-existing issues observed during inspection (Evidence Level 2)**:
   - `src/transaction/log_2pc.c:2837`: `#if defined(CUBRID_DEBUG)` branch references undeclared `log_rec->type` instead of `record_type`.
   - `src/transaction/log_2pc.c:2936`: `log_2pc_recovery_analysis_info` frees `ack_list` inside the loop without resetting `ack_count` / `size_ack_list`.
   - `src/transaction/log_2pc.c:1932-1946`: `log_2pc_prepare_global_tran` does not call `log_2pc_release_prepared_slot` if `log_2pc_log_saved_spaces` or `logtb_tran_log_unique_stats_for_2pc` fails.

### 5.2 Non-Blocking `P3` Improvements on `CUBRID/cubrid-testcases-private-ex#5291`

1. **`TC-01` (`cbrd_28422.sh:521-533`)**: `rollback_twice_round` starts `xa28422 rollback` without an FI hold, waits for `(ABORTED)`, runs `insert into u values (1)`, and kills `cub_server`. Theoretically sensitive on very fast hardware if rollback finishes before `csql` commits or if `xkill_pid` lands before `v`/`s` undo logs `LOG_SYSOP_ATOMIC_START`; observed passing in local `debug_gcc`, CI `optdebug`, and the author's `release` runs (10/10 OK), and intentionally avoids FI holds so release builds can exercise the path.
2. **`TC-02` (`cbrd_28422.sh:118-126,464-475`)**: Background `;checkpoint` PID `cpid` in `prepare_in_checkpoint_round` is not cleaned up in `do_cleanup` on early `abort_test` paths or cleared after `wait $cpid`.
3. **`TC-03` (`cbrd_28422.sh:204,211,260,264,279,290,297,304,331`)**: `cubrid-tc-rules-check` flagged 8 `shell-sleep-no-comment` warnings (`sleep` loops/delays without `#` rationale or `wait_until`) and 11 historical `commit-subject` warnings (0 errors; `commit-subject` is resolved at squash-merge by the PR title / `<!-- squash-message -->` without rewriting pushed history); at line `331`, `one_round` uses `return` on `xa recover` mismatch instead of `abort_test`, cascading into `one_round commit 2`.

### 5.3 Dropped Candidates

- **Static check (4 dropped)**: 2 `clang-tidy` `bugprone-branch-clone` (`log_2pc.c:3172` untouched `#ifndef CCI_XA` switch; `log_recovery.c:5399` intentional `LOG_2PC_PREPARE` comment separation) and 2 `lizard` complexity increases (from 6 `case` labels and the `RVHF_DELETE` walk).
- **Systems / Build (1 dropped)**: leaving `hold_seconds` outside `#if !defined(NDEBUG)` (benign on Linux builds with `-Wno-unused`).
- **Testcase (1 dropped)**: `TC-04` missing `argc < 3` check in `xa28422.c:14-18` (unreachable from `cbrd_28422.sh`).
