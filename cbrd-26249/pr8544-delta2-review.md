# Second delta code review — CUBRID/cubrid#8544 (`[CBRD-26249]`) at `244559bbd7`

- **Review date (`Asia/Seoul`):** 2026-12-11
- **Jira:** [CBRD-26249](https://jira.cubrid.org/browse/CBRD-26249) · earlier reports: [pr8544-review.md](pr8544-review.md) (full, `e54b7611e6`), [pr8544-delta-review.md](pr8544-delta-review.md) (first delta, `8fe6fdcb37`; GitHub `APPROVE` at `7d49f6924a`)
- **Goal:** decide whether the changes since the approved head `7d49f6924a` add a defect to stand-alone `cubrid delvoldb`.
- **Verdict:** **`no-confirmed-findings`** of blocking severity. There is one confirmed **P3** (non-blocking) finding, `F4`, and some nits. `Follow-up review required: no`. GitHub review: `APPROVE`.

**Main result.** The delta does what its commits say. `RVDK_UNLINK_VOLUME` replaces the generic `RVPGBUF_FLUSH_PAGE` undo, so a rolled-back deletion writes the restored link of the previous volume before `boot_Db_parm` is written back. With the double write buffer (DWB) off, that write is also fsynced (traced). With the DWB on in stand-alone (SA) mode, `dwb_synchronize` makes the DWB file durable but does not fsync the data volume. The cause is in unchanged `develop` code. The link is then on disk only as a buffered write until shutdown. A process crash is unaffected; an OS crash or power loss inside that short window can leave a database that refuses to restart (`F4`, P3). The early `ER_LOG_RESTORE_INCOMPLETE` refusal, the prompt changes, the password masking, the renumbering and the message catalogs are correct. The PR's TC `cbrd_26249` passed 49/49 checks locally on a debug build, and passed in CI at the exact engine and TC pair.

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#8544](https://github.com/CUBRID/cubrid/pull/8544) (`hornetmj`, `CBRD-26249-delvoldb-last` → `develop`) |
| Comparison | `git diff --binary dd84074ab80659cbc9300d01b36803c032a7a06c 244559bbd7bd356be3f59ec6816c0f6625d6d34a` (36 files, `+1489/-263`, sha256 `86b86469d16c400b2ba29b65dc1bd005e795df5ce4136b88eeda29588cb54991`) |
| Base = merge base | `dd84074ab80659cbc9300d01b36803c032a7a06c` |
| Head | `244559bbd7bd356be3f59ec6816c0f6625d6d34a` |
| Approved snapshot | head `7d49f6924ab271ea43c3d0aae604dbcf530a979e`, PR base `99543660deb87be2f7b095a6b5d343837bc16251` |
| Delta method | interdiff of the PR patch at the approved snapshot and at this head, then reading each non-merge commit |
| Delta commits | `55a18493db` (mask password), `c32feb8e6f` (prompts), `9f0a08de5c` (`disk_unlink_volume`, `RVDK_UNLINK_VOLUME`), `e72841f350` (checkpoint error, invalidate before cache removal), `cb63cadafd` (early restore-incomplete refusal), `98f6e112ed` (leftover-file message), `0bae309597` (contrib locales), `c62241e084` (code style); merges `31150f2d65`, `11980a9eac`, `3142595acb`, `244559bbd7` |
| Renumbering by `develop` merges | `RVDK_DELETE_VOLUME` 146→150, new `RVDK_UNLINK_VOLUME` 151 (`develop` took 146–149); `ER_DISK_CANNOT_DELETE_VOLUME` −1423→−1434, `ER_LAST_ERROR` −1435 |
| Linked TC PR | [CUBRID/cubrid-testcases-private-ex#4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918) at `04e2e546309f`, reviewed in [tc-4918-delta-review.md](tc-4918-delta-review.md) |

Several interdiff "moves" are only line offsets from the `develop` merges. They were checked against the head: `disk_rv_finish_pending_delete_volume` stays in `disk_rv_redo_dboutside_newvol`, `disk_rv_complete_delete_volume` stays after `boot_reset_db_parm` in `log_recovery`, and `boot_dbparm_delete_last_volume` and `logpb_reset_backup_lsa` are unchanged.

## Findings

### F4 (P3, non-blocking): in SA mode with the DWB on, `dwb_synchronize` does not fsync the volume whose link changed

- **Location:** [`disk_unlink_volume`](https://github.com/CUBRID/cubrid/blob/244559bbd7bd356be3f59ec6816c0f6625d6d34a/src/storage/disk_manager.c#L2727-L2746) and [`disk_rv_undo_unlink_volume`](https://github.com/CUBRID/cubrid/blob/244559bbd7bd356be3f59ec6816c0f6625d6d34a/src/storage/disk_manager.c#L3087-L3108). Both rely on `dwb_synchronize` and say the link "must reach the disk" before the file is removed or before `boot_Db_parm` is restored.
- **Root cause, in unchanged `develop` code:**
  - [`dwb_write_block`](https://github.com/CUBRID/cubrid/blob/244559bbd7bd356be3f59ec6816c0f6625d6d34a/src/storage/double_write_buffer.cpp#L2108) counts the pages per volume only under `#if defined (SERVER_MODE)`.
  - So in SA mode, [`dwb_flush_block`](https://github.com/CUBRID/cubrid/blob/244559bbd7bd356be3f59ec6816c0f6625d6d34a/src/storage/double_write_buffer.cpp#L2364-L2404) skips every volume as "flushed by helper".
  - [`dwb_flush_force`](https://github.com/CUBRID/cubrid/blob/244559bbd7bd356be3f59ec6816c0f6625d6d34a/src/storage/double_write_buffer.cpp#L3756) still reports `all_sync = true`, so [`dwb_synchronize`](https://github.com/CUBRID/cubrid/blob/244559bbd7bd356be3f59ec6816c0f6625d6d34a/src/storage/double_write_buffer.cpp#L2877) skips its `fsync (vol_fd)` fallback.
  - Volumes are opened `O_RDWR`, without `O_SYNC` or `O_DSYNC`.
- **Executed evidence (level 4).** The commands are under [Checks run](#checks-run). The traces were taken on a debug build of the head with three volumes, deleting volume 2 (previous volume 1).

  | Path | DWB | Order traced |
  |---|---|---|
  | Forward `delvoldb -S` | on | write of header page `1\|0` (cut link), then write of `boot_Db_parm` page `0\|129`, then `unlink(dvs_x002)`, then fsync of `dvs_x001` only at shutdown |
  | Forward `delvoldb -S` | off | write `1\|0`, **fsync `dvs_x001`**, write `0\|129`, write `1\|0`, **fsync `dvs_x001`**, then `unlink` |
  | Restart undo after FI 100003 | on | DWB write + fdatasync, write `1\|0` (restored link), DWB write + fdatasync, write `0\|129` (restored parm); fsync of `dvs_x001` only at the end |
  | Restart undo after FI 100003 | off | write `1\|0`, **fsync `dvs_x001`**, write `0\|129` |

- **What is safe.**
  - A process crash, including every fault-injection case, is safe. The page cache keeps the issued writes, and the write of the link is always issued before the dependent step.
  - The DWB file holds a durable copy of each page before the page is written to its volume.
- **What is not.** An OS crash or power loss after the dependent step and before the shutdown fsync can persist the volume files out of order. Restart reads `boot_Db_parm` from volume 0 and walks the links ([`boot_find_rest_permanent_volumes`](https://github.com/CUBRID/cubrid/blob/244559bbd7bd356be3f59ec6816c0f6625d6d34a/src/transaction/boot_sr.c#L1065-L1131)) **before** DWB recovery ([boot_sr.c:2475](https://github.com/CUBRID/cubrid/blob/244559bbd7bd356be3f59ec6816c0f6625d6d34a/src/transaction/boot_sr.c#L2475)). The DWB copy therefore cannot help. When `_vinf` and `boot_Db_parm` disagree, the walk can stop in two ways:
  - It finds fewer linked volumes than `boot_Db_parm` counts: `ER_BO_INCONSISTENT_NPERM_VOLUMES`.
  - It follows a stale link to the removed file, and the mount fails.

  The log is intact, so no committed data is lost, but the database needs manual repair or `restoredb`. This consequence is a source argument (level 3). It was not reproduced, because that needs a power-loss simulation.
- **Attribution.**
  - The forward-path exposure already existed at the approved snapshot: the first delta added `dwb_synchronize` after the unlink (U-R2).
  - The delta improves the undo path. With the DWB off it closes R-D2. With the DWB on, the restored link is at least written before the parm, where before it could follow it in VPID order inside one DWB block (R-D1).
  - Stand-alone `addvoldb` (`boot_dbparm_save_volume`, [boot_sr.c:6400](https://github.com/CUBRID/cubrid/blob/244559bbd7bd356be3f59ec6816c0f6625d6d34a/src/transaction/boot_sr.c#L6400)) has the same gap. The gap is mainly pre-existing, and this PR inherits it.
- **Why P3 and non-blocking.** It needs an OS crash or power loss inside a window of milliseconds to seconds in a stand-alone administrative utility. It loses no committed data. It does not regress the approved snapshot.
- **Suggested fix (optional for this PR):** in `!SERVER_MODE`, follow `dwb_synchronize` with `fileio_synchronize` of the volume in both `disk_unlink_volume` and `disk_rv_undo_unlink_volume`, or reword the comments. Fixing the SA path of `dwb_flush_block` belongs in a separate `develop` ticket, because it also covers `addvoldb -S`.

### Nits and observations (no change required)

| ID | Owner | Note |
|---|---|---|
| RS-1 | recovery | `log_rv_undo_record` ignores the undo function's return value during restart. The `dwb_synchronize` failure check in `disk_rv_undo_unlink_volume` therefore matters only for a runtime abort. Same class as the earlier N-1. |
| RS-2 | recovery | The comment added by `e72841f350` ("nothing finds a page of a volume the cache no longer knows") is not quite true. `disk_cache_remove_volume` re-fixes `(V,0)` after `pgbuf_invalidate_all`, which leaves one clean header buffer. That is harmless: a NEW_PAGE fix clears it, and NEWVOL redo invalidates it. |
| RS-3 | recovery | The `disk_unlink_volume` comment says restart walks the links. It does so only when `_vinf` is missing or bad, or its count differs from `boot_Db_parm`. |
| B-1 | boot | The early refusal sits after the mount of volume 0 and the read of `boot_Db_parm`. If an interrupted restore tore volume 0 itself, an earlier error is reported instead of `ER_LOG_RESTORE_INCOMPLETE`. Hoisting the check to just after `log_get_io_page_size` would cover that. |
| B-2 | boot | `disk_unlink_volume` ignores the return value of `dwb_synchronize`, while the undo checks it. This matches `boot_dbparm_*`. |
| O1 | CLI | Masking misses `-Sp PASS` and abbreviated long options such as `--dba-pass=`. The same is true of `killtran`, `tde` and `flashback`. |
| O3 | CLI | The contrib `utils.msg` admin utility lists omit `delvoldb`. Contrib catalogs are not built. |
| O4 | CLI | The PR body says "취소(EOF·n·y 아닌 답)", but the code asks again on other answers, as the body's last paragraph says. |
| O5 | CLI | An empty or over-long volume-id line prints `Invalid volume id ().` |

## Safety facts and effects outside the diff

| Fact | Evidence | Level |
|---|---|---|
| `RV_fun` has 152 entries with `recv_index == i` for 0..151. `develop`'s 146–149 keep their values, and the PR appends 150 and 151. The `RVDK_UNLINK_VOLUME` row is {undo `disk_rv_undo_unlink_volume`, redo NULL, `pgbuf_rv_flush_page_dump`}. | scripted checks by the recovery and boot reviewers; [recovery.h:209-222](https://github.com/CUBRID/cubrid/blob/244559bbd7bd356be3f59ec6816c0f6625d6d34a/src/transaction/recovery.h#L209-L222) | 3 |
| `ER_DISK_CANNOT_DELETE_VOLUME` −1434 and `ER_LAST_ERROR` −1435 agree with en_US and ko_KR `cubrid.msg` set 5, which runs 1..1435 without gaps. | catalog script; build | 3 |
| `RVDK_UNLINK_VOLUME` is logged with a NULL page, so it is logical. Its undo runs in a logical-compensate system operation. `pgbuf_rv_flush_page` logs `LOG_DUMMY_GENERIC`, so that operation is never empty. | log_recovery.c, log_manager.c, page_buffer.c:16074-16099 | 3 |
| Undo order on a rolled-back deletion: link CLR, then flush of the link, then the `boot_Db_parm` CLR, then the parm flush. The parm holds n−1 in the buffer until its CLR, so nothing writes n before the link has been written. | traced, both DWB modes (table in F4) | 4 |
| Rollback after a crash at FI 100003 (after the unlink) and FI 100005 (after `boot_Db_parm` only) keeps the volume and its file. `checkdb -S` passes, and a second `delvoldb` deletes the volume. Checked with the DWB on and off. | `fi_dwb_probe.sh`, 4/4 PASS | 5 |
| The early refusal `!from_backup && !force_restart_to_skip_recovery && is_restore_incomplete` is the same predicate as `log_initialize`'s, for every caller of `boot_restart_server`: server, SA register, `xboot_copy`, and restoredb (which skips it). The flag comes from the same cached header, and no reachable path leaves it stale. A missed refusal falls back to the unchanged `log_initialize` refusal. | boot reviewer; boot_sr.c:2414-2424, log_manager.c:1515-1527, log_page_buffer.c:2503-2575 | 3 |
| HA is not affected. `delvoldb` is SA-only. 150 and 151 add no record type. The readers in applylogdb, copylogdb, CDC and flashback have no branch on these indices. | boot reviewer | 3 |
| Prompts: an over-long line is discarded and never answers the next prompt. EOF, `n`, `no`, `q`, closed stdin and `/dev/null` cancel with exit code 1. `YES` and CRLF are accepted. Other answers ask again, with no loop at EOF. | real `delvoldb` runs on a scratch database (CLI reviewer); TC section 8 | 5 |
| The DBA password is masked in `cubrid_utility.log` for `-p X`, `-pX`, `--dba-password=X` and `--dba-password X`. | real utility log (CLI reviewer); TC `utility_log_hides_password` | 5 |
| All 12 `utils.msg` files have set 54 ids 21–23, 31–37, 41–45 and 60, with matching positional specifiers. CUBRID `gencat` compiles them. Only en_US and ko_KR are installed. | CLI reviewer scripts | 4 |

## Shared challenge

**Question:** does every rollback of an in-flight deletion make the restored link of `prev_volid` durable on its volume file before the restored `boot_Db_parm` reaches volume 0, with the DWB on and off?

Assigned to the recovery reviewer (opus) and the boot reviewer (sonnet), independently. Both answered **yes**, assuming that `dwb_synchronize` fsyncs the touched volume. The coordinator's replay **refutes that assumption for SA mode with the DWB on** (F4), and confirms it with the DWB off. The write order both reviewers derived is correct in both modes (traced). Their crash-point tables hold for process crashes, and the fault-injection probe confirms the outcome.

## Coverage

| Paths | Owner | Invariant | Result |
|---|---|---|---|
| `disk_manager.c` (`disk_unlink_volume`, `disk_rv_undo_unlink_volume`, finish/rollback, checkpoint error), `recovery.{c,h}`, `error_code.h`, `cubrid.msg` | recovery (opus) + coordinator | rollback durability order; RV table and error numbering | complete; F4 by coordinator replay; RS-1..3 |
| `boot_sr.c` early refusal, `log_page_buffer.c` flag, `log_impl.h`; HA readers | boot (sonnet) | equivalence with `log_initialize`; stale flag; HA impact | complete (source); B-1, B-2 |
| `util_sa.c`, `util_func.c`, `util_support.c`, `util_admin.c`, `utility.h`, 12 `utils.msg`, `network_interface_cl.{c,h}` | CLI (sonnet) | prompts, exit codes, masking, catalog ids and specifiers | complete, executed |
| `log_recovery.c`, `fault_injection.{c,h}`, `win/cubridsa/cubridsa.def`, `util_front.c`, `util_service.c`, `boot_sr.h`, `disk_manager.h` | coordinator | unchanged since approval apart from offsets, or covered above | complete |

The full path inventory and the reviewer reports are kept in the local run directory. The reviewer findings that matter are included above.

## Checks run

All checks ran on a debug build (`debug_gcc`) of the head `244559bbd7`.

| Check | Command or source | Result |
|---|---|---|
| Build | `just configure-build-and-install` (debug_gcc) | exit 0 |
| PR TC, focused native run | `cubrid-testkit` shell family, contained, `cbrd_26249` at TC `04e2e546309f` | 1/1 case, **49/49 checks OK**. Section 5 was skipped because the container runs as root. |
| FI crash probe | createdb + addvoldb; `delvoldb -S -i <last>` with `fault_injection_ids` set to 100003 or 100005; restart; `checkdb -S`; delete again; `checkdb -S`. DWB on and DWB off (`double_write_buffer_size=0`). | 4/4 PASS |
| I/O order trace, restart undo | `strace -f -y -e trace=write,fsync,fdatasync` of `spacedb -S` after an FI 100003 crash, three volumes, DWB on and off; page headers decoded | DWB off: link fsynced before the parm write. DWB on: no fsync of the volume before the parm write (F4). |
| I/O order trace, forward | the same trace of `delvoldb -S -i 2` | DWB off: fsync before the unlink. DWB on: none until shutdown (F4). |
| Volume open flags | `strace -e openat` | `O_RDWR`, no `O_SYNC` or `O_DSYNC` |
| CLI (CLI reviewer) | real `cubrid delvoldb` and `cubrid_utility.log` on a scratch database; a stand-in probe of `delvoldb_read_reply` (verbatim copy of the function); `gencat` on 12 catalogs | all as expected |
| CI | gha-ci run [48502266499](https://github.com/CUBRID/cubrid/actions/runs/48502266499) (engine `244559bbd7`, TC `04e2e546309f`) | build debug and release pass, static checks pass. `cbrd_26249` PASS. `bug_bts_15912` did not fail. There were 162 other failures; `cubrid-tc-health pr 8544` classifies them as rebase=0, known=0, untriaged-repeated=3, strict flaky=13, lax flaky=146, **suspected new=0** (force-merge eligible). |

**Not run.** These were not checked:
- a release-build run, where the TC skips the FI cases and CI covers only optdebug;
- a double crash inside the undo, which needs gdb to place the second crash;
- a power-loss reproduction of F4;
- a runtime check of the early refusal after an interrupted restoredb.

## Budget

- **Mode:** bounded. No hard cap was enforced, and the targets were prompt targets only.
- **Agents:** 3, with no retries.
  - Recovery (opus): about 60 tool calls, about 11 minutes.
  - Boot (sonnet): about 87 tool calls, about 13 minutes, slightly over its call target.
  - CLI (sonnet): about 63 tool calls, about 6 minutes.
- **Coordinator:** build, TC run, probes, traces, adjudication and publication.
- **Usage:** token usage per agent is in the harness only. No provider allowance telemetry was available.

## Follow-up

- **Before merge:** nothing. F4 and the nits are optional for the author.
- **Recommended separately:** a `develop` ticket for the SA-mode DWB volume fsync gap (`dwb_write_block` / `dwb_flush_block`). It affects both `addvoldb -S` and `delvoldb`.
- Merge readiness follows `/cubrid-pr-merge` and the PR approval gate. CI shows only the PR-unrelated failures above, and the TC Merge Gate is pending on the open TC PRs.
