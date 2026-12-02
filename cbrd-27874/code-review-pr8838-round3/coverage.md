# Coverage: PR #8838 (CBRD-27874) at `b486a531436ff6e6edcd4ff77561d288d10ad1e4`

Base and merge base: `fc874e82ad819596628c9503d260dfd7b7b0756a`. The
previously reviewed head is `0db6b0d5f3ed114230db013c2cd5b416ce5f8b56`, on the
old base `7bfcaf7c8c`. The new head is a rebase of the same two commits with
the same content.

| Path / invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| PR content identity after the rebase | coordinator | `git range-diff` shows both commits `=`. The stable patch ID `7de6bcf8f2…` is equal for the old and new patch. | Identical | None |
| `src/storage/heap_file.c` (midxkey VOT bounds, bridge) | Round 1: systems-storage (opus), concurrency-recovery-ha (sonnet), coordinator | The hunks are unchanged. The reader, the midxkey callers and `heap_attrvalue_point_variable` are textually identical between the old and new base. | Cleared | None |
| `src/transaction/locator_sr.c` (replica fixup VOT bounds, error contract) | Round 1: concurrency-recovery-ha, systems-storage | The hunks are unchanged. `locator_fixup_oos_oids_in_recdes` and `xlocator_repl_force` are identical in both bases. The `develop` changes to `locator_sr.c` are in unrelated functions. | Cleared | None |
| VOT macros (`object_representation*.h`) | coordinator | Unchanged between the bases | Cleared | None |
| `unit_tests/oos/test_oos_server.cpp` | Round 2: coordinator | The hunks are unchanged, and the base file is unchanged. At the head, 44 tests passed, including the three VOT tests. | Passed | None |
| Interaction with the new `develop` base | coordinator | Head build and OOS suite: 73/73 passed. Seven vacuum tests were excluded because of a pre-existing `develop` build break. | No regression | None in this PR. The `develop` build break needs its own fix. |
| Concurrency, recovery, HA protocol | Round 1: concurrency-recovery-ha | No content change | Not applicable / cleared previously | None |

No shared challenge was assigned in this round, because the PR content is
unchanged. The round 1 shared challenge covered the same source.
