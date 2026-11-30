# Review manifest — CUBRID/cubrid PR #8837 (CBRD-28017), attempt 1

- Repository: CUBRID/cubrid; PR https://github.com/CUBRID/cubrid/pull/8837 (author vimkim, draft, base `develop`, head `CBRD-28017`)
- Request: cubrid-pr-flow self-review gate, cubrid-code-review, attempt 1
- Comparison mode: PR (merge base → head)
- Base SHA: 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5
- Merge-base SHA: 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5
- Head SHA: 9316071c5f5542cdf93fa517376aa26d1d28f99e
- Command: `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 9316071c5f5542cdf93fa517376aa26d1d28f99e`
- Patch SHA-256: e26b36f6c1f6f925497b0310541262088a4ad656d652f3bf836665a745b3a629
- Snapshot time: 2026-11-30
- Source: clean ticket worktree /home/vimkim/gh/cb/CBRD-28017-pr-8837 at head SHA
- Policies: worktree AGENTS.md, /home/vimkim/my-cubrid/CUBRID.md, cubrid-common workflow policy
- Specifications: JIRA CBRD-28017 (PR body summarizes); OOS spec not required for this error-path change
- Budget mode: bounded (no absolute budget given). Targets: ~30 tool calls / 25 min per reviewer; total envelope 2 reviewers + coordinator (build, ctest oos, adjudication, publication). No hard cap enforced; telemetry: none per agent.
- Agents:
  - reviewer-systems-concurrency: model opus, general-purpose subagent, report written by coordinator (verbatim) to reviewer-systems-concurrency/report.md
  - reviewer-storage-recovery-ha: model sonnet, general-purpose subagent, report written by coordinator (verbatim) to reviewer-storage-recovery-ha/report.md
- Verification resources: coordinator owns the debug_gcc build and `ctest -R oos` in the ticket worktree (serial).
