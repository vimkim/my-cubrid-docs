# Review manifest — CUBRID/cubrid#8981

- Repository: CUBRID/cubrid
- Request: cubrid-code-review of PR #8981 (CBRD-28433), delegated by Herdr Commander w2P2 via cubrid-review-intake Step 4; standing publication + formal-review authorization (vimkim).
- Comparison mode: PR (merge base -> head)
- Base SHA (develop): cc83b86d2a7d1d26cd5fdabea453c4a4ab5ca536
- Head SHA: 062d9689d33e087306d83a1caf3af9b94d14ee71
- Merge base: cc83b86d2a7d1d26cd5fdabea453c4a4ab5ca536 (equal to base; head merges base)
- Comparison command: `git diff cc83b86d2a7d1d26cd5fdabea453c4a4ab5ca536 062d9689d33e087306d83a1caf3af9b94d14ee71`
- Patch SHA-256 (run dir diff.patch): 7ae4e16377b7e453f22feada0fbcd3ce3542005c26796d47087f214929536d2f (content identical to intake diff.patch; only `index` abbreviation length differs)
- Changed paths: `M src/transaction/locator_sr.c` (+2/-0); no renames, deletions, submodules, binaries.
- Snapshot time: 2026-12-09 (UTC+9), worktree /home/vimkim/gh/cb/CBRD-28433 clean at head.
- Policies: /home/vimkim/my-cubrid/CUBRID.md, worktree AGENTS.md, src/AGENTS.md, AGENTS.override.md. Spec: JIRA CBRD-28433 (PR description summarises it); no separate design spec — not required for a 2-line cleanup-init fix.

## Budget
- Mode: bounded (default; no explicit user ceiling). No hard cap enforced; overshoot possible.
- Telemetry: none available per agent; usage unknown.
- Total envelope: 2 reviewer agents + coordinator; each reviewer scoped to `redistribute_partition_data()` plus heap_scancache_start/end and pgbuf watcher helpers; target ~20 min wall each. Coordinator reservation: adjudication, CI evidence collection, static check, publication.
- Checkpoint: on reviewer return; no restart.

## Planned agents
| Seat | Roles combined | Model / effort | Report path | Writer |
|---|---|---|---|---|
| A | Systems + Recovery + Storage | opus / xhigh (pstack `interrogate reviewers`) | reviewer-systems-recovery/report.md | coordinator (Claude Code in-process subagent returns text) |
| B | Concurrency + HA + Storage | sonnet / xhigh | reviewer-concurrency-ha/report.md | coordinator |

Shared challenge (both seats, independent): "On head, can any path reach `exit:` of redistribute_partition_data() with scan_cache.page_watcher holding a non-NULL pgptr that this function does not own (or an uninitialized/stale watcher), and does the added init change any successful-path behavior?"

Verification ownership: coordinator (CI evidence via cubrid-ci, cubrid-static-check). No build/runtime tests by reviewers (source-read only on shared pinned checkout).

## Actual run
- Agents: 2 (Seat A opus/xhigh ~398 s, 140,966 tokens; Seat B sonnet/xhigh ~337 s, 154,922 tokens; harness-reported). No retries, no continuation agents.
- Coordinator (local run dir, not published): spot checks (evidence/coordinator-spot-checks.txt), CI evidence (evidence/gh-pr-checks.txt, evidence/cubrid-ci-status.txt, evidence/gha-ci-run.json). cubrid-static-check exited 2 (no compile db) — evidence/static-check.err.
- No hard cap enforced; envelope met; account-level usage attribution unavailable.
