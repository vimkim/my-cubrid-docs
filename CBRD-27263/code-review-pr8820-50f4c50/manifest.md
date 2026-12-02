# Manifest — CUBRID/cubrid#8820 review (cubrid-code-review)

- Repository: CUBRID/cubrid, PR #8820 (author hornetmj), request: Herdr Commander kickoff (tracker 1165), drafted locally, then published and posted after user approval relayed by the Commander.
- Comparison: merge-base..head, `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e 50f4c509b8e7854b1dcaf66934f598832aece611`
  - base (origin/develop at snapshot): f08c159c3173c6a98f0b46e67bef94b4e9561c42
  - merge base (= PR baseRefOid): 26c69b7c6962fc56f69a7273a6b2fb225e1a030e
  - head: 50f4c509b8e7854b1dcaf66934f598832aece611
  - patch (output of the diff command above): sha256 cb036e769089767eac81f268e280ed8b37256ad570b843922fffc9c6a310969f (same content as cubrid-review-flow diff.patch apart from index abbrev / hunk headers)
- Snapshot time: 2026-12-02T12:10Z
- Changed paths: src/storage/page_buffer.c (+116/-16). No renames, deletions, submodules, binaries.
- Source checkout: a clean review worktree at the head SHA.
- Companion TC PR: CUBRID/cubrid-testcases-private-ex#5253 head 0a94c2c3bc984bfac98734163fd4fc6c97c09474 (tc/pr-8820 -> develop), 2 new files; reviewed by coordinator.
- Policies: repository AGENTS.md, personal CUBRID workflow policy, cubrid-common workflow policy. Spec: JIRA CBRD-27263 (PR description used as intent).
- Budget: bounded mode (no absolute budget from user). Telemetry: none available in harness; no hard cap enforced. Envelope: 3 in-process reviewers + coordinator verification (~30% reserved for coordinator replay and TC review). Quota rule: stop on rate limit and write handoff.
- Planned agents (Claude Code in-process general-purpose subagents; coordinator saves returned text verbatim to report path):
  - reviewer-concurrency — model opus, effort xhigh — report returned inline, saved locally by the coordinator
  - reviewer-systems — model sonnet, effort xhigh — report returned inline, saved locally by the coordinator
  - reviewer-vacuum (storage/recovery/vacuum consumer) — model sonnet, effort xhigh — report returned inline, saved locally by the coordinator
- HA role: not applicable — change is in-memory BCB counter bookkeeping; no log record, replication item, or on-disk format change (coordinator to confirm no log/HA path touched).
- Verification resources: coordinator owns any build/runtime; reviewers source-read only (shared read of pinned clean checkout).
