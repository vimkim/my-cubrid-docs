# CBRD-28849 PR #9439 code review (f1da81f7c4)

- PR: https://github.com/CUBRID/cubrid/pull/9439 (vimkim, `CBRD-28849` → `develop`, draft)
- Head: `f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f`
- Base and merge base: `f197186658fa3183070c1b6a51b5fe70bae74c9a`
- Comparison: `git diff f197186658fa3183070c1b6a51b5fe70bae74c9a f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f`. 7 files, +107/-10. Patch SHA-256 `c4a88582f9bea0be15ae3b4cfccdf354591c3fa2618a8f9afa9ca2f8edcb1c97`.
- Shell TC: [cubrid-testcases-private-ex#6103](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6103) at `58e1a57edf105e76454460e2d0215ab0708f0aa0`, 2 new files.
- SQL TC: [cubrid-testcases#5340](https://github.com/CUBRID/cubrid-testcases/pull/5340), no changed file.
- Date: 2026-12-23. Gate: cubrid-pr-flow review attempt 2.
- Coverage: [code-review-coverage.md](code-review-coverage.md)

## Verdict

**Changes required** (`changes-required`). Blocking count: 3. Follow-up review required: yes, for the fixes only.

The order that this PR sets up is right, and it held at every one of the 278 crash points I tried on it. It has one gap: when another thread is already writing the header of the previous volume, `addvoldb` can still count the new volume before the link to it is on disk. I reproduced a refused restart from that state.

| ID | Priority | Blocking | Finding |
| --- | --- | --- | --- |
| [SC-1](#sc-1) | P2 | Yes | The link can stay in the page buffer while the new `dwb_synchronize` synchronizes the old header |
| [T-1](#t-1) | P3 | Yes (rulebook) | The TC tests command substitutions in `[ ]` without a variable or a default value |
| [T-2](#t-2) | P3 | Yes (rulebook) | The TC PR does not say why it leaves scenarios out |
| [SC-3](#sc-3) | P3 | No | A failed synchronization during the sweep is reported as "insufficient space" |

One more confirmed failure is older than this PR and belongs to #8961: see [RH-1](#rh-1).

## Findings

### SC-1

**The link can stay in the page buffer while the new `dwb_synchronize` synchronizes the old header.**

- **Location:** [`disk_format`, lines 848-858](https://github.com/CUBRID/cubrid/blob/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/src/storage/disk_manager.c#L848-L858), which relies on the [`pgbuf_flush` in `disk_set_link`](https://github.com/CUBRID/cubrid/blob/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/src/storage/disk_manager.c#L1185). The [`pgbuf_flush` in `pgbuf_rv_flush_page`](https://github.com/CUBRID/cubrid/blob/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/src/storage/page_buffer.c#L16376) has the same pattern.
- **When it happens:** server mode. The header of the last volume is dirty, for example because the volume has just been expanded. A checkpoint or the page flush daemon has copied the old header and is still writing it when `addvoldb` changes the link.
- **Why:** [`pgbuf_bcb_safe_flush_internal`](https://github.com/CUBRID/cubrid/blob/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/src/storage/page_buffer.c#L9899-L9936) sees the write in progress, waits for it, and returns `NO_ERROR`. It does not check that the page is dirty again. So `disk_set_link` returns while the link is only in the buffer, and the new synchronization makes the old header durable. `boot_Db_parm` is then written with the new count.
- **Impact:** if the power fails before the header is written again, restart refuses the database. The window is narrow, but the ticket requires that no such state reaches the disk.
- **Relation to the PR:** the helper is older code, and before this PR nothing synchronized the link at all here. This is not a regression. It is a gap in what the PR sets out to guarantee.
- **Fix:** flush until the current contents are written. [#8961](https://github.com/CUBRID/cubrid/pull/8961) (approved, open) already has this helper, `pgbuf_flush_and_wait`, and uses it in both places. Either merge #8961 first and rebase, or add the same helper here under the same name so that the later merge is simple.

**Reproduction.** Debug builds, double write buffer (DWB) off. I used an LD_PRELOAD shim that

1. holds the checkpoint's write of the `d_x001` header while `addvoldb -C` runs,
2. ends the server right after `boot_Db_parm` is synchronized, and
3. keeps a copy of each file as it was at its last synchronization. The restart uses only these copies, which stands for a power failure.

| Run | Link in `d_x001` when the server ended | Restart |
| --- | --- | --- |
| Head, write held, 2 of 2 runs | Not written | `Inconsistent 1 permanent volumes were found when 3 were expected` |
| Head, nothing held | Written and synchronized | 155000 rows |
| Head merged with #8961 (`6af0168145`), write held | Written and synchronized | 155000 rows |

Event order of a failing run:

```text
457 HELD-header-write-without-link d_x001 2409.18
586 released-header-write d_x001 2418.18
594 before-fopen-w d_vinf 2418.36
599 adder-writes-page-129-of d 2418.46
604 STOP-after-the-sync-of-boot_Db_parm d 2418.67
```

The hold lasts 9 seconds, and I took it out of the clock of the checkpoint thread. This matters: when a write takes longer than the time slice of the checkpoint, [`pgbuf_flush_seq_list`](https://github.com/CUBRID/cubrid/blob/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/src/storage/page_buffer.c#L5270-L5283) leaves its loop without moving to the next page, so it flushes the same header again. That repeat hides the problem by accident. A write that ends within the slice gets no repeat. The run therefore shows the order of events of a short write. It does not show how often the order occurs. I did not run this case with DWB on, or for the rollback.

### T-1

**The TC tests command substitutions in `[ ]` without a variable or a default value.**

- **Locations:** [`cbrd_28849.sh` lines 144-145](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/58e1a57edf105e76454460e2d0215ab0708f0aa0/shell/_06_issues/_26_2h/cbrd_28849/cases/cbrd_28849.sh#L144-L145) use `$(volume ...)` inside `[ ]`. [Line 133](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/58e1a57edf105e76454460e2d0215ab0708f0aa0/shell/_06_issues/_26_2h/cbrd_28849/cases/cbrd_28849.sh#L133) (`result`) and [line 170](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/58e1a57edf105e76454460e2d0215ab0708f0aa0/shell/_06_issues/_26_2h/cbrd_28849/cases/cbrd_28849.sh#L170) (`is_release`) test such variables without a default.
- **Rule:** [writing rules](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/58e1a57edf105e76454460e2d0215ab0708f0aa0/shell/rules/writing-rules.md), "Put a command substitution into a variable before you test it with `[ ]`, and quote the variable with a default value inside the test."
- **Impact:** form only. No verdict changes today.
- **Fix:** put the two volume names in local variables, and write `"${result:-}"` and `"${is_release:-0}"`.

### T-2

**The TC PR does not say why it leaves scenarios out.**

- **Rule:** [test perspectives](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/58e1a57edf105e76454460e2d0215ab0708f0aa0/shell/rules/test-perspectives.md) ask for every acceptance criterion of the issue, for both modes where both work, and for the reason in the TC PR when one is left out.
- **What is missing:** `delvoldb` and its rollback (in the acceptance criteria; not in develop, checked in [#8544](https://github.com/CUBRID/cubrid/pull/8544)), and the rollback during a server restart (the TC rolls back with `csql -S` only).
- **Fix:** give both reasons in the body of the TC PR, or add the server rollback as a check. My own run of it passed at head, and it failed without the fix.

### SC-3

**A failed synchronization during the sweep is reported as "insufficient space".**

- **Location:** the new 16 MB synchronization in [`fileio_initialize_pages`](https://github.com/CUBRID/cubrid/blob/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/src/storage/file_io.c#L1879-L1884) returns `NULL`, and [`fileio_format`](https://github.com/CUBRID/cubrid/blob/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/src/storage/file_io.c#L2353-L2364) then sets `ER_IO_FORMAT_OUT_OF_SPACE` over the real error.
- **Observed:** with EIO on the second synchronization of the new volume, `addvoldb -S` printed `Unable to format disk volume ... with 4096 pages (65520 Kbytes) due to insufficient space. Current space available is 184833 pages`. With EIO on the fifth, it printed the right message, `An I/O error occurred while synchronizing state of volume`. The volume was removed and the database stayed usable both times.
- **Impact:** an operator looks for disk space when the disk is failing.
- **Fix:** keep the error when it is already a synchronization error.

## Older problem, not from this PR

### RH-1

**With DWB on, the link is not synchronized when the previous volume holds temporary data** (added with `addvoldb -p temp`). Confirmed, P2, not blocking here.

- **Why:** the page buffer writes such a header [without DWB](https://github.com/CUBRID/cubrid/blob/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/src/storage/page_buffer.c#L11950). [`dwb_synchronize`](https://github.com/CUBRID/cubrid/blob/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/src/storage/double_write_buffer.cpp#L2883-L2894) then trusts DWB to have synchronized everything and skips the volume.
- **Observed** with `addvoldb -S`, stopped after the synchronization of `boot_Db_parm`:

| Build | DWB | Previous volume | Restart |
| --- | --- | --- | --- |
| Head | on | temporary data | `Inconsistent 2 permanent volumes were found when 3 were expected` |
| Head | on | data | 3 rows |
| Head | off | temporary data | 3 rows |
| #9287 and the fault injection only (`a87e82f1bf`) | on | temporary data | Refused in the same way |
| Head merged with #8961 | on | temporary data | 3 rows |

- **Why it does not block:** it fails in the same way without this PR, the ticket names CBRD-27626 (#8961) as the owner of temporary-purpose volumes, and #8961 fixes it. Until #8961 is merged, the expected result of the ticket does not hold for these volumes. Please say so in the PR body.
- **Open question in the PR body:** it asks whether `pgbuf_rv_flush_page` still synchronizes such a volume once both PRs are merged. By source, yes: the merged function calls `disk_sync_if_temporary_purpose` before `dwb_synchronize`.

## Why the rest of the change is safe

**Crash points.** I ended the process at each write, synchronization, and removal, then restarted from 8 possible disk states per point: everything on disk, only synchronized contents, and mixtures of the two. The previous volume was a data volume. The engine was `602388fd6d`, which has the same patch.

| Build, stand-alone mode | Operation | Points | States | Restart refused |
| --- | --- | --- | --- | --- |
| Head, DWB on | addition / rollback | 77 / 80 | 1256 | 0 |
| Head, DWB off | addition / rollback | 55 / 66 | 968 | 0 |
| Without the fix, DWB on | rollback | 78 | 624 | 0 |
| Without the fix, DWB off | addition / rollback | 53 / 62 | 920 | 76 |

The last row shows that the method finds the defect. The third row does not: it found no refused restart for the rollback with DWB on, although the TC reports the wrong order there. My disk states did not reach a harmful one.

**Bypassing DWB for a new volume.** Two reviewers answered this from the source, independently, and agreed that it is safe.

| Must hold | Why it holds |
| --- | --- |
| Nothing refers to a volume that is only partly written | The undo record is forced to the log before the sweep. The link, `_vinf`, and `boot_Db_parm` follow the final synchronization. |
| Old DWB pages of a removed volume do not overwrite a new one with the same number | `fileio_format` flushes DWB before it creates the file, while no volume is mounted under that number |
| DWB recovery does not replace good pages | It touches mounted volumes only, and prefers the newer page |

Check the second point again when `delvoldb` (#8544) is merged.

**Other effects.** `pgbuf_rv_flush_page` can now return an error, but neither caller stops for it: restart undo [discards it](https://github.com/CUBRID/cubrid/blob/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/src/transaction/log_recovery.c#L401), and a run-time rollback logs it and goes on. So after a failed synchronization the file is still removed. Before this PR there was no synchronization at all, so nothing got worse. HA tools use the client library, where the new sweep is compiled out. No log or disk format changes.

## Since the last reviewed commit

Attempt 1 read `602388fd6dd561caf3a201418b1403b99e8ce3ca`. It ended without a verdict or a comment, so it has no earlier findings to verify. The new head only merges develop. The patch of the PR is the same (`git patch-id --stable`, both `84fab3cf8b85efe3c903ccebebe617e987018b0a`), and the 10 merged commits do not touch `src/storage`.

## Testcase review

| Build | Result of `cbrd_28849` |
| --- | --- |
| Head `f1da81f7c4`, debug | 8 of 8 OK |
| Without the fix, `a87e82f1bf`, debug | 4 NOK: check 3 with DWB on; checks 1, 2, and 3 with DWB off |

- The failing checks are the ones the description names, so the TC reaches the bug.
- The TC checks the order of writes and synchronizations. It cannot see SC-1, because there a header write and a synchronization do happen, but with the old contents. If SC-1 is fixed here, a test for it needs a way to hold a write.
- Placement, description, cleanup, and the behavior on release builds follow the rulebook. Building the shim with `gcc` is explained in a comment.
- Known wrong results: none.

### TC rule check

`cubrid-tc-rules-check --repo <checkout> --pr 9439 --base origin/develop --fetch`, exit 0 for both repositories. The checker does not look at the rules behind T-1 and T-2.

```text
cubrid-testcases
cubrid-tc-rules-check origin/tc/pr-9439 (fa89db7a20) vs origin/develop (merge-base 206c8264b5)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.

cubrid-testcases-private-ex
cubrid-tc-rules-check origin/tc/pr-9439 (58e1a57edf) vs origin/develop (merge-base 663d35b5f1)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

## Static check

`cubrid-static-check f197186658fa3183070c1b6a51b5fe70bae74c9a f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f`, exit 1 (one item), all 7 files analyzed.

| Check | New |
| --- | --- |
| cppcheck | 0 |
| clang-tidy (bugprone) | 0 |
| Duplicated code | 0 |
| Complexity | 1: `fileio_format`, CCN 27 → 33, length 159 → 189 |

I do not count the complexity item as a defect. The growth is the DWB flush and the error path of the final synchronization, and both release what they hold.

## Limits

- No real power failure was tested. All lost-power states were built from the last synchronized contents.
- I did not run a release build, a restore, or the performance measurements of the PR body.
- A run-time rollback of a volume addition was read, not run.
- CI for this head was still running when I wrote this. The regression suites are left to it.
- This PR includes the commit of #9287, which was reviewed [separately](../cbrd-28873/code-review.md). Merge #9287 first.

## What the next review must check

1. SC-1: both `pgbuf_flush` calls wait until the current contents are written, and no wait can block while the header latch is held by the same thread.
2. T-1 and T-2: the TC and the body of its PR.
3. If #8961 is merged first: `disk_set_link`, `disk_format`, and `pgbuf_rv_flush_page` after the rebase.
