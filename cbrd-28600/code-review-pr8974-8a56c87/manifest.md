# Review manifest — Batch 4 Unit 12 (first full review: engine + TC)

- Request: Space Lead brief (Herdr w324), cubrid-code-review + cubrid-review-intake, standing publication authorization.
- Reviewer identity: vimkim (gh api user). Engine PR author: hornetmj. TC PR author: app/cubrid-tc-sync-bot (TC content by hornetmj).
- Snapshot time: 2026-12-11T10:33Z

## Engine: CUBRID/cubrid#8974
- base ref develop; merge-base 8af5558c64ae102e2148f75e33bfb8a44797ff01; head 8a56c8717501a89358cbd1e5dbd9b7a58d2a1818
- comparison: git diff 8af5558c64ae102e2148f75e33bfb8a44797ff01 8a56c8717501a89358cbd1e5dbd9b7a58d2a1818
- patch sha256: d89610c74d8b983c4ab0eadd2d411c2d35360b76f43ffdb9eaed0e2735c047de
- changed paths: src/storage/catalog_class.c (+4/-2). No renames, binaries, submodules.
- worktree: /home/vimkim/gh/cb/CBRD-28600 (clean, HEAD == head, cubrid-role=review)

## TC: CUBRID/cubrid-testcases-private-ex#5481
- base ref develop; merge-base 57e5665dbe5ce3f5588c89c25493c22f243e3173; head d162bbda8693928579637fd11d72a232320d613f
- comparison: git diff 57e5665dbe5ce3f5588c89c25493c22f243e3173 d162bbda8693928579637fd11d72a232320d613f
- patch sha256: becc6322a419dc92488d4c7dbec17c540a7c7cde269016adb8e15370793bad9d
- changed paths: shell/_06_issues/_26_2h/cbrd_28600/cases/cbrd_28600.sh (+102, new)
- worktree: /home/vimkim/gh/cb/CBRD-28600-pr-5481 (clean, HEAD == head)

## Policy / spec
- CUBRID AGENTS.md, src/AGENTS.md; /home/vimkim/my-cubrid/CUBRID.md; TC repo AGENTS.md, shell/AGENTS.md, shell/rules/{test-perspectives,writing-rules}.md
- Spec: JIRA CBRD-28600 (PR description summarizes); no separate design doc.

## Budget
- Mode: bounded (no user absolute budget). No hard cap enforced; overshoot possible.
- Envelope: 3 reviewer agents + coordinator. Targets: each reviewer ≤ ~45 min wall / finite path scope; coordinator reserves verification (head debug build + focused shell TC run) and publication.
- Telemetry: none per-agent available.

## Agents (pstack interrogate reviewers: opus, sonnet) — actual: 3 agents, no retries
| Seat | Model | Roles | Report writer |
|---|---|---|---|
| engine-core | opus (xhigh) | Systems + Storage + Recovery; shared Q1 | coordinator saves returned text to reviewer-engine-core/report.md |
| engine-boundary | sonnet (xhigh) | Concurrency + HA + caller/consumer impact; shared Q1 | coordinator saves to reviewer-engine-boundary/report.md |
| tc | sonnet (xhigh) | TC rulebook + bug-path adequacy | coordinator saves to reviewer-tc/report.md |
- Verification resources: coordinator owns build (debug_gcc preset, $CUBRID=/home/vimkim/.cub/install/CBRD-28600/debug_gcc) and runtime TC runs; reviewers are read-only (no DB/service runs).

## Outcome
- Engine: no-confirmed-findings, blocking 0, follow-up no. TC: no-confirmed-findings, blocking 0, follow-up no.
- Run directory (local): /home/vimkim/.local/state/cubrid-code-review/runs/pr-8974-8a56c871
