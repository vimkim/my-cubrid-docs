# Draft context: TC-only PR for cbrd_29127

**Superseded, do not publish.** https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6080
(xmilex-git, opened 2026-12-23 09:05 KST, review requested from shparkcubrid) already makes the same three
changes to the TC. The first duplicate check missed it; the recheck before publication found it.
Nothing was pushed to the TC repository.

- Ticket: CBRD-28184 (engine change that broke the TC: CUBRID/cubrid#8630, `1281bf66c3`)
- Operation: create (TC-only, non-`tc/pr-*`)
- Target: `CUBRID/cubrid-testcases-private-ex`, base `develop`
- Source: `vimkim/cubrid-testcases-private-ex`, branch `CBRD-28184-cbrd_29127`; remote branch absent when drafted
- SOURCE_COMMIT: `fba7bbc9513783067ab9ccaa8bb9e22d99f8cd35`
- Title: `[CBRD-28184] Revise testcase for cbrd_29127: follow the new trace format`
- Docs: branch `docs/cbrd-28184-tc` into `main`; `cbrd-28184/pr-body.md`, `cbrd-28184/pr-context.md`

## Proposed operations

1. Push `CBRD-28184-cbrd_29127` to the `vimkim` fork.
2. Create a draft PR with `pr-body.md`, assignee `vimkim`.
3. Mark it ready and request a review from `hornetmj` (named by the user on 2026-12-23).

No JIRA transition: CBRD-28184 is assigned to its engine author, not to vimkim.

## Evidence (2026-12-23, contained focused shell runs)

| Build | TC | Result |
|---|---|---|
| debug `ce85906f29` | develop `44a019424` | NOK at check 1, checks 2-9 not run |
| debug `ce85906f29` | check 1 fixed only | checks 3 and 4 NOK (`readrows none`), 2 of 2 runs |
| debug `ce85906f29` | `fba7bbc95` | OK 9/9, 3 of 3 runs |
| release `056aa17fdd` (CBRD-28849 worktree) | develop `44a019424` | NOK at check 1 |
| release `056aa17fdd` | `fba7bbc95` | OK 1/1 (checks 2-9 are debug only) |

The release run used the CBRD-28849 build because the local release build of `ce85906f29` stopped at
`src/object/object_domain.c` with `-Werror=return-local-addr` (GCC 11.5.0).

Related CI failure: https://github.com/CUBRID/cubrid/actions/runs/51097118923 (shard 45).
`tc/pr-9415` (#6068) only excludes it for its own CI (`9032e813f`, temporary).
