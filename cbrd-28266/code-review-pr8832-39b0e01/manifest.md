# Review manifest — CUBRID/cubrid#8832

- Request: Herdr Commander kickoff (tracker 1165): review engine PR #8832 and TC PRs cubrid-testcases#4568, cubrid-testcases-private-ex#5270. **Draft only** — no my-cubrid-docs push, no GitHub post without user approval.
- Comparison mode: PR (merge base → head)
  - base (develop at PR metadata): 743afa76c3e96dbb4c1f7c08b47f0f82d495ec50
  - merge base: 743afa76c3e96dbb4c1f7c08b47f0f82d495ec50
  - head: 39b0e012260cef64b3e1503d1bee940c648edc26
  - command: `git diff 743afa76c3e96dbb4c1f7c08b47f0f82d495ec50 39b0e012260cef64b3e1503d1bee940c648edc26`
  - patch: local pinned.patch sha256 3aaf2861a9d314ea25ae003ac862d293d18965d105afb58fd5e7cdbe1d522b70; 11 files, +545/-18; no renames, deletions, submodule or binary changes.
- TC PRs: cubrid-testcases#4568 head 576d5254846917bfc10048877a50f6c8b56e5719 (tc/pr-8832 → develop); cubrid-testcases-private-ex#5270 head 1bdfa67c9645e5eac42f1a9e799f050da124d2b6.
- Snapshot time: 2026-12-02T12:06Z
- Checkout: /home/vimkim/gh/cb/CBRD-28266 (clean, HEAD = head; branch.cubrid-role=review)
- Policies: AGENTS.md, src/AGENTS.md, /home/vimkim/my-cubrid/CUBRID.md, cubrid-code-review skill + references.
- Spec: PR description (brief.md), JIRA CBRD-28266 (not fetched; PR text used as intent).
- Budget mode: bounded (no absolute user budget). No hard cap enforced; targets are prompt-level (~40-45 tool calls per reviewer). Coordinator reserves build/unit-test replay and adjudication. Account ai0; quota rule: stop and hand off on rate limit.
- Models: pstack `interrogate reviewers: opus, sonnet`.

| Agent | Model | Assignment | Report path | Writer |
|---|---|---|---|---|
| Systems + validation | sonnet | system_parameter.c/h, util_common.c, network_interface_sr.cpp error paths, unit tests | local reviewer report (summarized in report.md) | coordinator |
| Concurrency/MVCC | opus | log_manager.c catalog read snapshot, log_tran_table.c DBA check, handler context | local reviewer report (summarized in report.md) | coordinator |
| Compat/HA/protocol | opus | all producers of PRM_SET/GET_PARAMETERS, broker/HA/utilities, mixed versions, client error handling | local reviewer report (summarized in report.md) | coordinator |
| Storage/perf, Recovery | — | Not applicable: no page/WAL/redo/undo change; log_manager.c change only touches a heap read snapshot (no log record) — folded into Concurrency. | — | — |

- Shared challenge A (Systems sonnet + Compat opus): can a legitimate previously-succeeding request now be refused by the server check?
- Shared challenge B (Concurrency opus only): side-effect-freeness of cdc_find_user_info with catalog snapshot — missing second independent seat (budget), recorded as gap.
- Verification resources: coordinator-owned scratch debug build (preset debug_gcc, -DUNIT_TEST_SYSTEM_PARAMETER=ON) at a scratch build directory, logs in local logs. No DB started by reviewers.
