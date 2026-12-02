# Review manifest — CUBRID/cubrid#8847

- Repository: CUBRID/cubrid
- Request: Herdr Commander kickoff (tracker 1165), review PR #8847, draft only (no my-cubrid-docs push, no GitHub post)
- PR: https://github.com/CUBRID/cubrid/pull/8847 — [CBRD-28341] Stop the checkpoint daemon before the page buffer daemons at server shutdown (author hornetmj)
- Comparison mode: PR, merge-base..head
  - Base ref: develop (origin/develop at snapshot: f08c159c3173c6a98f0b46e67bef94b4e9561c42)
  - Merge base: 26c69b7c6962fc56f69a7273a6b2fb225e1a030e
  - Head: d360869c573f1b5f3d5bdcff511749d20fa62054
  - Command: `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e d360869c573f1b5f3d5bdcff511749d20fa62054`
  - Patch SHA-256: e81562beca273f3d9c2cb2a87906c53f34555596fe94ec926f56577a5c769f30 (pr.patch)
- Snapshot time: 2026-12-02 ~20:30 KST
- Checkout: /home/vimkim/gh/cb/CBRD-28341 (clean, HEAD = head SHA, cubrid-role=review)
- Changed paths (4, no renames/binaries/submodules): src/storage/page_buffer.c, src/transaction/boot_sr.c, src/transaction/log_manager.c, src/transaction/log_manager.h
- Policy: /home/vimkim/gh/cb/CBRD-28341/AGENTS.md, /home/vimkim/my-cubrid/CUBRID.md, AGENTS.override.md. AGENTS.user.md absent.
- Specification: PR description + CBRD-28341 (brief.md). No separate spec document.

## Budget
- Mode: bounded (no absolute user budget). No hard cap enforced; overshoot possible.
- Account: Claude ai3; quota telemetry not available in-session.
- Envelope: 3 in-process reviewers + coordinator verification reserve (~30% of the envelope). Target per reviewer: assigned scope below, source-level tracing plus at most light probes; no full builds by reviewers.
- Checkpoint: after reviewer reports return; coordinator replays any candidate before acceptance.

## Planned agents
| Seat | Model / effort | Scope | Report writer |
|---|---|---|---|
| reviewer-shutdown-concurrency | opus / xhigh | Concurrency + daemon lifetime on both shutdown paths, wake graph (shared question Q1) | coordinator saves returned text |
| reviewer-recovery-checkpoint | sonnet / xhigh | Recovery, checkpoint/flush/log_final, durability, error-path ordering (shared question Q1) | coordinator saves returned text |
| reviewer-systems-ha | sonnet / xhigh | C/C++ systems, SA/CS variants, assert semantics, HA daemons and HA shutdown | coordinator saves returned text |

Model pool from ~/.claude/rules/pstack-models.md (`interrogate reviewers: opus, sonnet`). Effort from `budget: large (xhigh)`.
Verification ownership: coordinator only (no reviewer builds or server runs).
