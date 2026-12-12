# Review manifest — CUBRID/cubrid#9103 (+ CUBRID/cubrid-testcases-private-ex#5657)

- Request: Batch 8 Unit 21 first full review (Space Lead, Herdr Space CBRD-28304-pr-9103-review), standing publication authorization.
- Engine: CUBRID/cubrid#9103 author hornetmj, base develop 7ee2c5f87b558abecb5881f6192640bdbadf8ccc (== merge-base), head 01722a217c5c1566ffe5d3b76c603362090a7f1d
- Comparison: `git diff 7ee2c5f87b558abecb5881f6192640bdbadf8ccc 01722a217c5c1566ffe5d3b76c603362090a7f1d` (6 files, +279/-27), patch sha256 027711076f858fb040ace03e55b080ed8a7621c1675bdaf6ca067382543f630f
- TC: CUBRID/cubrid-testcases-private-ex#5657 author app/cubrid-tc-sync-bot, base ff95c088506b9e9a7b11d7cbbb20bf7a06e3a172, head 3043eff084023c5cee5b5924ed0f1ae970dd3635 (1 file, +147)
- Snapshot time: 2026-12-12T08:35Z
- Worktrees: engine /home/vimkim/gh/cb/CBRD-28304 (clean, HEAD==head, cubrid-role=review); TC /home/vimkim/gh/cb/CBRD-28304-pr-5657
- Policies: AGENTS.md (repo), /home/vimkim/my-cubrid/CUBRID.md, cubrid-common/references/cubrid-vimkim.md, cubrid-code-review references. Spec: PR description + JIRA CBRD-28304 (brief). No separate design spec.
- Budget mode: bounded (no user absolute budget). No hard cap enforced; prompt targets only. Envelope: 4 reviewers (~1 assignment each, target ≤ ~45 min wall / single report) + coordinator reserve (build, focused TC/probe replay, adjudication, publication).
- Telemetry: none per-agent; account-wide usage not attributable.
- Models (pstack interrogate reviewers: opus, sonnet; effort xhigh):
  - reviewer-recovery: opus — recovery/WAL/undo-redo; shared question Q1
  - reviewer-systems-storage: sonnet — C correctness, header var-area, paths, fileio, vinf
  - reviewer-ha-concurrency: sonnet — restore entry points, HA/utility consumers, parallel redo globals; shared question Q1
  - reviewer-tc-ci: sonnet — TC #5657 rulebook/correctness, CI run 48518628277 attribution
- Report delivery: Claude Code in-process subagents return text; coordinator saves verbatim to reviewer-<role>/report.md.
- Verification resources: coordinator owns the local debug build (CMAKE_BUILD_PARALLEL_LEVEL=8, install /home/vimkim/.cub/install/CBRD-28304/debug_gcc) and any runtime replay; reviewers stay read-only on source and must not start servers in the shared install.
