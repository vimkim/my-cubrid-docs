# Review manifest — CUBRID/cubrid#8982 + CUBRID/cubrid-testcases-private-ex#5492

- Request: Batch 4 Unit 11, first full review (engine + TC), Space Lead `CBRD-28496-pr-8982-review`.
- Reviewer account: vimkim (not the author of either PR; engine author hornetmj, TC author app/cubrid-tc-sync-bot).
- Snapshot time: 2026-12-11 (KST), PR metadata rechecked via `gh pr view`.

## Engine
- Repository: CUBRID/cubrid, PR #8982, base `develop`.
- Comparison: PR merge-base → head. `git diff 7ccb5bc867707a637f8bd82ea8dbf30522b3466f 5897202a99cb747c0396562c57eb3431c3aa41f0`
- base (develop tip) = merge-base = 7ccb5bc867707a637f8bd82ea8dbf30522b3466f; head = 5897202a99cb747c0396562c57eb3431c3aa41f0.
- Patch: engine.diff.patch sha256 6e041ae7b81f6afd01c6515ff8db8376d0f516f7cc29c431a85cb2a9bb1261e7 (git diff output sha256 9c7a3c6f…).
- Changed paths: src/transaction/log_manager.c (+11/-4). No renames, deletions, submodules, or binaries.
- Checkout: /home/vimkim/gh/cb/CBRD-28496 (clean, HEAD == head, cubrid-role=review).

## TC
- Repository: CUBRID/cubrid-testcases-private-ex, PR #5492, base `develop`.
- Comparison: `git diff 3b7d9d2075b008e37e34a3e0684921d0307afdeb b3035a7040468529e338498b22819596c76827cd`
- base = merge-base = 3b7d9d2075b008e37e34a3e0684921d0307afdeb; head = b3035a7040468529e338498b22819596c76827cd.
- Patch: tc.diff.patch sha256 fa04f2d8f3c52b6d49a13f2c8fac80005ed3f7ad7a9449755207f800ef3b7491.
- Changed paths: shell/_06_issues/_26_2h/cbrd_28496/cases/cbrd_28496.sh (new, +114).
- Checkout: /home/vimkim/gh/cb/CBRD-28496-pr-5492 (clean, HEAD == head).

## Policy and specification
- /home/vimkim/my-cubrid/CUBRID.md, cubrid-common workflow policy, repo AGENTS.md, TC repo rulebook.
- Spec: JIRA CBRD-28496 via PR description (brief.md). No separate design spec.

## Budget
- Mode: bounded (no user-supplied absolute budget). No hard cap enforced; overshoot possible. Telemetry: none attributable per agent.
- Envelope: 2 reviewer agents + coordinator. Coordinator reserve: build at head + focused shell TC replay (head, and base if time allows) + adjudication + publication.
- Targets: engine reviewer ~25 min source inspection; TC reviewer ~20 min.

## Agents
| Seat | Model | Scope | Report path | Writer |
|---|---|---|---|---|
| engine (Systems + HA/compat + shared alignment question) | opus | log_manager.c log_repl_data_dump, replication_key.c, replication.c writer, log_applier.c reader | reviewer-engine/report.md | coordinator (in-process subagent) |
| tc (TC correctness + rulebook) | sonnet | cbrd_28496.sh, rulebook, engine dump format | reviewer-tc/report.md | coordinator (in-process subagent) |
| coordinator | opus (parent) | shared alignment question (independent), recovery/concurrency/storage N/A justification, build + TC replay | report.md | coordinator |
