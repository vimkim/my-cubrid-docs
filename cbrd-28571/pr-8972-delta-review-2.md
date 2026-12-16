# CUBRID/cubrid#8972 second delta review (CBRD-28571)

Goal: re-review what changed after vimkim's APPROVE at `5e3b371e`, on the author's re-request.

**Result:** no confirmed defect. The only new commit removes a duplicate `#include`, as its title says. It resolves note P3-A of the [previous delta review](pr-8972-delta-review.md). The develop merge changes nothing the PR depends on.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/8972 (author hornetmj) |
| Base = merge base | `42aec946738449b72535292a5a1ce6c4aed3ed21` (develop) |
| Head | `1a87098c04de4d5f1f8134b840356482d952724c` |
| Previously reviewed head | `5e3b371e0e5475bcf53f4fb717bfc3332ba272dd` (APPROVED), merge base `e0cedd82439bd5b3306e6258112fc742dbe5fd8c` |
| Delta | `92e0edfd1a47` (`src/storage/page_buffer.c` −1) and develop merge `1a87098c04de` |
| Date | 2026-12-16 |

The approval applies to the whole PR at the new head. The [first review](pr-8972-review.md) and the [first delta review](pr-8972-delta-review.md) cover the parts that did not change.

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no. The code that earlier reviews covered is unchanged, and no material risk is open.

## Safety facts

| # | Fact | Evidence |
|---|---|---|
| D1 | Apart from the removed include, the PR's patch is the same as the approved one. Only line numbers and blob ids differ. | Compared `git diff e0cedd82 5e3b371e` with `git diff 42aec946 1a87098c` |
| D2 | `fault_injection.h` is still included once, at `page_buffer.c:39` (from develop, CBRD-28265). The PR's `FI_INSERTED` hook at line 2771 therefore still compiles. | `git grep` at head; CI debug and release builds pass |
| D3 | The develop merge had no conflict to resolve by hand. | `git show --remerge-diff 1a87098c` is empty |
| D4 | Two develop commits touch the PR's files: CBRD-28061 (#9000) and CBRD-28187 (#9030). In `page_buffer.c` they change comments only. In `fault_injection.h`, #9000 adds code `200004`, which does not collide with this PR's `1100000`. | Read the develop diff of both files |
| D5 | The merge adds no caller of `pgbuf_search_hash_chain ()`. All 8 call sites pass `trylock_failed`, and no code tests `er_errid ()` for `ER_CSS_PTHREAD_MUTEX_TRYLOCK` any more. | `git grep` at head |

## Earlier notes

| Note | State |
|---|---|
| P3-A, duplicate include | Resolved by `92e0edfd1a` |
| M-1, comment wording | Resolved earlier by `5e3b371e` |
| M-4, `btree.c` caller missing from the PR body | Author added it to Remarks |

## Checks

| Check | Result |
|---|---|
| CI run [49467111506](https://github.com/CUBRID/cubrid/actions/runs/49467111506) at this head | Builds (debug, release) and `test_medium` pass. `test_shell`, `test_sql` and `test_sql_by_cci` fail. |
| TC `cbrd_28571` in that run (engine `1a87098c04de`, TC `b4b3c9b14acd`, optdebug) | PASS, per `cubrid-tcc` |
| `cubrid-tc-health pr 8972 --head 1a87098c` | 2 failed TCs, `bug_xdbms913.sh` and `1_nl_join.sql`. Both are classed as flaky and also fail in other PRs. None is classed as likely new. It does not list `test_sql_by_cci` failures, which were not analysed here. |

No local build or test was run: the delta removes one duplicate preprocessor line, and CI built and tested this exact head.

## Coverage and budget

The coordinator reviewed the delta alone. A one-line include removal and a clean merge leave no separate question for a specialist. The budget was bounded, with no hard cap.
