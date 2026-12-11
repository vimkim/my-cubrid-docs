# Coverage: CUBRID/cubrid#8979 @ 23775ba7 and private-ex#5487 @ 0e3d9ec3

| Path / invariant | Reviewer (model) | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `serial.c` `xserial_get_next_value_internal`, `serial_store_cur_val_of_serial`: context lifecycle, error paths, moved `heap_attrinfo_start`, scan-cache page ownership | systems (sonnet) | S1–S6, level 3 | no defect | — |
| `serial_row_target` / `serial_update_serial_object`: (page, slot) target, record type, LOG_DATA_ADDR, space check | systems (sonnet); concurrency (opus) via SQ1 | §3, SQ1 both, level 3 | no defect | R1 (older repid, pre-existing) |
| NEXT VALUE / write-back latching, deadlock, entry mutex order, OOS exclusion | concurrency (opus) | items 1–2, S1–S6, level 3 | no defect | deferred C3 stress |
| `heap_update_relocation` serial merge, re-read after `page_was_unfixed` (all tables), branch exhaustiveness, buffer lifetimes | concurrency (opus), systems (sonnet) | item 3; §4, level 3 | no defect; declared gap CBRD-28741 only | deferred C4 |
| RVHF_UPDATE redo on forward slot, WAL, dirty and LSA | recovery (opus) | F1–F2, level 3 | no defect | — |
| `RVHF_SERIAL_DDL_UPDATE_UNDO` v2 on the forward slot: rollback, restart undo/redo, v1 compatibility, static_assert layout | recovery (opus); HA (sonnet) via SQ2 | F3–F8, SQ2 both, level 3 | no defect; O1 informational | deferred C1, C2 |
| MVCC, vacuum interaction | recovery, concurrency | F6, S6 | not reachable (`_db_serial` MVCC-disabled) | — |
| HA applier, repl item and LSA, supplemental/CDC, flashback, log copy | HA+TC (sonnet) | 1.2–1.4, SQ2, level 2–3 | no defect | — |
| Compile variants (SA/SERVER, C++ `goto`, INDENT, static_assert) | systems | §5, gha-ci build debug/release passed | no defect | — |
| TC `cbrd_28272.sh`: rulebook, bug-path checks, determinism, cleanup | HA+TC (sonnet), coordinator | §3–4, rules-check exit 0 (shell skipped), CI PASS at `bef0d9a9` | no defect; TC-1, TC-2, nits | next gha-ci run covers TC-1 |

Shared questions: SQ1 = systems (sonnet) + concurrency (opus), both yes, same caveat R1. SQ2 = recovery (opus) + HA+TC (sonnet), both yes.

Not covered by execution: every row above is source evidence (level 2–3). There was no local build, focused TC run or static check, because the user restricted local compiles after the 20:20 host restart. Not-applicable domains: none; all five roles were assigned.
