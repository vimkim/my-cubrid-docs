# Review manifest — CUBRID/cubrid PR #8369 (CBRD-27884)

- Repository: CUBRID/cubrid; PR https://github.com/CUBRID/cubrid/pull/8369
- Request: cubrid-pr-flow review, attempt 1, pinned head 1c88c9da614efc872aef03eac48c43f8a2e58639
- Comparison mode: PR (merge base -> head)
- base_sha (develop): a76b0c0f689b3148eb70d63901817872bfbdd3ce
- head_sha: 1c88c9da614efc872aef03eac48c43f8a2e58639
- merge_base_sha: a76b0c0f689b3148eb70d63901817872bfbdd3ce (head is a merge of develop, so merge base == base)
- Command: git diff a76b0c0f689b3148eb70d63901817872bfbdd3ce 1c88c9da614efc872aef03eac48c43f8a2e58639
- Patch SHA-256: 8d375faa0a2565db0a797f4d41e0e745ded6681df979be842d26cb9a3de7dc6c (patch.diff)
- Changed paths: M src/storage/heap_file.c (+64/-75). No renames, deletions, submodules, or binaries.
- Snapshot time: 2026-12-04 (KST)
- Checkout: /home/vimkim/gh/cb/CBRD-27884-pr-8369, clean, HEAD == pinned head, branch cubrid-role=review
- Policies: AGENTS.md (root), src/AGENTS.md, /home/vimkim/my-cubrid/CUBRID.md, cubrid-common workflow policy
- Specification: PR description + CBRD-27884 (refactor, "no behavior change"). No separate design spec required.
- Linked TC PRs: CUBRID/cubrid-testcases#3991 (tc/pr-8369, 0 changed files), CUBRID/cubrid-testcases-private-ex#4700 (tc/pr-8369, 0 changed files)

## Budget

- Mode: bounded (no user-supplied absolute budget). No hard cap enforced; overshoot possible.
- Telemetry: none available per agent (account-wide usage only).
- Envelope: 2 reviewer agents (target ~25 tool calls each) + coordinator replay/build/publication reserve.
- Enforcement: none (prompt targets only).

## Agents

| Seat | Model | Roles | Report path | Writer |
|---|---|---|---|---|
| reviewer-systems | opus (pstack `interrogate reviewers`) | Systems + Recovery + HA | reviewer-systems/report.md | coordinator saves returned text verbatim |
| reviewer-lob | sonnet (pstack `interrogate reviewers`) | Concurrency + Storage/perf | reviewer-lob/report.md | coordinator saves returned text verbatim |
| coordinator | opus | token replay, build, static check, TC review, adjudication | report.md | coordinator |

Shared challenge (both seats, independent): is the refactor exactly behavior-preserving on every success and error path at both call sites?
