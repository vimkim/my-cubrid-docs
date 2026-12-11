# Manifest — cubrid-code-review, CUBRID/cubrid#8914 + CUBRID/cubrid-testcases-private-ex#5397

- Request: Batch 5 Unit 15, first full review (engine + TC), from Space Lead brief (cubrid-review-intake standing authorization).
- Snapshot time: 2026-12-11 ~11:15 UTC (live SHAs rechecked via gh pr view).
- Engine: CUBRID/cubrid#8914, author hornetmj, base develop bb59e59b4f2906847434e6340507b5b8185ca310 (== merge-base), head 3afbd7dbb4caca8eb44755a009ca82c2d128ca32.
  - Comparison: `git diff bb59e59b4f2906847434e6340507b5b8185ca310 3afbd7dbb4caca8eb44755a009ca82c2d128ca32` — 18 files, +913/-89, sha256 6428430f4d816540b96ed95f5ca1d67d6bf817e65e4b623033ffa1d6e9c5308f (run-dir diff.patch). Staged review-flow diff sha256 c827a38b… (different framing).
  - Source: /home/vimkim/gh/cb/CBRD-27892 clean at head.
- TC: CUBRID/cubrid-testcases-private-ex#5397, author app/cubrid-tc-sync-bot, base develop 05b671881fd165791ab747b415bc8a94c08591c7, head bf4c057d2fc083fe83527f8b6ee124a556330430; 1 file +228; sha256 09e33e5a… ; worktree /home/vimkim/gh/cb/CBRD-27892-pr-5397 clean at head.
- Policies: AGENTS.md (root), /home/vimkim/my-cubrid/CUBRID.md, cubrid-common workflow policy, vimkim context. JIRA spec: CBRD-27892 (PR body used; JIRA not fetched).
- Budget mode: bounded (no explicit absolute budget). Total envelope: 6 reviewers + coordinator; reviewer target ≈ one focused session each (source tracing on assigned slice, ≤ ~150 tool calls); coordinator reservation: adjudication, build, TC run, publication. Telemetry: none per-agent; no hard cap enforced; overshoot possible.
- Models (pstack interrogate reviewers: opus, sonnet; effort xhigh per pstack budget rule).
- Runtime ownership: coordinator only (build of head with debug_gcc preset in engine worktree; TC run). Reviewers: read-only source analysis, no builds/DB runs.
- Report delivery: Claude Code in-process subagents return text; coordinator saves verbatim to reviewer-<role>/report.md.

## Run record (appended at completion)
- 2026-12-11 ~20:20 KST: host restart interrupted the 6 reviewers and the coordinator's debug build (stopped at 1166/1697; never completed, never installed).
- The user then forbade local compilation. The reviewers were resumed from their transcripts (no fresh restarts).
- Runtime probes, SA only, on existing installs, no compilation:
  - `/home/vimkim/.cub/install/develop/debug_gcc` (11.5.0.2704-cc94778), for N1;
  - `/home/vimkim/.cub/install/CBRD-28278/debug_gcc` (11.5.0.3371-1a586da), for the U1 preconditions.
- Actual agents: 6 (recovery opus, concurrency opus, storage, systems, ha, tc sonnet), effort xhigh.
- Reports were saved verbatim by the coordinator, extracted from the hand-back text.
- Final SHA recheck before publication: unchanged.
