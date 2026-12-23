# CBRD-28849 PR #9439 check of the minor fix (2fbab52594)

- PR: https://github.com/CUBRID/cubrid/pull/9439 (vimkim, `CBRD-28849` → `develop`, draft)
- Head: `2fbab52594f40a3964529bfd47cbbd7b7b8c9ca2`
- Base and merge base: `f197186658fa3183070c1b6a51b5fe70bae74c9a`. Patch of the whole PR: 8 files, +175/-13, SHA-256 `58f6e1f7bf232dee344990d0f5aab4006e95baabc8a760a08ccd09384c6b6a75`.
- Compared here: `git diff e1eb2585c9f91a54a2b9c06591b1b0a4722b6359 2fbab52594f40a3964529bfd47cbbd7b7b8c9ca2`. One commit, `src/storage/disk_manager.c` only, +7/-1.
- Previous review: [code-review-e1eb2585c9.md](code-review-e1eb2585c9.md). It still holds for the rest of the patch.
- Testcases: unchanged since that review. Shell TC [#6103](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6103) at `634a6f0e714a90194b571a0920a8e52a6a63cb2e`; SQL TC [#5340](https://github.com/CUBRID/cubrid-testcases/pull/5340) has no changed file.
- Date: 2026-12-23. Gate: cubrid-pr-flow check after the minor fixes.

## Verdict

**No blocking findings** (`no-confirmed-findings`). Blocking count: 0. Follow-up review required: no.

SC-5 is fixed, and I found no regression in the new commit. T-3 (the title of one TC commit) stays as a P3 that needs no action, because pushed history is not rewritten.

## SC-5: fixed

- [`disk_set_link`](https://github.com/CUBRID/cubrid/blob/2fbab52594f40a3964529bfd47cbbd7b7b8c9ca2/src/storage/disk_manager.c#L1186-L1196) now returns the error that was set, such as `ER_IO_WRITE`, instead of the `ER_FAILED` of the page buffer. It reads the error before it releases the page, so the release cannot change it.
- [`disk_reserve_sectors`](https://github.com/CUBRID/cubrid/blob/2fbab52594f40a3964529bfd47cbbd7b7b8c9ca2/src/storage/disk_manager.c#L5100-L5110) also accepts `ER_IO_WRITE_OUT_OF_SPACE` as an expected error.
- `pgbuf_flush_and_wait` did not change, so it is still identical to the one in [#8961](https://github.com/CUBRID/cubrid/pull/8961).

I repeated the run of the previous review: the double write buffer (DWB) is off, an `INSERT` makes the server add a volume, and the first write of the header with the link fails once.

| Build | Error of the write | Statement | Server | Afterwards |
| --- | --- | --- | --- | --- |
| Previous head, debug | EIO | Aborted | Stopped at the assertion | Clean after a restart |
| Debug, 2 runs | EIO | `An I/O error occurred while writing page 0 of volume` | Runs on, no assertion | Retry works, `checkdb` is clean |
| Debug | ENOSPC | `Unable to write page 0 of volume ... due to insufficient space` | Runs on, no assertion | Retry works, `checkdb` is clean |
| Release | EIO, ENOSPC | The same messages | Runs on, no false assertion in the log | Retry works, `checkdb` is clean |
| Debug | none | Succeeds | Volume added | `checkdb` is clean |

## Effect on the callers

| Caller | Result |
| --- | --- |
| `disk_format`, for `addvoldb` and the automatic extension | Passes the error on and rolls the addition back. One failed write in `addvoldb -S` and `-C` gave the right message, and a later `addvoldb` worked. |
| Restore (`file_io_backup.c`) | Uses the other branch of `disk_set_link`, which did not change |
| An interrupted wait | Now returns `ER_INTERRUPTED` instead of `ER_FAILED`. This is an expected error too. |

## Greptile thread

Greptile asked for a header check after a failed flush (`disk_manager.c`, comment 5032386338). The answer in the thread is right. `disk_verify_volume_header` already runs just before the flush, nothing changes the header after that, and the page is released before the return. No change is needed.

## Checks

| Check | Result |
| --- | --- |
| Debug and release builds | Pass. Release needs `-Wno-error=return-local-addr` on this host, for an older warning outside the PR. |
| `cbrd_28849`, native testkit, debug | 10 of 10 OK |
| Header write held during `addvoldb -C`, debug, DWB off (SC-1) | Restarts with 155000 rows |
| `cubrid-static-check f197186658fa3183070c1b6a51b5fe70bae74c9a 2fbab52594f40a3964529bfd47cbbd7b7b8c9ca2`, exit 1 | cppcheck 0, clang-tidy 0, duplicated code 0, complexity 1. The one item is `fileio_format` (CCN 27 → 34), as before. Not a defect. |
| `cubrid-tc-rules-check`, both TC repositories, exit 0 | 0 errors, 1 warning (T-3) |

One more debug run does not count. Its server did not start: `Out of virtual memory: unable to allocate 32768 memory bytes`, from the setup of the connection pool (`server_support.c:696`). The PR does not change that code, and the server stopped before it added a volume. The host was heavily loaded. I did not find the cause. The other 8 server starts of these runs worked.

## Coverage and limits

| Path | Checked by | Evidence |
| --- | --- | --- |
| `src/storage/disk_manager.c`, `disk_set_link` and `disk_reserve_sectors` | Coordinator | Source, injected EIO and ENOSPC |
| The rest of the PR and the testcases | [Previous review](code-review-e1eb2585c9-coverage.md) | Unchanged |

- I used no extra reviewers for a change of 8 lines. No budget limit was set.
- Not run: a real power failure, restore, performance, the testcase on a release build, and the full regression suites. CI for this head had not finished when I wrote this.
- The note of the previous review on merging with #9287 still holds. The one on #8961 needs the correction below.

## Merging with #8961 (corrected after publication)

The first version of this report said that the previous note on #8961 still holds. That was wrong: I had not repeated the trial merge. With #8961 at `6af016814569237b542db2830bdc7095af6c7557` there are now two conflicts, not one. The verdict does not change.

| Function | Origin | Keep when resolving |
| --- | --- | --- |
| `disk_set_link` (`disk_manager.c`) | New, from `2fbab52594` | The `ASSERT_ERROR_AND_SET` block of this PR. Without it, SC-5 comes back. |
| `pgbuf_rv_flush_page` (`page_buffer.c`) | Same as in the previous review | Both parts: the synchronization of temporary-purpose volumes from #8961, and the `dwb_synchronize` of this PR after it |

`pgbuf_flush_and_wait` still merges into one copy. I did not build or run the merged tree.
