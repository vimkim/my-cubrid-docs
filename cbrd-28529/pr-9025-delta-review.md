# CUBRID/cubrid#9025 delta review (CBRD-28529)

Goal: re-review what changed after vimkim's APPROVE at `b80e9c67`, on the author's re-request.

**Result:** no confirmed defect. The new commit sets `*flushed_pages = 0` on entry to `pgbuf_flush_page_and_neighbors_fb`, which resolves note E-N2. The develop merges bring in CBRD-27262 (#8786). It rewrites how a failed flush restores the BCB, which is the path this PR now continues past. The two changes fit together.

**For the author:** the PR now conflicts with the current develop in one debug log statement (see [Merge conflict](#merge-conflict-with-the-current-develop)).

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/9025 (author hornetmj) |
| Base = merge base | `bb02efa3e015dc965b0eba4b97036189a2c15a22` (develop) |
| Head | `b34cba0438cef8815ef4155a861666d22ba943dd` |
| Previously reviewed head | `b80e9c67fb0eade11bf74245fe4ea49740c06c31` (APPROVED), merge base `8196f6307f517de303b98007921653500100b7e8` |
| Delta | `6575c3503244` (`src/storage/page_buffer.c` +2) and develop merges `7d41ffe239`, `b34cba0438` |
| Date | 2026-12-16 |

The approval applies to the whole PR at the new head. The [first review](pr-9025-review.md) covers the parts that did not change.

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no for this head. Resolving the merge conflict will create a new head, and that resolution needs a short check.

## Safety facts

| # | Fact | Evidence |
|---|---|---|
| D1 | Apart from the two added lines, the PR's patch is the same as the approved one. Both develop merges are clean. | Compared the two merge-base patches; `--remerge-diff` of both merges is empty |
| D2 | `*flushed_pages` is now defined on every return. The assignment comes before the first branch. The single-page error return therefore reports 0, the single-page success 1, and the batch path `written_pages`. The new comment in the caller is now true for every path. | `page_buffer.c:12948`, `13171`, `13208` |
| D3 | With #8786, every failure after `pgbuf_bcb_mark_is_flushing ()` goes through `error_locked`. It returns with the BCB locked, FLUSHING cleared, the dirty flag and `oldest_unflush_lsa` restored, and flush waiters woken. `pgbuf_flush_neighbor_safe ()` and the victim loop both unlock when `is_bcb_locked` is true. No mutex stays held when the loop moves to the next candidate. | `page_buffer.c:11984-12004`, `13283-13287`, `4668-4672` |
| D4 | #8786 makes the first review's SF9 and P-3 obsolete. A TDE or DWB-slot failure no longer leaves the BCB marked FLUSHING. Such a page becomes an ordinary dirty candidate again, the same as after a failed write, and this PR's loop handles it the same way. | `page_buffer.c:11839-11855` |
| D5 | The other develop commits in `page_buffer.c` (#8749, #8677, #8814, #9000, #9030) change neither the victim loop nor the neighbor flush. #8749 adds a wait for in-progress writes. It handles a write that fails by flushing the dirty page itself. | Read the develop diffs |
| D6 | Both callers of `pgbuf_flush_victim_candidates ()` still ignore its return value. | `page_buffer.c:12806`, `18453` |

## Earlier notes

| Note | State |
|---|---|
| E-N2, `*flushed_pages` not written on the single-page error return | Resolved by `6575c3503` |
| E-N1, failed writes per round can reach candidates × neighbor pages | The author corrected Remarks and kept the behaviour, with reasons: the daemon loop is as before, and changing its pace needs its own test. Accepted; this was optional. |
| P-1, checkpoint and a failed in-flight victim write (pre-existing) | Tracked as [CBRD-28527](http://jira.cubrid.org/browse/CBRD-28527). The author confirmed it in the code. |
| P-3, BCB left FLUSHING after a TDE or DWB-slot failure (pre-existing) | Fixed in develop by #8786, which this head contains |
| P-4, `UINT64` printed with `%d` (pre-existing) | Fixed in the current develop by #8821, which this head does not contain |

## Merge conflict with the current develop

GitHub reports the PR as `CONFLICTING`. A trial merge of the head with develop as fetched on 2026-12-16 conflicts only in the end-of-round debug log of `pgbuf_flush_victim_candidates ()`. CBRD-28100 (#8821) changed the three `UINT64` counters there to `%llu` with casts, and this PR adds `num_failed_candidates` to the same call.

The resolution is to keep develop's `%llu` lines and casts, and add `"\tnum_failed_candidates = %d\n"` with `num_failed_candidates` as the last argument. #8821 also adds format attributes to the log functions, so a wrong format now causes a compiler warning.

This does not change the verdict on the reviewed head.

## Checks

| Check | Result |
|---|---|
| CI run [49481233040](https://github.com/CUBRID/cubrid/actions/runs/49481233040) at this head | Builds (debug, release) and `test_medium` pass. `test_shell`, `test_sql` and `test_sql_by_cci` fail. |
| TC `cbrd_28529` in that run (engine `b34cba0438ce`, TC `322b6c5a0bc8`, optdebug) | PASS, per `cubrid-tcc`. This run includes #8786. |
| `cubrid-tc-health pr 9025 --head b34cba04` | 3 failed TCs, `bug_bts_14288.sh`, `cbrd_28270.sh` and `1_nl_join.sql`. All are classed as flaky and also fail in other PRs. None is classed as likely new. It does not list `test_sql_by_cci` failures, which were not analysed here. |

**Not run:** no local build or test. D3 and D4 for the TDE and DWB-slot failure paths rest on source reading. The TC injects a failed volume write, not those failures.

## Coverage and budget

The coordinator reviewed the delta alone. The code delta is one assignment, and the one interaction that mattered (#8786) is contained in three functions. The budget was bounded, with no hard cap.
