# Manifest: code review of CUBRID/cubrid#8979 and private-ex#5487 (Batch 5 Unit 14)

- Request: Space Lead brief (Herdr CBRD-28272-pr-8979-review), cubrid-code-review + cubrid-review-intake.
- Snapshot time: 2026-12-11 (UTC+9), recorded at scope pin.
- Reviewer identity: gh login vimkim (not PR author; engine author hornetmj, TC author app/cubrid-tc-sync-bot).

## Engine: CUBRID/cubrid#8979
- base ref develop @ 7c02f03bcbb62165edde8970b5f4dce16ea41f6a (== merge-base 7c02f03bcbb62165edde8970b5f4dce16ea41f6a)
- head CBRD-28272-relocated-serial-write @ 23775ba7320f14ed19ed392706bca917ae04e34b
- comparison: git diff 7c02f03bcbb62165edde8970b5f4dce16ea41f6a 23775ba7320f14ed19ed392706bca917ae04e34b
- engine.patch sha256 9d7ae1cab4659d495e7d85d36ac982ab44dcb283b4dcd56fc08362a21fde0ad6 (review-flow draft diff.patch sha256 5cf4d53c... differs in format only; git diff above is authoritative)
- changed paths: src/query/serial.c (+113/-43), src/storage/heap_file.c (+128/-15); no renames, binaries, submodules.
- worktree /home/vimkim/gh/cb/CBRD-28272 (clean, HEAD == head)

## TC: CUBRID/cubrid-testcases-private-ex#5487
- base develop @ 57e5665dbe5ce3f5588c89c25493c22f243e3173 (== merge-base), head tc/pr-8979 @ 0e3d9ec3805aa8ed9c7431d6e11ca660e6e7a517
- comparison: git diff 57e5665dbe5ce3f5588c89c25493c22f243e3173 0e3d9ec3805aa8ed9c7431d6e11ca660e6e7a517
- tc.patch sha256 11be0c88694d6fbb25aaa78174eaad83cb6a1fd27181e4bd124fa912e04ce49d
- changed path: shell/_06_issues/_26_2h/cbrd_28272/cases/cbrd_28272.sh (new, +153)
- worktree /home/vimkim/gh/cb/CBRD-28272-pr-5487 (clean, HEAD == head)

## Policy and specs
- /home/vimkim/my-cubrid/CUBRID.md, AGENTS.md (engine root), src/AGENTS.md; TC repo AGENTS.md, shell/AGENTS.md, shell/rules/*.md
- JIRA CBRD-28272 (PR body is the operative spec), split-out gap CBRD-28741, CBRD-28801 fallback.

## Budget
- Mode: bounded (no user absolute budget). No hard cap enforced; prompt targets only; overshoot possible.
- pstack: interrogate reviewers = opus, sonnet; effort xhigh (budget: large).
- Envelope: 4 reviewer agents + coordinator (~30% reserved for replay, build, focused TC run, publication).
- Per-reviewer target: assigned paths only, ~60 tool calls, report by checkpoint; no nested agents.

## Planned agents (Claude Code in-process; coordinator writes reviewer reports verbatim)
| Agent | Model | Scope | Report |
|---|---|---|---|
| systems+storage | sonnet | serial.c call sites, HEAP_GET_CONTEXT lifecycle, error paths, page ownership, recdes buffers in heap_update_relocation | reviewer-systems/report.md |
| concurrency | opus | latching in NEXT VALUE/write-back, ordered fix, page_was_unfixed re-merge, ALTER vs NEXT VALUE interleavings | reviewer-concurrency/report.md |
| recovery | opus | RVHF_SERIAL_DDL_UPDATE_UNDO v2 on forward slot, redo RVHF_UPDATE type, rollback/restart, v1 compat | reviewer-recovery/report.md |
| ha+tc | sonnet | HA applier path, repl/supplemental logs, TC #5487 correctness and rulebook | reviewer-ha-tc/report.md |

Coordinator owns: debug build/install (just configure-build-and-install), focused shell TC run, static check, replay.

## Run record
- 20:20 KST: host restart (memory and swap pressure) interrupted the reviewers and the local build at 98/1697 steps. The user then barred local compiles. All four reviewers were resumed from their transcripts with a source-only constraint, and none was relaunched.
- Coordinator checks run: cubrid-tc-rules-check (head SHA), cubrid-ci status, cubrid-tc-health, cubrid-tcc history, the TC delta between the CI-tested revision and the head, and the source of `Num_relocated_recs`.
- PR heads rechecked before publication: unchanged.
