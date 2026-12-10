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

- Pending.
