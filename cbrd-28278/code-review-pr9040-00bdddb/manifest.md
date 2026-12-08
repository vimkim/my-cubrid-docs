# Review manifest — CUBRID/cubrid#9040 (CBRD-28278), attempt 1

- Request: cubrid-pr-flow review of PR #9040 at pinned head; publish report + Korean comment; verdict.json.
- Repository: CUBRID/cubrid. Head repo/branch: CBRD-28278. Base branch: develop.
- Comparison: merge-base..head — `git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c 00bdddbcacdda69da8f566e5176abf3104e8acd6`
- base_sha: fbe655f64acfc41e3eab17456bb800b86f8398d9
- merge_base_sha: e228a2a9d0342c4c0c04950932300f467a1d3a5c
- head_sha: 00bdddbcacdda69da8f566e5176abf3104e8acd6
- Patch SHA-256: 12d3c68f44c6ce2d17777bf160513ea069daecc6843f3a267f8024d694f3a390 (patch.diff)
- Snapshot time: 2026-12-08
- Source checkout: /home/vimkim/gh/cb/CBRD-28278-pr-9040 (clean, HEAD == pinned head, cubrid-role=review)
- Policies: worktree AGENTS.md, /home/vimkim/my-cubrid/CUBRID.md, cubrid-common workflow policy.
- Specs: OOS spec via cubrid-oos-context (ADR-0008 reclaim postpone) when needed.
- Linked TC PRs: CUBRID/cubrid-testcases#4841 (tc/pr-9040, draft, changed_files=0); cubrid-testcases-private-ex: none.

## Budget
- Mode: bounded (no user absolute budget). No hard cap enforced; overshoot possible.
- pstack config: budget large (xhigh); interrogate reviewers pool: opus, sonnet.
- Envelope: 4 reviewer agents + coordinator reservation (~30%) for build/ctest replay and adjudication.
- Per-reviewer target: assigned paths only; one checkpoint; stop when invariants evidenced.
- Telemetry: none available per agent (account-wide only).

## Planned agents
| Seat | Model / effort | Scope | Report path (writer) |
|---|---|---|---|
| oos-reclaim (Storage+Concurrency) | opus / xhigh | oos_file.cpp batching, fast path, stats batching, latch holding | reviewer-oos-reclaim/report.md (coordinator saves) |
| recovery | sonnet / xhigh | oos_file.cpp reclaim vs WAL/postpone/fail-stop, behavior parity with oos_delete | reviewer-recovery/report.md (coordinator saves) |
| vacuum-latch (Concurrency+Recovery) | opus / xhigh | vacuum.c #3B, heap_oos_find_vfid_internal latch change | reviewer-vacuum-latch/report.md (coordinator saves) |
| systems | sonnet / xhigh | heap_file.c layout, scancache oos_prep cache, or_classrep flag, locator_sr, loaddb, unit tests | reviewer-systems/report.md (coordinator saves) |
- HA: not a separate seat (see coverage.md).
- Verification resources: coordinator owns the single debug_gcc build and ctest runs in this worktree (serial).
