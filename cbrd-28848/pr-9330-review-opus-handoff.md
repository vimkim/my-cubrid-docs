# Handoff for the Opus review of CUBRID/cubrid PR #9330

Model: Claude Opus 5.6 (high effort, Claude Code v2.1.357)

Companion to [the review](pr-9330-review-opus.md), which holds every reproduction named here.

**Goal:** finish the review once HQ-1, K-1, F3, HQ-2 and F4 are fixed or a decision on them is recorded.

**Why it stopped:** the planned review is finished with verdict `changes-required`. What remains is the delta review of the fixes, and optional checks.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/9330 |
| Comparison | merge base to head |
| Base and merge base | `a20ed83b8e2cc0c656cc2a355afce88351aea34d` |
| Head | `d47f115a0532ed78a75f7c3da1775c569343b7fb` |
| Patch SHA-256 | `0029077ca5091afd1f01e298f3530b2e16610c75279891d13a6d702ec89fc8ca` |

## Before merge

| ID | After the fix, repeat | Done when |
|---|---|---|
| HQ-1 | the 1 MB literal SELECT and the `IN` list SELECT, debug and release | The statement ends in -3 or returns rows, and the server pid is unchanged |
| K-1 | the JSON cast and `json_merge_patch` SELECTs | Same |
| F3 | the statement mix at 64M with 6 sessions for 40 s, 3 runs | Throughput no longer collapses, or the behavior is accepted and documented |
| HQ-2 | the replica run with client types 4, 5, 6 and 13 | Types 6 and 13 get -3, or the exemption is documented |
| F4 | five idle sessions that each try to hold 17 MB of variables | One kill, or the choice is accepted and documented |

After a fix, also recheck the callers: `query_manager.c:1345`, `xasl_cache.c:1545`, `px_scan_task.cpp:641`, `query_hash_join.c:8067` and `:11228`, `internal_lob_dml_executor.cpp:115`.

## Optional checks

| ID | Assignment | Done when |
|---|---|---|
| U-1 | Break after `query_executor.c:25435`, set `MUST_FAIL`, then read the table | The rows are absent after the error |
| U-2 | Force a refusal in the filter and function predicate unpack | Clean -3 |
| U-3 | Compare memory of `select length (@b), length (@c)` with base | The 180 MB is explained |
| U-4 | Assert a nonzero saved heap in `xcache_get_clone`, run the SQL suite | No assert |
| U-5 | Print the account in a parallel index-build worker | The worker is charged, or the exemption is intended |
| U-6 | Print `g_wm_grant` after a forced sort fallback | The grant matches the memory held |
| U-7 | Count `mmap` and `munmap` for 500 short hash joins on base and head, then test release throughput | A regression is shown or ruled out |
| S1-B | Pause a `;get` reader in `rtmem_set_limit_bytes` with gdb while a DBA lowers the limit | The old limit is seen in effect after SET |
| F3-large | Run the F3 mix at limits of 4 GB or more | Collapse is shown or ruled out |

## Environment notes

- **Release build:** GCC 11.5 needs `-Wno-error=return-local-addr`, on base too.
- **Server start in scripts:** redirect all three standard streams. The server keeps an inherited pipe open and the command hangs.
- **New work:** no allocation remains for more reviewers, so it needs a new one.

## Resume request

> Use `cubrid-code-review` on CUBRID/cubrid#9330. Pin the new base and head, review the delta from `d47f115a0532ed78a75f7c3da1775c569343b7fb`, and recheck HQ-1, K-1, F3, HQ-2 and F4 from `cbrd-28848/pr-9330-review-opus.md`. Keep the finding IDs.
