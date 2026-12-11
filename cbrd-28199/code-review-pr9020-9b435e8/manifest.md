# Review manifest — CUBRID/cubrid#9020 + CUBRID/cubrid-testcases-private-ex#5543 (CBRD-28199)

- Request: Batch 5 Unit 13, first full review (engine + TC), cubrid-code-review + cubrid-review-intake; standing publication/review authorization for vimkim.
- Snapshot time: 2026-12-11 ~20:15 KST
- Engine: CUBRID/cubrid#9020 (author hornetmj), base develop d4aef363ca9d83a841cbebee210405b77a050a8e (= merge-base), head 9b435e8933974c874f24b163752711a3b8e26d27
  - Comparison: `git diff d4aef363ca9d83a841cbebee210405b77a050a8e 9b435e8933974c874f24b163752711a3b8e26d27`
  - Patch: engine.patch sha256 eeedafb343dbce33e8e545028dedd61d483788086c07e212c799872d5c872d27 (same as review-flow draft modulo index-line abbreviation)
  - Files: M src/base/perf_monitor.c, M src/base/perf_monitor.h, M src/transaction/boot_sr.c (+32/-12)
  - Author-tested commit aee23af97f51: zero diff vs head on the three files.
  - Worktree: /home/vimkim/gh/cb/CBRD-28199 (clean, HEAD == head, branch cubrid-role=review)
- TC: CUBRID/cubrid-testcases-private-ex#5543 (author app/cubrid-tc-sync-bot), base develop 0b75fa1eb639eb0d1a38d1a33f51884ec39de7e6 (= merge-base), head 7109d164d01d877769cd52c550f335347ce2215b
  - Comparison: `git diff 0b75fa1eb639eb0d1a38d1a33f51884ec39de7e6 7109d164d01d877769cd52c550f335347ce2215b`
  - Patch: tc.patch sha256 f2d1e5e4ab646d3c9b1db34bdc1cdeeb048d34c23c0c8c7a52534f0eb3b80ecc
  - Files: A shell/_06_issues/_26_2h/cbrd_28199/cases/XaProbe.java, A shell/_06_issues/_26_2h/cbrd_28199/cases/cbrd_28199.sh
  - Worktree: /home/vimkim/gh/cb/CBRD-28199-pr-5543 (clean, HEAD == head)
- Policies: /home/vimkim/my-cubrid/CUBRID.md, cubrid-common workflow policy, worktree AGENTS.md, TC repo AGENTS.md + rulebook (cubrid-tc-rules-check). No separate spec; JIRA CBRD-28199 + PR description.

## Budget
- Mode: bounded (no user absolute budget). No hard cap enforced; overshoot possible. Telemetry: none per-agent.
- Envelope: 3 reviewers + coordinator. Coordinator reserve: head debug build + focused shell TC replay (cbrd_28199) + adjudication + publication.
- Per-reviewer target: assigned scope only; checkpoint after primary invariants; no nested agents.

## Agents (Claude Code in-process subagents; coordinator writes their reports verbatim)
| Seat | Model/effort | Scope | Report |
|---|---|---|---|
| engine-systems (Systems+Concurrency+Storage/perf) | opus / xhigh | all 3 engine files; perfmon slot indexing completeness; SA/SERVER/CS compile variants; SA threading | reviewer-engine-systems/report.md |
| engine-recovery (Recovery+HA+SA runtime callers) | sonnet / xhigh | SA restart recovery, in-doubt tran index allocation, 2PC, boot_sr unregister path, createdb/utilities perfmon_initialize; HA applicability | reviewer-engine-recovery/report.md |
| tc (TC correctness/rulebook) | sonnet / xhigh | both TC files; rulebook check with head SHA; determinism/cleanup/flakiness; does it catch the regression | reviewer-tc/report.md |

Shared challenge Q1 (engine-systems + engine-recovery, independent): After this change, does any SA_MODE or SERVER_MODE path still index pstat_Global.tran_stats / is_watching (or other per-tran perf arrays) with a raw transaction index that can be >= n_trans, or does the SA row-1 mapping produce unsafe/wrong behavior (multi-threaded SA writers, recovery/in-doubt transactions attributed to row 1, createdb n_trans)?

Verification resources: coordinator owns build (build_preset_debug_gcc, install ~/.cub/install/CBRD-28199/debug_gcc) and runtime TC replay; reviewers are read-only and must not build/run servers.

## Run record (appended at completion)
- 20:20 host restart (memory/swap pressure) interrupted all three reviewers and the first build; reviewers were resumed from their transcripts (not restarted).
- Coordinator build: debug_gcc at 9b435e8933, CMAKE_BUILD_PARALLEL_LEVEL=8 after checking free -h / uptime (200Gi available, load 6); then cubrid-jdbc submodule initialized (f747cda06e0c) and reinstalled for the JDBC jar.
- Coordinator replays (cubrid-testkit, contained, 1 slot): r9020a setup NOK (no jdbc jar, retained), r9020b TC OK 5/5, r9020c probe copy (checkdb -S, ;.hist on/off/on) OK 7/7.
- Static check: cubrid-static-check d4aef363ca 9b435e8933 -> 0 new findings.
- Actual agents: 3 (engine-systems opus/xhigh, engine-recovery sonnet/xhigh, tc sonnet/xhigh). Reports saved verbatim by the coordinator.
