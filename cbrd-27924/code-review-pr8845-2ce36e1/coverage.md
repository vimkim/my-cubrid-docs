# Coverage: PR #8845 at 2ce36e1707954672d83dd4a31715175bbbb2e0a2 (minor verification)

| Path or invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| Commit `90484873d7`: debug assert that the row's system operation is still the innermost after `locator_attribute_info_force` (`compactdb_sr.c:540-542, 604-613`) | Coordinator | Level 2 (`sysop_level` declared and set only under `!NDEBUG`; `assert` compiles away in release) + level 5 (fault-injection replay passes the assert on success and abort rows) | Cleared; resolves attempt 2's optional N-2 | — |
| Merge of develop `7bfcaf7c8c..26c69b7c69` into the PR | Coordinator | PR diff at the new base equals attempt 2's PR diff plus `90484873d7`, ignoring hunk offsets (`diff` of the two patches) | No conflict resolution in PR files | — |
| Semantic interaction with CBRD-28062 (`oos_trigger_threshold`, `heap_oos_inline_target_size (class_oid)`) | Coordinator | Level 3: the PR's code calls neither changed API; the REC_BIGONE rejection (`heap_file.c:15639-15650`) uses the full MVCC header and `heap_Maxslotted_reclength`, independent of the threshold, which is capped at `heap_Maxslotted_reclength` | The PR's `heap_may_write_bigone` asserts still hold | — |
| Interaction with CBRD-28377 (OOS notification reclaim), CBRD-28404, CBRD-28379 | Coordinator | Level 2-3: reclaim-postpone path used by compactdb (`oos_rv_reclaim_on_postpone`) still reclaims with outcome 1 in replay | No interaction found | — |
| F1 (attempt 1) still fixed | Coordinator | Level 5 replay: 3/3, exit 0, checkdb 0 | Holds | — |
| Per-row abort and postpone skip (attempt 2) | Coordinator | Level 5 replay: row 3 aborted, 4 reclaims, row 3 chain reclaimed in run 2, checkdb 0 twice, data md5 identical across 3 reads | Holds | — |
| Crash restart points (attempt 2) | — | Not rerun; the delta does not touch recovery code | Carried from attempt 2 | — |

Missing independent check: no second reviewer for this round (coordinator only). Not run: release build, crash restart replay.
