# PR Draft Context: CBRD-27267

- **Date (Asia/Seoul)**: 2026-12-30
- **Ticket**: `CBRD-27267` (https://jira.cubrid.org/browse/CBRD-27267)
- **Operation**: `update` (`--title` and `--body-file` on Draft PR `#9657`; keep in Draft, do not merge)
- **PR URL**: https://github.com/CUBRID/cubrid/pull/9657 (`#9657`)
- **SOURCE_COMMIT history**:
  - `3b87916a68040fb9fe6cdc06f461c962753b463b`: initial Option 1 commit (NVMe A/B & Draft PR `#9657` creation)
  - `9e3241483f3750c6d4476e16ced6c95e71e7aaa6`: rebased onto `origin/develop` `a97aa4000413b996eb94d2fa67ab6ee54ec2c8fc` (reviewed in `code-review-pr9657-9e3241483f.md`)
  - `21adf5857159b8103f5174eb99b6453ff3c3d0c7` (**active PR head**): Option 2 decision — reverted queue policy changes, kept only `pgbuf_peek_stats()` NULL-queue zero initialization + `bridge_pgbuf_private_queues_are_null ()` + `test_pgbuf_peek_stats_server`
- **Source repository / branch**: `vimkim/cubrid` (`vk`), branch `CBRD-27267`
- **Target repository / base**: `CUBRID/cubrid`, base `develop`
- **Previous PR title**: `[CBRD-27267] Route and promote big private victim LRU lists`
- **Proposed & updated PR title**: `[CBRD-27267] Initialize private queue counts in pgbuf_peek_stats`
- **Docs task branch**: `docs/cbrd-27267-opt2`
- **Docs integration branch**: `main`
- **Docs repo-relative paths**:
  - `cbrd-27267/pr-body.md`
  - `cbrd-27267/pr-context.md`
  - `cbrd-27267/README.md`
- **Previous PR body SHA-256**: `f293bfaccb59f0e7c350e2679069a364ddd50fdf7114e72b87b0a882d49d7365`
- **Updated PR body SHA-256 (`pr-body.md`)**: `be22a8bfa8055310f0f8fe27ba79bbe5d7bfaccddf0ce20875af54f7825ceca7`

## Static Check & Verification Summary (`a97aa40004` -> `21adf58571`)

| Check | Result | Dispositions |
| --- | --- | --- |
| `cppcheck` | 0 findings | Clean |
| `clang-tidy` | 0 findings | Clean |
| PMD CPD clones | 0 clones | Clean |
| Lizard complexity | 0 flagged functions | Clean (`pgbuf_peek_stats` 97 -> 99 lines, `bridge_pgbuf_private_queues_are_null` CCN 2) |
| `codestyle.sh` / license / `git diff --check` | Pass | Clean |
| `debug_gcc_unit` ctest (`test_pgbuf_.*_server` + fixtures) | 6/6 pass (8.43s) | Mutation test confirmed `test_pgbuf_peek_stats_server` fails when init lines are removed |
| `release_gcc` build (`-Werror`, `-DNDEBUG`) | Pass | Clean |

## Execution Record

1. Initial Draft PR `#9657` (`3b87916a68` -> rebased `9e3241483f`) reviewed and analyzed (`code-review-pr9657-9e3241483f.md`, `ci-analysis.md`); user selected Option 2.
2. Reverted queue policy changes to `a97aa40004`, retained only `pgbuf_peek_stats()` initialization + `test_pgbuf_peek_stats_server`, verified mutation failure and 6/6 ctest pass + `release_gcc` build + `cubrid-static-check`, committed `21adf5857159b8103f5174eb99b6453ff3c3d0c7`, and pushed normally to `vk/CBRD-27267`.
3. Validated `cbrd-27267/pr-body.md` (`check-pr-material.sh`, `check-shared-links.py`) and updated Draft PR `#9657` title/body, JIRA comment, Greptile reply, and `cubrid-pr-flow` restart (pending live verification below).
4. Updated Draft PR `#9657` title to `[CBRD-27267] Initialize private queue counts in pgbuf_peek_stats` and body (`be22a8bfa8055310f0f8fe27ba79bbe5d7bfaccddf0ce20875af54f7825ceca7`, live SHA-256 verified match).
5. Landed JIRA comment draft `comments/CBRD-27267-decision-option2.md` in `my-cubrid-jira` (`eac7928fce1c`) and posted live JIRA comment `4783548` on `CBRD-27267`.
6. Replied to Greptile thread `PRRT_kwDOAxqu787Ka17i` (comment `5097813950`, left `isResolved: false`) and ran `cubrid-pr-flow start --pr 9657 --ticket CBRD-27267 --json`: `status=started`, self-review `attempt: 3`, `@greptileai review this` posted, `/run all` started (`request_id: 418`, `https://github.com/CUBRID/cubrid/pull/9657#issuecomment-8220359719`). PR `#9657` remains Draft (`isDraft: true`, `state: OPEN`).
