# Manifest: PR #8844 review attempt 7

- Repository: CUBRID/cubrid, PR #8844 (CBRD-28051), author vimkim, base `develop`
- Request: `cubrid-pr-flow` review attempt 7 (strict rules 1-7), with linked TC PR review (rule 4)
- Comparison: PR mode, `git diff fc874e82ad819596628c9503d260dfd7b7b0756a 492c57463761a38f95fed392c5645e379675d479`
  - base = merge base = `fc874e82ad819596628c9503d260dfd7b7b0756a`
  - head = `492c57463761a38f95fed392c5645e379675d479`
  - patch.diff sha256 `7ff67086b4fe55f06b7b3c6bcb02b9fc2430145a69b66d1baa3644ef9484737f` (10 files, +561 -29)
  - incremental `git diff 171a4991d1b545c5a80eea324c19f763251ed2cc 492c57463761a38f95fed392c5645e379675d479`: delta.diff sha256 `6e65b267a850c66a7829c8c73a3e6912486de44bb68d1168f99b2d07f3357475` (1 file, src/query/execute_schema.c, +18 -4; one commit 492c574637)
- TC PRs: CUBRID/cubrid-testcases#4582 `tc/pr-8844` at `b35ae02a27fcfea078d070b2e9a1419ba461666a` (base develop, merge base `464d9f6c32`); CUBRID/cubrid-testcases-private-ex#5283 `tc/pr-8844` at `6167d3f4c3db46d640d6c972e6dcf5379805bf86`
- Snapshot: 2026-12-03 KST
- Policy/spec: worktree AGENTS.md, /home/vimkim/my-cubrid/CUBRID.md, cubrid-testcases `sql/AGENTS.md`, `sql/rules/writing-rules.md`, `sql/rules/test-perspectives.md` (origin/develop); private-ex `shell/` rulebook (see TC section)
- Budget: bounded default mode, no explicit user limit, no hard enforcement (`none`), no usage telemetry. Envelope: coordinator delta review + replays + one TC-rulebook reviewer agent; coordinator reserves verification.
- Agents:
  | Agent | Model | Scope | Report path | Writer |
  |---|---|---|---|---|
  | TC rulebook reviewer | opus (pstack `judgment and prose`) | both TC PRs vs rulebooks | reviewer-tc/report.md | coordinator saves returned text |
  | Coordinator | claude-opus-5-5 | engine delta, replays, CTP run, adjudication | report.md | coordinator |
- Verification resources (coordinator-owned, serial): install `~/.cub/install/CBRD-28051-pr-8844/debug_gcc` (commit 492c574), DBs revdb7, revdb7b, testkit attempts `~/tk/a7` (setup failure kept), `~/tk/a7b`
