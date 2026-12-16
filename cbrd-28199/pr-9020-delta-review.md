# CUBRID/cubrid#9020 and cubrid-testcases-private-ex#5543 delta review (CBRD-28199)

Goal: re-review what changed after vimkim's APPROVE at engine `9b435e89` and TC `7109d164`, on the author's re-request.

**Result:** no blocking defect in either PR. The author's changes are correct and answer the earlier notes.

**What the develop merge changed:** the crash this PR was written for no longer happens on its current base. CBRD-27240 (#8886) reached develop on 2026-12-10 and gives a standalone (SA) client enough perfmon rows. The new TC therefore passes on the base without the fix. The PR still fixes a smaller problem: on the base, `;.hist on` statistics stop counting after `ATTACH` to the in-doubt transaction. The helper comment, the PR description and the TC header still describe the old crash.

## Snapshot

| | Engine | TC |
|---|---|---|
| PR | [CUBRID/cubrid#9020](https://github.com/CUBRID/cubrid/pull/9020) (author hornetmj) | [CUBRID/cubrid-testcases-private-ex#5543](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5543) |
| Base = merge base | `7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e` | `f6fa2fa96db7ed1548d62588234eafa968f853d4` |
| Head | `395005d5d942c54ac03eaf2cce1efbae6838aa35` | `66075a8cc245ee8556bf6b967be016618bda3506` |
| Previously approved head | `9b435e8933974c874f24b163752711a3b8e26d27` | `7109d164d01d877769cd52c550f335347ce2215b` |
| Delta | `9ddb6a31bd` (comment in `perf_monitor.h`) and a develop merge | `3e99f8612` (`cbrd_28199.sh`) and a develop merge |

Date: 2026-12-16. The approval applies to the whole of each PR at the new head. The [first review](code-review-pr9020-9b435e8/report.md) covers the parts that did not change.

## Verdict

| PR | Verdict | P0/P1/P2 | P3 | Follow-up review required |
|---|---|---|---|---|
| #9020 | `no-confirmed-findings` (nothing blocking) | 0 | D-1 | no |
| #5543 | `no-confirmed-findings` (nothing blocking) | 0 | D-2 | no |

## Effect of #8886 on this PR

An SA client starts with `perfmon_initialize (1)`, which makes two rows. Before #8886 that was all it had, so a client with transaction index 2 read and wrote past the end.

Since #8886, `logtb_expand_trantable ()` calls `perfmon_expand_tran_stats (total_indices)` ([log_tran_table.c:387](https://github.com/CUBRID/cubrid/blob/395005d5d942c54ac03eaf2cce1efbae6838aa35/src/transaction/log_tran_table.c#L387)). Defining the transaction table at restart asks for at least `MAX_NTRAN_INDICES` entries, in SA mode too. The perfmon rows grow with it, before the client gets its index.

Measured on debug builds of the exact base and head, with one branch in doubt:

| Check | Base `7f707af0` (no fix) | Head `395005d5` |
|---|---|---|
| TC `cbrd_28199` at `66075a8c` | **OK 5/5** | OK 5/5 |
| SA client index / perfmon rows (gdb at `xboot_unregister_client`) | 2 / 125 | 2 / 125 |
| `Num_data_page_fetches`, `;.hist on`, query, then `;.clear_hist` and a second query | 137, then 101 | 137, then 101 |
| The same, with `ATTACH <gtrid>` before `;.clear_hist` | 137, then **0** | 137, then **101** |

The last row is the remaining effect of the fix. `ATTACH` switches the client to the in-doubt transaction's index. On the base, the watch stays on the old row, so nothing is counted in the new one. With the fix both indexes use row 1.

The mapping stays safe after the expansion. Row 1 always exists, and `perfmon_expand_tran_stats ()` copies the existing rows. All 12 places that pick a row by transaction index still go through `perfmon_tran_slot ()`; the merge added none. #9054, which also changes perfmon, works on per-thread arrays and merges them through `perfmon_add_values_to_local ()`, one of the 12.

## Notes (P3, not blocking)

- **D-1 (engine, comment and PR description).** The comment of `perfmon_tran_slot ()` ([perf_monitor.h:170-171](https://github.com/CUBRID/cubrid/blob/395005d5d942c54ac03eaf2cce1efbae6838aa35/src/base/perf_monitor.h#L170-L171)) says SA mode "makes rows 0 (system) and 1 (the client) only". That is true only until the transaction table is defined. The PR's Purpose describes a crash that its current base does not have. Suggestion: give the reason as "keep the one SA client in one row even when `ATTACH` changes its transaction index", and mention that #8886 removed the crash on develop.
- **D-2 (TC, header and coverage).** The header says that without the fix case2 to case4 end with rc 134 or 139. On the current base they pass, so the TC no longer detects a removal of this fix. It still guards the SA exit path with a branch in doubt. Suggestion: correct the header, and add a case that runs `;.hist on`, `ATTACH`, `;.clear_hist`, a query and `;.dump_hist`, and expects more than 0 fetches. The author declined an `ATTACH` case earlier because it took the same code path. It is now the only one of the tried scenarios whose result differs.

Older release lines without #8886 were not checked.

## The author's changes

| Earlier note | State |
|---|---|
| E-N1, comment on negative indexes | Resolved: the comment now matches the code |
| E-N2, optional `ATTACH` case | Declined by the author; see D-2 |
| OLD-1, server rows smaller than the expanded transaction table (pre-existing) | Fixed in develop by #8886 |
| T-F1, broker stopped before the server kill | Resolved: the server is killed first, as the header says |
| T-F2, SA cases read the in-doubt row | Resolved: they read row 1002 (`v = 2`), which the branch does not touch |
| T-F3, title and Jira link | Resolved |
| File mode | Resolved: 100644 |
| `find` mode and repeated broker start in the TC | Kept by the author; no effect on the result |

Apart from the reworded comment, the engine patch is the same as the approved one. The develop merge needed no manual resolution (`--remerge-diff` is empty).

## Checks

| Check | Result |
|---|---|
| Debug builds (`debug_gcc`) of base and head in a separate worktree | Both succeed |
| TC on base and on head, contained `cubrid-testkit`, one slot | OK 5/5 on each; `testkit-focused verify` passes |
| `ATTACH` probe on base and head: a disposable copy of the TC with gdb and two extra `csql -S` runs | Table above. The copy's case5 ends NOK on both builds because the probe itself attaches to the branch and commits it. |
| CI run [49263339725](https://github.com/CUBRID/cubrid/actions/runs/49263339725), engine `395005d5d942`, TC `66075a8cc245` | Builds, `test_medium`, `test_sql` and `test_shell` pass, and `cbrd_28199` is PASS (optdebug). `test_sql_by_cci` fails; not analysed here. |

Not run: a local release build, and more than one branch in doubt.

## Coverage and budget

| Path | What was checked | Result |
|---|---|---|
| `src/base/perf_monitor.h`, `perf_monitor.c` | Comment, all row lookups, #8886 and #9054 | Safe; D-1 |
| `src/transaction/boot_sr.c` | `memset` at client exit after the merge | Unchanged, row 1 |
| `cbrd_28199.sh`, `XaProbe.java` | Delta, run on base and head | Correct; D-2 |

The coordinator reviewed the delta alone. The engine delta is a comment, and running both builds answered the one open question directly. The budget was bounded, with no hard cap.
