# Review manifest — CUBRID/cubrid#9033 (CBRD-28312), attempt 1

- Repository: CUBRID/cubrid (head repo vimkim/cubrid, branch CBRD-28312 -> develop)
- Request: cubrid-pr-flow self-review gate, pinned head 2a3afdeaf918412d3dfae67b2cdb214da55b6b0f
- Comparison mode: PR (merge base -> head)
- base_sha: bc65b7167703e3fbff7a45a5fdd99b87043a6fe1
- head_sha: 2a3afdeaf918412d3dfae67b2cdb214da55b6b0f
- merge_base_sha: e228a2a9d0342c4c0c04950932300f467a1d3a5c
- Command: git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c 2a3afdeaf918412d3dfae67b2cdb214da55b6b0f
- Patch sha256: a86e404dc61e6534a75f36dd5d8ea8a1073e78c998646384f7d841713057b7ef (patch.diff)
- Snapshot time: 2026-12-08 (KST)
- Source checkout: /home/vimkim/gh/cb/CBRD-28312-pr-9033 (clean, HEAD == head_sha, cubrid-role=review)
- Base drift: base advanced 11 commits past merge base; overlapping files src/base/mem_block.hpp, src/storage/heap_file.c (CBRD-28399 bad_block_alloc). `git merge-tree` base/head: clean.
- Policies: ~/my-cubrid/CUBRID.md, cubrid-common workflow policy, repo AGENTS.md, src/AGENTS.md
- Specification: JIRA CBRD-28312 (perf: per-row malloc reduction); OOS spec only where OOS ordering/byte layout matters.
- Linked TC PRs: CUBRID/cubrid-testcases#4833 (0 files), CUBRID/cubrid-testcases-private-ex#5563 (0 files)

## Budget
- Mode: bounded (no absolute budget supplied). No hard cap enforced; prompt targets only; overshoot possible.
- Telemetry: none available per agent.
- Envelope: 3 reviewer assignments (~45 min / one focused pass each) + coordinator reservation (build, replay of any candidate, adjudication, publication).

## Planned agents
| Seat | Model / effort | Scope | Report writer |
|---|---|---|---|
| systems-storage | sonnet / xhigh | heap_pending_record.*, mem_block.hpp, oos_small_vector.hpp, heap_file.c (transform/serialize/insert_to_oos), oos_file.cpp fast path, perf/resource growth | coordinator (verbatim) |
| concurrency | opus / xhigh | thread_entry*, scratch lease lifetime across nested DML (FK cascade, REPLACE, ODKU, partition move, copyarea), locator_sr.c, query_executor.c | coordinator (verbatim) |
| recovery-ha | sonnet / xhigh | oos reclaim/update-drop intent payload bytes, heap_oos_publish_reused_in_order (HA order), oos record bytes, heap_oos.cpp | coordinator (verbatim) |

Shared challenge (independent): "Can a per-thread scratch buffer (record_buf / payload_buf) be overwritten, realloc'd or freed while any RECDES / oos_buffer view still references it?" — systems-storage (sonnet) and concurrency (opus).
