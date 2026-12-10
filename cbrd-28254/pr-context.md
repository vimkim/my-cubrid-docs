# CBRD-28254 TC-only PR context

- Ticket. CBRD-28254 (Sub-task of CBRD-26978, Resolved/Fixed). Tracked by CBRD-28817.
- Flow. TC-only change on develop: CI-carrier draft engine PR, then TC on `tc/pr-<N>`.
- Engine source. vimkim/cubrid (`vk`), branch `CBRD-28254`, full commit dfc31637b9891c76ce291cd2a590ebaa94590089 (empty commit on origin/develop dd84074ab8).
- Observed remote source branch. Absent (`git ls-remote vk refs/heads/CBRD-28254` empty, 2026-12-10).
- Existing matching PR. None (`gh pr list --repo CUBRID/cubrid --head CBRD-28254 --state all` empty).
- Engine target. CUBRID/cubrid, base develop, operation create (draft), assignee vimkim.
- Engine title. `[CBRD-28254] Carry the SQL TC for OOS keys after DROP COLUMN`
- Engine body. `cbrd-28254/pr-body.md`.
- TC source. cubrid-testcases branch `CBRD-28254-tc`, commit 5292704ef (based on testcases develop c0d381393). Apply on top of `origin/tc/pr-<N>`.
- TC target. Auto-created CUBRID/cubrid-testcases TC PR for `tc/pr-<N>`; update title and body.
- TC title. `[CBRD-28254] Add SQL TC for OOS index keys after DROP COLUMN`
- TC body. `cbrd-28254/tc-pr-body.md`; the only change at publication is replacing `<N>` with the engine PR number.
- cubrid-testcases-private-ex. No change; its auto-created draft TC PR stays draft and is closed by TC Branch Finalize.
- JIRA transition. Skipped: CBRD-28254 is already Resolved.

## Verification evidence (local)

- Fixed build (develop 7cba3fe9e4 debug): native sql PASS (attempts c28254-2, c28254-5), sql_by_cci Success 1 (c28254-4).
- Fix reverted (local-only commit dafbc90716): FAIL, Case 1 DELETE -21019 and cub_cas core (c28254-3).
- Rules check against sql/rules/writing-rules.md: 0 errors, 1 warning (comment wording, same as model TC).

## Authorization and operations

On 2026-12-10 the user approved "CBRD-28254 PR 단계(엔진 draft PR, tc/pr-<N> push, /run sql)" ("b. 좋아."). Per this skill, the bodies are presented for review before publication.

Proposed operations after confirmation:
1. Push `CBRD-28254` to `vk`.
2. Create the draft engine PR in CUBRID/cubrid (base develop), assign vimkim.
3. Wait for TC Branch Sync; cherry-pick 5292704ef onto `origin/tc/pr-<N>` in cubrid-testcases and push.
4. Update the cubrid-testcases TC PR title and body.
5. Post `/run sql` on the engine PR.
6. After CI passes: mark the TC PR ready and request review from hornetmj (separate step).

## Publication results

- User confirmation. 2026-12-10, "게시해." after the drafts were presented.
- Published fingerprints. pr-body.md sha256 6708359caaba42653d2e9353f764d16b50a133f604e842cc10d27cc53bbbf2ff; tc-pr-body.md sha256 3dc9f05fa2d6a9ef1b3733e610a6c76053a021d9c0b7d29982ce25b4f44f738b (uploaded with `<N>` replaced by 9126 only).
- Source push. vimkim/cubrid CBRD-28254 = dfc31637b9891c76ce291cd2a590ebaa94590089 (verified by ls-remote).
- Engine draft PR. https://github.com/CUBRID/cubrid/pull/9126 (draft, base develop, assignee vimkim, title and body verified; body differs from the file only by the trailing newline).
- TC Branch Sync. Run 48491604474 succeeded; created tc/pr-9126 and draft TC PRs cubrid-testcases #4944 and cubrid-testcases-private-ex #5689.
- TC push. cubrid-testcases tc/pr-9126 = a26c02f1f756b5cab7b2ca876d425f8d4c19b9da (cherry-pick of 5292704ef, files identical). Rules check PASS (0 errors, 1 warning). TC baseline check aligned-latest in both repositories.
- TC PR. https://github.com/CUBRID/cubrid-testcases/pull/4944 title and body updated; still draft. private-ex #5689 unchanged (draft, closed later by TC Branch Finalize).
- CI. `/run sql` at 2026-12-10T07:00:42Z, https://github.com/CUBRID/cubrid/pull/9126#issuecomment-7578069946; gha-ci run https://github.com/CUBRID/cubrid/actions/runs/48492016884 attempt 1 picked up build (debug), build (release), test_sql. Watch request 231 on the shared poller.
- JIRA transition. Skipped: CBRD-28254 already Resolved.
- Next. After test_sql passes: mark #4944 ready and request review from hornetmj. Merge #4944 first, then close #9126 without merging.
