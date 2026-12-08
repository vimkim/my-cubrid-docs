# Review manifest: CUBRID/cubrid#9004 (+ CUBRID/cubrid-testcases#4789)

- Request: first review of CUBRID/cubrid#9004 [CBRD-27801], draft only (no GitHub writes); Herdr Space Lead w2ZD for Commander w2P2.
- Comparison mode: PR, merge-base..head
- Base (PR baseRefOid) = merge base: 1232b013953eefdba0fafe2610ded23443a572a2
- Head: ef6582603305cd5facdb5b1e08057b2b3ad92e8d
- Command: git diff 1232b013953eefdba0fafe2610ded23443a572a2 ef6582603305cd5facdb5b1e08057b2b3ad92e8d
- Patch sha256: aefcff7ff0127fc2cc4a43143f213459355e25117ab4cd25da50f3be49ec321c (diff.patch)
- Changed paths: src/transaction/locator_sr.c (+13/-9). No renames, binaries, or submodules.
- TC PR: CUBRID/cubrid-testcases#4789 head 0d7fd88601e7b036bce6d332db4e77b7c8d70465; files sql/_36_guava/cbrd_27801/{cases/cbrd_27801.sql,answers/cbrd_27801.answer} (+307)
- TC diff: /home/vimkim/.local/state/cubrid-review-flow/drafts/cubrid-cubrid-testcases-pr-4789-0d7fd88601e7/diff.patch
- Snapshot time: 2026-12-08 (KST)
- Worktree: /home/vimkim/gh/cb/CBRD-27801 (clean, at head, cubrid-role=review)
- Policies: AGENTS.md, src/AGENTS.md, src/transaction/AGENTS.md, /home/vimkim/my-cubrid/CUBRID.md
- Spec: OOS spec via cubrid-oos-context only when needed. JIRA CBRD-27801 (description in PR brief).

## Budget
- Mode: bounded (no explicit absolute budget). No hard cap enforced; prompt targets only; overshoot possible.
- Telemetry: none per agent (account slot ai3 shared; no attribution).
- Envelope: 3 reviewer seats + coordinator reservation (~30%) for replay, adjudication, publication.
- Targets: systems ~45 min source-only; HA ~90 min incl. one debug build and one runtime probe; TC ~30 min source-only.

## Agents
| Seat | Model | Effort | Scope | Report path (writer) |
|---|---|---|---|---|
| systems (+storage/perf, recovery/concurrency N/A check) | opus | default | locator_update_index hunk, heap_attrvalue_get_key, cleanup/error paths | reviewer-systems/report.md (coordinator saves returned text) |
| ha (+build/runtime probe owner) | sonnet | default | repl_log_insert producer, or_pack_mem_value, applier consumer, other UPDATE paths; debug build + log probe | reviewer-ha/report.md (coordinator saves) |
| tc | sonnet | default | TC PR #4789 diff vs testcase rules and engine intent | reviewer-tc/report.md (coordinator saves) |

Shared challenge Q1 (systems + ha, independent): after the patch, is the key in every RVREPL_OOS_* item of a composite-RK UPDATE non-empty and equal to the RK key the slave needs, across normal/multi-row/MERGE/FK-action/partition-move UPDATE paths, with no leak or dangling new_dbvalue/midxkey buffer on success and error paths?

Verification resources: only the HA seat builds/runs (single writer of build tree and runtime). Static check: cubrid-static-check exit 2 (no compile db) — rerun by coordinator after build if available.
