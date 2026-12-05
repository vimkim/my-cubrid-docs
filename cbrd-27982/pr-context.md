# CBRD-27982 PR draft context

Companion metadata for `pr-body.md`. Not uploaded.

## Identity

| Field | Value |
| --- | --- |
| Ticket | CBRD-27982 (Confirmed, Sub-task of CBRD-26978) |
| SOURCE_COMMIT | `410e32dfd910269b720a9b11b95305ebd1307a35` |
| Source repository / branch | `vimkim/cubrid` / `CBRD-27982` |
| Base | `CUBRID/cubrid:develop` at `64f49d2054` |
| Observed remote head | none: `vimkim/cubrid` has no `CBRD-27982` branch (2026-12-04) |
| Target repository | `CUBRID/cubrid` |
| Operation | create (no existing PR for head `CBRD-27982`) |
| Proposed title | `[CBRD-27982] Reuse a dropped heap file only after older transactions end` |
| Docs task branch / integration | `cbrd-27982-pr` / `main` |
| Body / context | `cbrd-27982/pr-body.md` / `cbrd-27982/pr-context.md` |

## Authorization (standing instruction)

Herdr Commander kickoff for Space w2YH, 2026-12-04: "User authorized (2026-12-04): implement, verify locally, push
branch to vk, open Draft PR to CUBRID/cubrid:develop, and run cubrid-pr-flow start --pr <N> --ticket <TICKET> --json
(parallel /run all + self-review + Greptile, auto Ready on pass)."

## Proposed operations

1. Push `CBRD-27982` (`SOURCE_COMMIT`) to `vk` (`github.com/vimkim/cubrid`), no force.
2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-27982 --assignee vimkim` with the
   title above and `--body-file cbrd-27982/pr-body.md`.
3. Hand off to `cubrid-pr-flow start --pr <N> --ticket CBRD-27982 --json`.

Docs integration runs under the Tier 1 rule for this repository (`git-tier1-land`).

## Verification evidence (2026-12-04, debug_gcc, engine base `64f49d2054`)

The OOS unit tests on `develop` do not compile until PR #8895 (CBRD-28605) lands: `heap_alloc_new_pages ()` gained a
`cubstorage::bestspace *` argument in CBRD-27761 (#8251). Every local run applied the #8895 diff (4 call sites, pass
`NULL`) as an uncommitted patch. It is not part of `SOURCE_COMMIT`.

| Check | Engine state | Result |
| --- | --- | --- |
| `ctest -R ^test_oos_real_vacuum_reused_heap$` | base + new test, no fix | FAIL at `test_oos_real_vacuum_server.cpp:915`: "vacuum skipped the chain that T's UPDATE dropped in heap file 0\|5440, which reuses the dropped file" (30 s wait) |
| same | fix applied | PASS (3.86 s) |
| same, `--repeat until-fail:5` | fix applied | 5/5 PASS (2.3-4.2 s) |
| full `ctest` (83 tests) | fix applied | 83/83 PASS, 427 s |
| native testkit SQL `sql/_01_object/_02_class/_004_class_attribute` (testcases `origin/develop` `8cb80a604`) | fix applied | 36/36 PASS, verified by `testkit-focused.py verify`; no crash artifacts |
| `indent` / `astyle` (`.github/workflows/codestyle.sh` options) | changed files | no changes |
| `cubrid-static-check 64f49d2054..410e32dfd9` | | cppcheck 0, clang-tidy 0, CPD 0, lizard: `file_tracker_item_reuse_heap` CCN 12, length 113 -> 116 (no flag) |

Not run: `cubrid-verify-vacuum-slot-undo`. The change does not touch the vacuum system operation, OOS reclaimer,
slot reuse, or sysop postpone that the model covers; it only changes which MVCCID the heap-file reuse guard compares.

## Design notes

- `get_global_oldest_visible ()` is a stale-or-current lower bound of every active MVCCID: the lowest active MVCCID
  only grows, and the stored value is the minimum of it and every snapshot's lowest active MVCCID when computed.
  It starts at `MVCCID_NULL` (reuse refused until the vacuum master's first refresh) and stays put while
  `lock_global_oldest_visible ()` is held. Both only delay reuse; a new heap file is created instead.
- The removed `logtb_get_current_mvccid ()` call also assigned the creating transaction an MVCCID. Nothing on the
  reuse path depends on it: `vacuum_log_add_dropped_file ()` and the undo record read no transaction MVCCID.
- Out of scope, reported for a follow-up: `file_create ()` picks a VFID for FILE_HEAP, FILE_HEAP_REUSE_SLOTS,
  FILE_BTREE and FILE_OOS files with the same creator-MVCCID check, so a destroyed file's VFID (for example, a
  default REUSE_OID table's heap, or an index) can be reused while a pre-drop transaction is active. Applying the
  oldest-visible check there can exhaust every candidate page of the reserved sectors under a long transaction and
  repeated create/drop, which fails the create (`assert_release (false)`, `ER_FAILED`). It needs its own design.

## Execution record (2026-12-04)

| Operation | Result |
| --- | --- |
| Push `CBRD-27982` to `vk` | done; `vimkim/cubrid` `refs/heads/CBRD-27982` = `410e32dfd910269b720a9b11b95305ebd1307a35` |
| Create Draft PR | [CUBRID/cubrid#8955](https://github.com/CUBRID/cubrid/pull/8955), draft, base `develop`, assignee `vimkim`; uploaded body matches `pr-body.md` (SHA-256 `fcfdd9a09307f591...` of the file) |
| `cubrid-pr-flow start --pr 8955 --ticket CBRD-27982 --json` | started: self-review in sub-tab `w2YH:t2`, Greptile requested, `/run` receipt [comment 7410803418](https://github.com/CUBRID/cubrid/pull/8955#issuecomment-7410803418), CI watch request 195 |
| TC repositories | no TC change is needed (the regression test is an engine unit test); `tc/pr-8955` PRs stay open until the final merge handoff |

## Option A cleanup (2026-12-05)

Authorization (user, 2026-12-05, relayed by the Commander): clean up the self-review P3 notes and the unanswered
Greptile thread with Option A; commit and push valid code/test fixes to `vk`, reply to every Greptile thread without
resolving it, post `@greptileai review this` once, then run `cubrid-pr-flow start --pr 8955 --ticket CBRD-27982 --json`.

New head: `ce9d7e6c3b8fa81c0133ada9e6d147650510d055` ("Make the reused-heap regression test examine the dropped file
whatever the candidates"), on top of `410e32dfd9`. The #8895 test-only patch stays a local build aid, not committed.

| Item | Disposition |
| --- | --- |
| N1 reuse also waits for old snapshots | Comment added in `file_tracker_item_reuse_heap ()`. PR body unchanged. |
| N2 no scope guard in the test | `scope_exit` releases T (abort if needed) and destroys every new heap on early `ASSERT` exit |
| N3 test needs #8895 to build | No change; pre-existing and disclosed in the PR body. Land #8895 first. |
| N4 + Greptile `PRRT_kwDOAxqu786_rgXq` (16-iteration bound can pass vacuously) | Fixed: candidates = marked-deleted heaps from `xfile_tracker_dump_file_list ()`; while T is active, create heaps until one reuses the dropped file or is a non-candidate (new) file, which proves the scan rejected the dropped file; bound = candidates + 1; `ASSERT` that one of the two happened. Replied in [discussion_r4808885588](https://github.com/CUBRID/cubrid/pull/8955#discussion_r4808885588); not resolved. |
| N5 non-atomic `mvcc_next_id` read | Removed: the test waits with `vacuum_is_file_dropped (vfid, get_global_oldest_visible ())`, the check heap reuse makes |
| E1 `file_create ()` VFID reuse | No change (out of scope). Separate JIRA issue proposed; needs user approval. |

Verification (debug_gcc, with the #8895 patch applied locally):

| Check | Result |
| --- | --- |
| `ctest -R '^test_oos_real_vacuum_reused_heap$' --repeat until-fail:5` at `ce9d7e6c3b` | 5/5 PASS, 2.3-2.4 s each |
| Same test with `src/storage/file_manager.c` restored to `64f49d2054` | FAIL at test line 977: `vacuum skipped the chain that T's UPDATE dropped in heap file 0\|5440, which reuses the dropped file` |
| full `ctest` | 83/83 PASS, 398 s |
| `.github/workflows/codestyle.sh` (lefthook) | unchanged |

Not run: the SQL testkit. The engine change in this commit is comment-only.

| Operation | Result |
| --- | --- |
| Push to `vk` | `410e32dfd9..ce9d7e6c3b`; PR head verified |
| Greptile thread reply | posted, comment 4808885588 |
| `@greptileai review this` | posted once by `cubrid-pr-flow start` (comment 7431375896, 03:50:07Z); not posted separately to avoid a duplicate |
| `cubrid-pr-flow start --pr 8955 --ticket CBRD-27982 --json` | self-review attempt 2 in `w2YH:t2`, Greptile `requested`; **`/run all` withheld** (`tc_wait_timeout`) |

CI blocker: `cubrid-pr-tc-base-check --pr 8955` exit 1. Both `tc/pr-8955` branches miss the latest testcase
`develop` (public: base-only 3, tip `c0e3b6aa90`; private-ex: base-only 2, tip `57e5665dbe`). TC Branch Sync ran only
at PR creation. The engine PR is 4 commits behind `develop` and `MERGEABLE`. Per `cubrid-ci-trigger`, either trigger
anyway (user decision) or rebase the engine PR onto `develop` together with both `tc/pr-8955` branches and run
`/run all` (force pushes need explicit approval).
