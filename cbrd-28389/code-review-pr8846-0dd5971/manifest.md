# Review manifest — CUBRID/cubrid#8846

- Request: Herdr Commander kickoff (tracker 1165) → `/cubrid-review-intake 8846` → `cubrid-code-review`, draft-only (no my-cubrid-docs push, no GitHub post).
- Repository: CUBRID/cubrid; PR https://github.com/CUBRID/cubrid/pull/8846 (author hornetmj), base `develop` ← head `CBRD-28389-discard-waiter-bit`.
- Comparison mode: PR, merge base → head.
  - head: 0dd59712ff609b9dfa60538dffb377f8b21f1b1d
  - merge base (= head parent): fe55e3d2eeb5d1622ab74f604314df4331d73f0f
  - origin/develop at snapshot: db2840352a97d1ece16de406aab9024e889fb554 (moved; 3 later page_buffer.c commits: 18607263cc, f4c1a82107, 2c48c513d8; `git merge-tree` clean)
  - command: `git diff fe55e3d2eeb5d1622ab74f604314df4331d73f0f 0dd59712ff609b9dfa60538dffb377f8b21f1b1d`
  - patch sha256: a2d83bcc32d027b3b59bc8d0aac0784abcc274adaff496011f5c8c3f4b082b47 (of the `git diff` output above)
- Changed paths: `src/storage/page_buffer.c` (+2/−2). No renames, deletions, submodules, binaries.
- Snapshot time: 2026-12-02 (KST evening).
- Source read from a clean review worktree at head.
- Policy: repo AGENTS.md; personal CUBRID policy; spec: JIRA CBRD-28389 (not fetched; PR description used).
- Budget mode: bounded (no explicit user limit). Account ai3 has little weekly quota → small envelope: 2 reviewers (~40 + ~35 tool-call targets) + coordinator reservation for adjudication/report. No hard cap enforced; targets are prompt-only.
- Agents (Claude Code in-process, general-purpose; coordinator saves report text verbatim):
  - reviewer-concurrency — model opus — Q1 (shared), Q2 flush-wait/wake protocol, Q3 sole-setter claim, develop drift interaction — report [reviewers/r1-concurrency.md](reviewers/r1-concurrency.md)
  - reviewer-systems-storage — model sonnet — Q1 (shared), discard_page callers/contract, recovery/HA applicability — report [reviewers/r2-systems-storage-recovery-ha.md](reviewers/r2-systems-storage-recovery-ha.md)
- Model pool from ~/.claude/rules/pstack-models.md `interrogate reviewers: opus, sonnet` — both used.
- Verification resources: no builds/runtime runs planned (budget); coordinator owns any replay.
