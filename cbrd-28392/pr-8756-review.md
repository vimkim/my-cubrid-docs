# Review: CUBRID/cubrid#8756 — mark the steps of `logpb_backup` with step comments

Review goal: check that the new and rewritten comments in `logpb_backup` match the code's
control flow and error paths. Also check that no code changed and that GNU indent leaves the
file unchanged.

**Result: no confirmed findings.** The change touches comments only. The code tokens are
identical to base once comments are stripped. GNU indent 2.2.11 with the CI options leaves the
head file unchanged. Every factual claim in the new comments was traced against the code at the
pinned head and holds. Follow-up review required: **no**.

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#8756](https://github.com/CUBRID/cubrid/pull/8756) (author hornetmj), `develop` ← `CBRD-28392-backup-step-comments` |
| Base SHA | `198cf45073831ea0a308a0d1506a8fc609dc2300` (= merge base) |
| Head SHA | `90e6ae0205c44a3058b1bdfa96834db583c454af` |
| Comparison | `git diff 198cf45073831ea0a308a0d1506a8fc609dc2300 90e6ae0205c44a3058b1bdfa96834db583c454af` |
| Patch | 1 file, `src/transaction/log_page_buffer.c` +48/−10; local diff sha256 `2082fac43a09730329e3b495cc8c16b096ec6e8e2dd7cce493f2d10f4b2913e1` (same hunks as the cubrid-review-flow `diff.patch`; only the hunk-header context differs) |
| Snapshot | 2026-12-03 (Asia/Seoul); remote head and base rechecked before finishing |
| Verdict | `no-confirmed-findings` |

## Verdict and follow-up

- Verdict: `no-confirmed-findings`. Coverage of the single changed path is complete.
- Follow-up review required: **no**. No material unverified risk remains. The change cannot alter
  behavior: the compiled token stream is identical, and only `__LINE__` values move.
- Merge readiness is not assessed here. The PR approval gate and TC Merge Gate apply separately.

## Confirmed findings

None.

## Mechanical checks (behavior preservation)

| Check | Command | Result |
|---|---|---|
| Comment-stripped token stream, base vs head | `git show <sha>:src/transaction/log_page_buffer.c \| gcc -x c++ -std=c++17 -fpreprocessed -dD -E -P - \| tr -s ' \t\n' ' '`, then `md5sum` and `cmp` | Both `cff052539394e97e248542147e8c0847`; `cmp` reports identical. This matches the md5 the author reported. |
| GNU indent (CI `codestyle.sh`: `indent -l120 -lc120`, GNU indent 2.2.11 as pinned in `.github/workflows/check.yml`) | Run on a copy of the head file, then `diff` | Empty diff (exit 0) |
| CI style jobs at head | `gh pr checks 8756` | `code-style` pass, `pr-style` pass |

No build or runtime test was run. The token streams are identical, so a build or test cannot
reveal a behavior difference that the token comparison misses.

## Comment-by-comment verification

Source: `src/transaction/log_page_buffer.c` at head `90e6ae0205`. The fileio helpers are in
`src/storage/file_io_backup.c` at the same SHA.

| Comment (head line) | Claim | Code evidence | Result |
|---|---|---|---|
| Header, `skip_activelog` (8276) | must be 0; active log always backed up | `assert (!skip_activelog)` at Step 7; the active log is copied unconditionally in Step 8 | Holds |
| Header, `sleep_msecs` (8277) | per-1 MB throttle, server only, 0 → `io_backup_sleep_msecs` | `fileio_read_backup` (file_io_backup.c ~2694–2730): `#if defined(SERVER_MODE)`, priority 1 session value, priority 2 `PRM_ID_IO_BACKUP_SLEEP_MSECS`, scaled by `ONE_M / io_page_size` | Holds (see wording note W1) |
| Header, `separate_keys` (8278) | keys file copied to a separate file | Step 7 `tde_copy_keys_file (separate_mk_path, …)`; the loop skips `LOG_DBTDE_KEYS_VOLID` | Holds |
| Header (8280–8281) | log header records the backup only in Step 10; every error after Step 1 jumps to `error:` | Only three `return`s: Step 1 duplicate (direct return), success, and `error:` (9104). `logpb_set_backup_info_in_header` is called only after `logpb_update_backup_volume_info` in Step 10 | Holds |
| Step 1 (8335) | server only; Step 12 and `error:` clear the flag | `#if defined (SERVER_MODE)`; `backup_in_progress = false` in both cleanup blocks | Holds |
| Step 2 (8351) | mount keys, open session, read workers server only | `fileio_mount`, `fileio_initialize_backup`, `logpb_create_backup_read_worker_pool` under `SERVER_MODE` | Holds |
| Step 3 (8398) | server-only wait for checkpoint and no-logging index build, leaving LOG_CS while sleeping; block checkpoints; both modes read checkpoint LSA and log end; leave LOG_CS | Both wait arms call `LOG_CS_EXIT` before `thread_sleep`/`goto loop`; `run_nxchkpt_atpageid = NULL_PAGEID`; `chkpt_lsa` and `log_get_prior_lsa` are outside the `#if` | Holds |
| Step 4 (8489) | incremental starts at the lower level's LSA | level 1 ← `bkup_level0_lsa`, level 2 ← `bkup_level1_lsa` | Holds |
| Step 5 (8534) | read bkupinfo; if previous backup of this level is in the same location, delete this level and higher after asking | `fileio_read_backup_info_entries`; same-path check; `logpb_remote_ask_user_before_delete_volumes`; `fileio_remove_all_backup (backup_level)` loops `level .. UNDEFINED-1` | Holds (see wording note W2) |
| Step 6 (8638) | verbose header | `if (session.verbose_fp)` block | Holds |
| Step 7 (8722) | header, then keys, volinfo, perm volumes in order | `fileio_start_backup` writes the header (`fileio_write_backup_header`); volid order −6 keys, −5 volinfo, −4/−3 skipped, −2 → 0.. (`log_volids.hpp`) | Holds |
| Step 7 | `bkup_in_progress` once the loop copied its first volume; a failed keys copy counts | `bkup_in_progress = true` (8821) runs only on non-`continue` iterations; a keys copy error falls through (`volid != LOG_DBTDE_KEYS_VOLID`) | Holds |
| Step 7 | error then removes only this backup's volumes | `fileio_abort_backup (…, true)` unformats `bkup.vlabel`, then `fileio_remove_all_backup (level)` reads the name cache. The cache for levels ≥ `backup_level` is cleared at the end of Step 5 (`fileio_clear_backup_info_level`, which clears `i >= level`). New units are added at file_io_backup.c 1018 and 4833 | Holds |
| Step 7 | separate keys file not removed; error after `fileio_start_backup` but before `bkup_in_progress` leaves the first unit | Nothing unlinks `separate_mk_path`. With `false`, `fileio_abort_backup` only dismounts. `fileio_start_backup`'s own failure calls `fileio_abort_backup (…, true)` | Holds |
| Loop, info volumes (8778) | log info copied in Step 8; bkupinfo not copied, rewritten in Steps 8 and 10 | `fileio_backup_volume (log_Name_info, …)` in Step 8; bkupinfo is only written by `logpb_update_backup_volume_info` (Steps 8 and 10); no reference in `file_io_backup.c` | Holds |
| Loop, active (8785) | copied after the loop (Step 8); go to first data volume | `volid = LOG_DBFIRST_VOLID; continue;` | Holds |
| Step 8 (8826) | flush, choose and pin archives (pin server only), log info, bkupinfo, active, `end_time` and next-second wait; every error exits LOG_CS before `goto error` | All three in-CS error arms call `LOG_CS_EXIT` first; `backup_first_arv_num_needed` is set under `SERVER_MODE` | Holds |
| Step 9 (8997) | outside LOG_CS, copy archives chosen in Step 8 | `LOG_CS_EXIT` precedes; `logpb_backup_needed_archive_logs` | Holds |
| Step 10 (9015) | finish, stop workers (server), final bkupinfo, record in header = success point | Same order. `fileio_finish_backup` does not free `bkuphdr` or the cache, so a later `error:` still removes this backup's units | Holds |
| Rewritten comment (9034) | every error path above (after Step 1) leaves through `error:` before the header records | Same evidence as the function header | Holds; it also removes the old wrong claim that every path removes all backup volumes of the level |
| Step 11 (9046) | `-r` archive removal, verbose footer | `delete_unneeded_logarchives`; `-r` = `BACKUP_REMOVE_ARCHIVE_S` (`utility.h`) | Holds |
| Step 12 (9081) | `false` keeps the volumes; server-only checkpoint resume and flag clear; `error:` does the same, stops workers, removes this backup's volumes when `bkup_in_progress` | Success and `error:` blocks match, apart from the conditional `run_nxchkpt_atpageid` restore in `error:` | Holds |

### Optional wording notes (not defects, not blocking)

- **W1** `sleep_msecs` says "per 1MB of *data volume* read". The throttle in `fileio_read_backup`
  applies to every volume except the active log and archives. That includes the keys file,
  volinfo and the log info volume. Those files are small, so the description is accurate in
  practice.
- **W2** Step 5 omits that the deletion runs only when the destination is not a device
  (`session.bkup.dtype != FILEIO_BACKUP_VOL_DEVICE`).

Neither note changes how a reader follows the steps. Both are left to the author.

## Safety facts and effects outside the diff

- Changed behavior: none. The compiled token stream is identical, so no caller or recovery
  path can observe a difference. Only `__LINE__` values in error logs shift.
- Pre-existing defects that the author disclosed in the PR remarks (outside this change) were
  confirmed by reading:
  - A read worker pool creation failure (server) jumps to `error:` with `error_code == NO_ERROR`.
  - A `bkupinfo` `fopen` failure after a passing `access` does the same.
  In both cases `logpb_backup` returns `NO_ERROR` after a failure. The author plans to address
  this in later CBRD-28392 PRs.

## Coverage

| Path / invariant | Reviewer | Evidence | Result | Remaining |
|---|---|---|---|---|
| `src/transaction/log_page_buffer.c` — no code change | Coordinator | Token-stream md5 and `cmp` | Identical | None |
| Same — GNU indent conformance | Coordinator | indent 2.2.11 `-l120 -lc120` diff; CI `code-style` | No diff; pass | None |
| Same — comment accuracy vs control flow and error cleanup | Coordinator | Full read of `logpb_backup` at head plus `fileio_abort_backup`, `fileio_start_backup`, `fileio_finish_backup`, `fileio_remove_all_backup`, `fileio_clear_backup_info_level`, `fileio_read_backup` | All claims hold | None |
| Concurrency / recovery / HA | n/a | Comment-only change; identical tokens | Not applicable | None |

Independent second challenge: not run. Comment accuracy has no runtime risk, and the
behavior-preservation fact was established mechanically.

## Budget accounting

- Mode: default bounded. The kickoff asked for a direct review without subagent fan-out because
  the change is small.
- Agents: 0 specialists; coordinator only. No hard cap was enforced, and token usage was not measured.
- No build or long tests were run, to share the slot with other review Spaces.
