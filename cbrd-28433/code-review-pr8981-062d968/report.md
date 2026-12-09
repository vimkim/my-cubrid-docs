# Code review — CUBRID/cubrid#8981 (CBRD-28433) at head `062d968`

Goal: review [CUBRID/cubrid#8981](https://github.com/CUBRID/cubrid/pull/8981), "[CBRD-28433] Initialize the partition scan cache watcher before redistribution can fail" (author `hornetmj`), for defects it introduces or exposes.

**Result: no confirmed findings.** Two independent reviewers (opus and sonnet) found the 2-line initialization correct, and the coordinator's spot checks agree. On head, no path reaches `exit:` of `redistribute_partition_data()` with an uninitialized watcher or one this function does not own. The successful path does not change.

## Metadata

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | #8981, `CBRD-28433-init-scan-watcher` → `develop`, open, not draft |
| Base | `cc83b86d2a7d1d26cd5fdabea453c4a4ab5ca536` |
| Head | `062d9689d33e087306d83a1caf3af9b94d14ee71` (merges base into fix commit `3dae8cdb133b6e898f0cd35e8c6ea62504aa0ac6`) |
| Merge base | `cc83b86d2a7d1d26cd5fdabea453c4a4ab5ca536` |
| Comparison | `git diff cc83b86d2a7d1d26cd5fdabea453c4a4ab5ca536 062d9689d33e087306d83a1caf3af9b94d14ee71` |
| Patch SHA-256 | `7ae4e16377b7e453f22feada0fbcd3ce3542005c26796d47087f214929536d2f` |
| Changed paths | `M src/transaction/locator_sr.c` (+2/-0). No renames, deletions, submodules, or binaries. |
| Review date | 2026-12-09 (Asia/Seoul) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`
- **Follow-up review required:** no. Coverage of the single changed hunk, its callers, and the affected cleanup invariant is complete, and no material unverified risk remains. The coordinator did not replay the author's gdb reproduction. That replay is optional evidence and not a merge prerequisite (see [Coverage and verification](#coverage-and-verification)).
- **Blocking count:** 0.

## What changed

[`redistribute_partition_data()`](https://github.com/CUBRID/cubrid/blob/062d9689d33e087306d83a1caf3af9b94d14ee71/src/transaction/locator_sr.c#L15417-L15675) declares `HEAP_SCANCACHE scan_cache` on the stack. `HEAP_SCANCACHE` has no constructor (`heap_file.h:153-195`, with a "todo - add constructor" comment), so the struct starts uninitialized. Only `heap_scancache_start()` initializes it. The `exit:` block nevertheless unfixes `scan_cache.page_watcher` whenever `pgptr != NULL`, regardless of `is_part_scancache_started` ([`locator_sr.c:15654-15657`](https://github.com/CUBRID/cubrid/blob/062d9689d33e087306d83a1caf3af9b94d14ee71/src/transaction/locator_sr.c#L15654-L15657)). That check dates from commit `0b4182f42e` (2015, CUBRIDSUS-17473).

The PR adds one statement at function entry ([`locator_sr.c:15443-15444`](https://github.com/CUBRID/cubrid/blob/062d9689d33e087306d83a1caf3af9b94d14ee71/src/transaction/locator_sr.c#L15443-L15444)), in the same form as the existing `old_page_watcher` init on line 15442:

```c
/* exit: checks scan_cache.page_watcher even when no partition scan has been started yet */
PGBUF_INIT_WATCHER (&scan_cache.page_watcher, PGBUF_ORDERED_RANK_UNDEFINED, PGBUF_ORDERED_NULL_HFID);
```

## Confirmed findings

None.

### Non-blocking notes (pre-existing, not caused or exposed by this PR)

These are outside the PR's scope and do not affect the verdict. Each is reachable only through a malformed request that no in-tree caller produces.

- **N1 (P3, pre-existing):** a NULL `oid_list[i]` makes the function `goto exit` with `error == NO_ERROR` ([`locator_sr.c:15476-15479`](https://github.com/CUBRID/cubrid/blob/062d9689d33e087306d83a1caf3af9b94d14ee71/src/transaction/locator_sr.c#L15476-L15479)). The remaining partitions are silently skipped, and the caller then drops the promoted partitions (`execute_schema.c:7518-7530`, `:7775-7787`). The server handler checks only the OID count (`network_interface_sr.cpp:11880-11903`). In-tree callers fill the list from `sm_find_class()` and return on a NULL MOP (`execute_schema.c:6246-6256`). The PR description already treats this as out of scope. A possible follow-up is to `er_set` an error before the `goto`. Both seats reported it.
- **N2 (P3, pre-existing):** the standalone (SA) path (`network_interface_cl.c:11481-11489`) lacks the `no_oids < 1` rejection that the CS client (`:11437-11440`) and server (`network_interface_sr.cpp:11880-11885`) apply. No in-tree caller passes 0 (`execute_schema.c:7944-7948`). On head the 0-OID case is a harmless no-op. On base it was the one path that could hit the garbage watcher while returning success. Both seats reported it.
- **N3 (P3, diagnostic only, pre-existing):** two loop exits set `error = ER_FAILED` without `er_set` (`locator_sr.c:15548-15553`, `:15594-15597`), so the client can get an error with no message. Reported by Seat B.

## Safety facts and effects outside the diff

| Safety fact | Source | Evidence level | Owner |
|---|---|---|---|
| S1. Before the first `heap_scancache_start()`, nothing reads or writes `scan_cache` except the new init and the `exit:` check. The parent scan cache and pruning context are separate structs. | `locator_sr.c:15444-15489` | 3 (both seats) | A, B |
| S2. `heap_scancache_start_internal()` re-initializes every watcher field on success (`heap_file.c:7161`) and on `exit_on_error` (`:7197`). Its early `return ret` after a failed `heap_get_class_hfid` (`:7118-7123`) leaves the watcher untouched, so the PR init covers that path. | heap_file.c | 3; coordinator read | A, B |
| S3. After each partition iteration the watcher is clean. The page moves to `old_page_watcher` by `pgbuf_replace_watcher` → `pgbuf_remove_watcher`, which nulls `pgptr`, `next`, and `prev` (`page_buffer.c:14708-14710`). `heap_scancache_end` then asserts `PGBUF_IS_CLEAN_WATCHER` (`heap_file.c:7566`) and does not unfix, because `cache_last_fix_page == false` (`locator_sr.c:15489`). | page_buffer.c, heap_file.c | 3; coordinator spot check ([evidence/coordinator-spot-checks.txt](evidence/coordinator-spot-checks.txt)) | A, B |
| S4. A non-NULL `scan_cache.page_watcher.pgptr` at `exit:` is always a page this function fixed with `pgbuf_ordered_fix` (`locator_sr.c:15513`). `heap_vacuum_all_objects` uses local watchers. `heap_get_visible_version` touches `scan_cache->page_watcher` only when `cache_last_fix_page` is set (`heap_file.c:34220`, `:34278`). `pgbuf_ordered_fix` clears the requested watcher on failure (`page_buffer.c:13954`). | as cited | 3; coordinator spot check | A, B |
| S5. `PGBUF_INIT_WATCHER` only writes struct fields and registers nothing in holder lists, so ordered-fix rank and group behaviour is unchanged. The first read of rank or group is in `pgbuf_ordered_fix`, after the re-init. | `page_buffer.h:133-161`; `page_buffer.c:13231` | 3 | B |
| S6. No recovery or HA effect. No page is fixed or logged before the first scan, so an error on those paths leaves no WAL state. The PR adds two stack stores and no log, catalog, lock, or network call. Supplemental-log and OOS-publication handling are unchanged. | locator_sr.c; heap_oos.cpp:891-905 | 3 | A (recovery), B (HA) |

Risks cleared by evidence: ordered-fix semantics (S5); `lock_global_oldest_visible_mvccid` pairing, which is transaction-scoped and released in `log_complete` (`log_manager.c:6016`, `:6082`); `no_supplemental_log` restoration (`locator_sr.c:15616`, `:15625`); and MVCC delete-ID preservation on reinsert with `UPDATE_INPLACE_OLD_MVCCID` (`heap_file.c:28114`, `:28146`). The PR does not touch any of these.

Unproven safety facts: none material. Every fact above rests on a complete source path argument (level 3). The error-path behaviour also has the author's level-5 gdb reproduction, described below.

## Coverage and verification

See [coverage.md](coverage.md) for the per-path table. Coverage is complete for the single changed hunk, every path into `exit:`, the scan-cache start/end helpers, the watcher helpers, the CS and SA entry points, and the REMOVE, COALESCE, and REORGANIZE callers.

Shared challenge question, answered independently by both seats: *"Can any path reach `exit:` with `scan_cache.page_watcher` holding a non-NULL `pgptr` this function does not own, or an uninitialized or stale watcher, and does the init change successful-path behaviour?"* Seat A (opus) and Seat B (sonnet) both answered **no** to both parts, with consistent exit-path tables.

Checks:

| Check | Revision | Result | Artifact |
|---|---|---|---|
| CI `gha-ci: build (debug)`, `build (release)` | head `062d968` | passed | gha-ci run [48167151625](https://github.com/CUBRID/cubrid/actions/runs/48167151625) |
| CI `test_sql`, `test_sql_by_cci`, `test_medium` | head | passed | same run |
| CI `test_shell` | head | failed. The author attributes the failures to unrelated testcases (`bug_bts_14565`: client core in `classobj_find_constraint_by_name`, tracked by CBRD-28653 / PR #9022; `cbrd_24642-2`: timing-dependent blank line). Not independently re-attributed in this review. | same run |
| CI `Check TC PRs` (TC Merge Gate) | head | failed as expected: bot TC draft PRs with 0 changed files remain open until the final merge | [run 48016147109](https://github.com/CUBRID/cubrid/actions/runs/48016147109) |
| CI `cppcheck`, `code-style`, `pr-style`, `license`, `memory-monitor-check` | head | passed | run 48016148674 |
| Author's gdb reproduction (debug, garbage `pgptr=0x1000` + injected `error=-1`) | base `7ccb5bc86` / fix `3dae8cdb1` | author reports base SIGABRT at the `pgbuf_ordered_unfix_debug` assert, and head returns the error with the server alive | PR description (not replayed) |
| `cubrid-static-check` | — | not run: no `compile_commands.json` in the review worktree | — |
| Coordinator build, runtime test, or gdb replay | — | not run | — |

CI state is outside the code-review decision.

Limitations: the coordinator did not run code (source reading plus CI evidence only). Release-build behaviour with real stack garbage is argued from source and not observed. These limits do not leave a material risk, because the change only replaces an indeterminate value with the value every later re-initialization writes.

## Unverified risks and dropped candidates

- No material unverified risk.
- Optional evidence (not required before merge): replay the author's gdb script on a debug build at head. The expected result is `AT_EXIT error=-1 pgptr=(nil)` with no `pgbuf_ordered_unfix` call.
- Dropped candidates: Seat A 0, Seat B 0. The pre-existing notes N1–N3 are recorded above as non-blocking and are not attributed to the PR.

## Budget accounting

- Mode: bounded (default). No hard cap was enforced, and overshoot was possible.
- Agents: 2 reviewers, no retries. Seat A: opus, xhigh, about 398 s, 140,966 subagent tokens. Seat B: sonnet, xhigh, about 337 s, 154,922 subagent tokens. Token figures are harness-reported.
- Coordinator usage: unknown (no per-session telemetry).
- Per-reviewer target of about 20 minutes: met by both.
