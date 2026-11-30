# Review manifest — CUBRID/cubrid PR #8844 (CBRD-28051), attempt 1

- Request: `cubrid-pr-flow` self-review of the Draft PR at the pinned head (author `vimkim`).
- Comparison mode: PR; `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 42671ec18852ac708933aa45e42dc3b9de26497b`.
- Base (PR base ref, `develop`): `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`; head `42671ec18852ac708933aa45e42dc3b9de26497b`; merge base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`.
- Patch: 7 files, +256/−24, sha256 `6535919f1758dd52ef0efa9dca5110bcd610c786e8714677e549128a8dcc3441`.
- Snapshot: 2026-11-30; PR head/base rechecked unchanged before publication.
- Source: clean review worktree at the pinned head (`cubrid-role = review`).
- Policies: personal CUBRID policy, repository `AGENTS.md`; specification = PR body and CBRD-28051.

## Budget
- Mode: bounded default; no user absolute budget; no hard cap enforced; overshoot possible.
- Envelope: 3 reviewers (combined roles for a 256-line change) + coordinator reservation for build, runtime replay, adjudication and publication.
- Per-reviewer target: about 80 tool calls, read-only source analysis; coordinator owned build and all runtime checks (serial, one private `testdb`).
- Telemetry: none for per-agent attribution beyond subagent tool/token counts.

## Agents
| Agent | Model | Roles | Report |
|---|---|---|---|
| R1 | opus | Systems; shared Q1; Q2 check | reviewers/r1-systems.md |
| R2 | sonnet | Concurrency + recovery; shared Q2 | reviewers/r2-concurrency-recovery.md |
| R3 | sonnet | Storage/performance + HA/compatibility; shared Q1 | reviewers/r3-storage-ha.md |

Model pool from the pstack `interrogate reviewers: opus, sonnet` setting. Reviewer reports were returned as subagent text and saved verbatim by the coordinator; the published copies shorten local home-directory paths to `~/`.

## Verification resources
- Build: `just configure-build-and-install`, preset `debug_gcc`, per-worktree install prefix.
- Runtime: `cub-workenv init` → private `testdb` (16K pages); `csql -S` replays; ctest `test_oos_sql_{ddl,bigone,storage}`; gtest `test_oos_workspace`.
