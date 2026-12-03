# Review manifest — CUBRID/cubrid#8897 (+ TC CUBRID/cubrid-testcases-private-ex#5366)

- Request: pr-review-mgr kickoff (Herdr Space w2Y2, work-tracker #1193); local drafts only, no GitHub posts.
- Engine comparison: `git diff 09a34bf50ca317cba348ee11144a18094b6ddddf 9e4c34d1cc6e8edde2979c372040a94436624394`
  - base (develop at PR base) = merge-base = 09a34bf50ca317cba348ee11144a18094b6ddddf
  - head = 9e4c34d1cc6e8edde2979c372040a94436624394
  - changed paths: src/object/work_space.c (+8/-5), src/transaction/transaction_cl.c (+1/-1, comment only)
- TC comparison: `git diff 0c6a7c045466055d4fd4e0bc3c2024b95f32fd41 604cd9609a25a39b67e1d5eb831a088fa910d2ad` (merge-base with origin/develop → head)
  - changed paths: shell/_06_issues/_26_2h/cbrd_28576/cases/cbrd_28576.{c,sh} (new)
- Snapshot time: 2026-12-03 (KST afternoon)
- Policies: ~/my-cubrid/CUBRID.md, worktree AGENTS.md, cubrid-common SKILL.md, TC repo AGENTS.md + shell/AGENTS.md + shell/rules/writing-rules.md (origin/develop)
- Spec: CBRD-28576 (Correct Error, Minor), linked CBRD-27547.
- Budget mode: bounded (no explicit user budget). Shared Claude slot (ai0) with two other review Spaces → reduced fan-out.
  - Coordinator (Opus 5.5): systems + concurrency + storage + recovery + HA combined (3-line change), TC rulebook review, build/replay.
  - Independent challenger: 1 general-purpose subagent (Sonnet), concurrency/lifetime shared question, target ~25 tool calls, read-only, report returned as text → saved by coordinator to reviewer-concurrency-sonnet/report.md.
  - No hard cap enforced; targets only. Coordinator reservation: build + TC replay on head and base-lib.
- Verification resources: head debug_gcc build and install (coordinator only); base libcubridcs_mc relinked from the head build tree with base work_space.c; 4 contained native testkit shell attempts (base, base2, head, head2).
- Actual agents: 1 coordinator (Claude Opus 5.5) + 1 subagent (Claude Sonnet 5.5, ~23 tool calls, ~103k tokens). Retries: 0. Hard cap: none.
