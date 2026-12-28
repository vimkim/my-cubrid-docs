# CBRD-28849 PR draft context

- Ticket: CBRD-28849 (`Confirmed`, Minor)
- Source: CUBRID/cubrid worktree branch `CBRD-28849`, `SOURCE_COMMIT` `602388fd6dd561caf3a201418b1403b99e8ce3ca`, on `origin/develop` `a20ed83b8e`. The first commit is a cherry-pick of the head of PR #9287 (`548d0700b7`, CBRD-28873); the other three are this ticket's.
- Source push routing: `vk` (github.com/vimkim/cubrid), branch `CBRD-28849`. The remote branch does not exist yet.
- Target: `CUBRID/cubrid`, base `develop`. Operation: create. No existing PR for this head.
- Proposed title: `[CBRD-28849] Make volume writes durable in the order restart needs`
- Body: `cbrd-28849/pr-body.md` (no separate explanation document)
- Testcase: `cubrid-testcases-private-ex` local branch `CBRD-28849` at `73ea33e2bdfbc312a2f37f9ef1543e8a16ca0bb2`, `shell/_06_issues/_26_2h/cbrd_28849`. No change for `cubrid-testcases`.

## Proposed publication operations (not confirmed yet)

1. `git push vk CBRD-28849` from the source worktree (new branch).
2. Create a draft PR in `CUBRID/cubrid` (`vimkim:CBRD-28849` -> `develop`) with the title above and `pr-body.md`; assign `vimkim`.
3. JIRA CBRD-28849: `Confirmed` -> `Analysis` (`Start Analysis`), skipped if unavailable.
4. After the `Create TC Branch` job succeeds, push the TC commits to `tc/pr-<N>` in `cubrid-testcases-private-ex` without force.
5. `cubrid-pr-flow start --pr <N> --ticket CBRD-28849` (review gate and one CI run). No reviewers requested, stays Draft.

Docs integration: Tier 1, authorized; landed with git-tier1-land.

## Relation to other open PRs (2026-12-23)

- #9287 (CBRD-28873, OPEN, review required) fixes the missing count in `dwb_write_block`. This branch first carried the same change; it was dropped in favor of that commit. Merge #9287 first, then rebase.
- #8961 (CBRD-27626, OPEN): `git merge-tree` is clean against this change. It writes the header of a volume with temporary purposes without DWB, so `dwb_synchronize` in `pgbuf_rv_flush_page` may not synchronize that volume. Recheck when both are in.
- #8544 (CBRD-26249, OPEN, conflicting with develop): needs #9287 for `delvoldb -S` with DWB on.

## Verification evidence (local, debug build)

- TC `cbrd_28849`: 4 of 8 checks NOK with #9287 and the fault injection only (`a87e82f1bf`), 8 OK at `SOURCE_COMMIT`.
- Existing TCs at `SOURCE_COMMIT`: `cbrd_27093`, `_07_addvoldb/itrack_10003` and `itrack_10005`, `_08_copydb`, `_16_restoredb/itrack_10007` and `itrack_10008` OK. `itrack_10004`: see below.
- Unit test `test_double_write_buffer` passed at `SOURCE_COMMIT`.
- `itrack_10004` fails now and then because of an existing defect: `restoredb -d` leaves `tm_isdst` unset before `mktime` (`src/executables/util_sa.c`), so the restore time can be one hour early. It was NOK in 6 of 6 runs at `SOURCE_COMMIT` and in 1 of 5 runs on unmodified develop `a20ed83b8e`, with the same one-hour error, and OK in 1 run of the equivalent commit `bb149a6a47`. Not caused by this change; no JIRA issue yet.
- Measured on `1019fec8e6` before the rebase and restructuring (same change to these files except one comment): the performance numbers in the body, the release TC run, 30 forced terminations of `addvoldb -S`, and the restore of a volume added after a backup.

## Static check (cubrid-static-check a20ed83b8e..602388fd6d)

| Check | New |
| --- | --- |
| cppcheck | 0 |
| clang-tidy bugprone | 0 |
| duplicated code | 0 |
| complexity flags | 1 |

Disposition: `fileio_format` CCN 27 -> 33, length 159 -> 189. The growth is the DWB flush before the file is created and the error path of the final synchronization. Accepted; not a defect.

## Publication record (2026-12-23)

Confirmation: the user's answers of 2026-12-23 to the question dialog: publish the Draft PR now, update the JIRA title and body, and prepare a draft for the `restoredb -d` issue.

- Body sha256 at upload `012cdc724d4021c890c5c74924a5344fc03906a242f872e83a2920f2d3e3b67f` (unchanged since review). Pushed `vk/CBRD-28849` = `602388fd6d` and created draft PR https://github.com/CUBRID/cubrid/pull/9439 (assignee vimkim, no reviewers). The live body equals `pr-body.md`.
- JIRA CBRD-28849: title and description updated (verified exact), `Confirmed` -> `Analysis`. Priority unchanged.
- TC PR https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6103 at `58e1a57edf` (one squashed commit, same files as `73ea33e2b`); title and body filled in, still Draft. https://github.com/CUBRID/cubrid-testcases/pull/5340 has no change and stays open.
- The release build of `602388fd6d` passed the TC: 6 OK.
- cubrid-pr-flow held CI because the engine branch was 10 commits behind the TC base. Merged `origin/develop` `f197186658` without a force-push: head `f1da81f7c4`, same patch id. The volume TCs passed again on its debug build (`cbrd_28849` 8 OK).
- cubrid-pr-flow restarted on `f1da81f7c4`: `/run all` posted (https://github.com/CUBRID/cubrid/pull/9439#issuecomment-7983285516, watch request 333), self-review attempt 2 started, Greptile re-review requested.
- Correction to the `restoredb -d` note above: the new JIRA draft is `issues/restoredb-up-to-date-one-hour-early.md` in my-cubrid-jira, not filed yet.

## Review fixes (2026-12-23, head `dea9ad86b5`)

The user approved: wait for #8961 and merge develop for SC-1 (do not add the helper here), fix T-1, T-2, and SC-3 now, run CI once after SC-1 is fixed, file the `restoredb -d` issue. No PR merge.

- CI run 51272632276 on `f1da81f7c4`: 2 of 4030 shell TCs failed. `check_option.sh` check 62 is CBRD-28871 and also failed on develop. `bug_bts_8907.sh` check 2 is CBRD-28587.
- SC-3: `dea9ad86b5`. EIO on each of the 5 synchronizations of a new 64MB volume now reports the synchronization error (4 of 5 said "insufficient space" before). With EIO on the final synchronization during an automatic extension, `f1da81f7c4` stopped on the assertion in `disk_reserve_sectors` (debug); `dea9ad86b5` returns the error.
- T-1 and T-2: TC `634a6f0e7`, with a new check for the rollback at the server start. Debug: 10 OK, 20 of 20 runs. Release: 6 OK. Without the fix: 6 of 10 NOK. The TC PR body gives the reasons for the scenarios that are left out.
- Existing volume TCs on `dea9ad86b5` (debug): `cbrd_27093` 2, `_07_addvoldb/itrack_10003` 75, `itrack_10005` 1, `_08_copydb` 16, `_16_restoredb/itrack_10007` and `itrack_10008` 1 each, all OK.
- Static check: no new finding; `fileio_format` CCN 27 -> 34, accepted as before.
- Filed https://jira.cubrid.org/browse/CBRD-29307 (`issues/CBRD-29307-restoredb-up-to-date-one-hour-early.md` in my-cubrid-jira).
- Pushed without force. CI was not started. `pr-body-r2.md` is a proposed update of the engine PR body; it is not published.

## SC-1 fix (2026-12-23, head `e1eb2585c9`)

The user was shown both earlier answers (wait for #8961, or add the helper here) and chose to add the helper to this PR now. This replaces the decision in the previous section.

- `e1eb2585c9` adds `pgbuf_flush_and_wait`, copied from #8961 (`6af0168145`), and uses it in `disk_set_link` and `pgbuf_rv_flush_page`. Pushed without force on top of `dea9ad86b5`.
- Held-write run, debug, DWB off, server mode: an LD_PRELOAD shim holds the checkpoint's write of the dirty `d_x001` header until `addvoldb -C` waits for it, and records whether the last synchronized header has the link. `dea9ad86b5`: no link on disk when `_vinf` and then the first volume are written, 2 of 2 runs. `e1eb2585c9`: link on disk first, 2 of 2 runs. `addvoldb` and `checkdb` succeeded in all runs.
- Earlier runs of the same script do not count: the previous volume had not been expanded, so the held write was one that owns the page latch and cannot race.
- With DWB on, the DWB flush in `fileio_format` waits for the held write before the sweep, so this method does not create the race. The rollback path was not run with a held write.
- TC `cbrd_28849` on `e1eb2585c9`, debug: 10 OK.
- `git merge-tree` with #8961 (`6af0168145`): one conflict, in `pgbuf_rv_flush_page`. The helper merges into one copy.
- Static check: no new finding; `fileio_format` as before.

## Merge of #8961 (2026-12-24, local head `bc31ac5034`, not pushed)

- develop `44aba607c7` merged into the branch. Conflicts in `disk_set_link` (kept the report of the real I/O error) and `pgbuf_rv_flush_page` (kept both synchronizations; a failure is only logged, as in #8961). The second one waits for the user's decision.
- I/O error injected in the rollback, `addvoldb -S`, debug, DWB off: `dea9ad86b5`, which returns the error, stops on the assert in `log_rollback_record`. The merge shows the original I/O error, rolls the volume back, and restarts.
- RH-1: DWB on, previous volume with temporary purposes: the link is synchronized before `_vinf`. It was not on `dea9ad86b5`.
- SC-1, held checkpoint write, DWB off: `dea9ad86b5` 1 failure in 7 runs, the merge 0 in 13. The old build often writes the link by chance when the page is unfixed, so the counts alone prove little; `pgbuf_flush_and_wait` is identical to #8961.
- TC `cbrd_28849`: debug 10 OK, release 6 OK. Six existing volume testcases: all OK. Static check: no new defect; `fileio_format` complexity as before.
- With DWB on, a failed fsync of a volume in a DWB flush is ignored (`dwb_flush_block`). This is older than the PR.
- Proposed, not published: `pr-body-r3.md` (body update) and `reply-beyondykk9.md` (reply to review comment 5040000927).

## Merge of develop with #9287 (2026-12-28, local head `f1f09d2a5f`, not pushed)

- #9287 merged on 2026-12-28 and is identical to the first commit of this branch, so the diff no longer has it. hornetmj approved `2fbab52594` and asked to keep both synchronizations in `pgbuf_rv_flush_page`; the merge keeps both.
- Conflict in `fileio_format`: develop formats with a buffer on the stack (#9330). Two leftover frees of the old buffer were removed.
- Repeated on `f1f09d2a5f`: TC `cbrd_28849` debug 10 OK and release 6 OK, six existing volume testcases OK, I/O errors in the rollback and in the new volume, RH-1, static check (no new defect). Not repeated: the held-write run for SC-1 and the performance runs.
- Local builds use `WITH_CMSERVER=OFF`: `cub_manager` does not link on this host. Not related to this PR.
- `pr-body-r3.md` updated for the merge of #9287. Still not published.
