# Code review: CUBRID/cubrid#8804 — [CBRD-27630] Make pgbuf_simple_fix lookup-only (re-review at `36f29aa`)

Goal: re-review #8804 at the new head. Check that the earlier review's points are resolved, review the new changes since `75fbefec84` (develop-merge noise excluded), and recheck the behavior change for every caller.

**Result: no confirmed defect.** The only commit since the previous review, `36f29aa591`, changes comments only. It resolves both earlier nits (N1, N2), and the new wording matches the code. The C code is identical to the reviewed `75fbefec84`. Develop has moved since the merge base, but none of its changes touch `pgbuf_simple_fix`, `pgbuf_search_hash_chain`, `pgbuf_claim_bcb_for_fix`, or the temp-file release paths. The PR still merges cleanly into the develop tip, and every call site in the merged tree uses the new signatures.

- **Verdict:** `no-confirmed-findings`
- **Follow-up review required:** no. The delta is comment-only and each new sentence was checked against the pinned source. Safety facts S1–S7 from the [previous review](../code-review-pr8804-75fbefe/report.md) still hold, because the C code did not change. CI build and regression jobs pass at this head.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/8804 (author hornetmj, base `develop`, open) |
| Head | `36f29aa59153e8e8fd958ccd2f41570743df91fc` |
| Merge base | `8a9da4defad634c804dd87b15017e08552c6b355` (unchanged from the previous review) |
| Previous reviewed head | `75fbefec84c2e2496de67d57e728279e0c9c4162` |
| Develop tip at review | `5fd4f3a5a033370c2b7ac39aa7aecb279ec4239e` |
| Full comparison | `git diff 8a9da4defad634c804dd87b15017e08552c6b355 36f29aa59153e8e8fd958ccd2f41570743df91fc` (patch sha256 `8d5dee04715eccb8b0ec46cee5da0950ceeee00843c0f7898d74406992699f66`) |
| Delta comparison | `git diff 75fbefec84c2e2496de67d57e728279e0c9c4162 36f29aa59153e8e8fd958ccd2f41570743df91fc` (1 commit, 3 files, +7/-5, comments only) |
| Changed paths (full PR) | `src/storage/page_buffer.c` (+26/-75), `src/storage/page_buffer.h` (+3/-2), `src/storage/file_manager.c` (+2/-2), `src/storage/docs/buffer-io-durability.md` (+5/-2) |
| Head rechecked before finalizing | unchanged (2026-12-03) |

## Previous findings: status

| ID | Previous point | Status at `36f29aa` | Check |
|---|---|---|---|
| N1 | The return description said NULL is returned whenever the BCB mutex trylock fails | **Resolved.** `page_buffer.c:2718-2720` now reads "fails with an error other than EBUSY (ER_CSS_PTHREAD_MUTEX_TRYLOCK is set); on EBUSY it waits for the BCB mutex". | `pgbuf_search_hash_chain`: in the one-phase scan, a non-EBUSY error falls through to the two-phase scan and EBUSY blocks on `PGBUF_BCB_LOCK` (`page_buffer.c:8263-8278`). In the two-phase scan, only a non-EBUSY error sets `ER_CSS_PTHREAD_MUTEX_TRYLOCK` and returns NULL. EBUSY releases the hash mutex and blocks (`:8329-8346`). The new sentence matches both phases. |
| N2 | "sectors are deallocated" was imprecise for temp cache put and temp truncate | **Resolved.** `page_buffer.h:277-278` and `buffer-io-durability.md:75-77` now say "pages … are released (file destroy, temp cache put, temp truncate; only file destroy also returns the sectors)". | `file_temp_reset_user_pages` (used by temp truncate `file_manager.c:4417` and temp cache put `:9661`) resets the partial table and keeps the sectors ("leave file table pages allocated"). It calls no `disk_unreserve_*`. Only `file_destroy` returns sectors (`disk_unreserve_ordered_sectors`, `:4282`). |
| PRE-1 | Pre-existing: a non-EBUSY trylock error leaves `ER_CSS_PTHREAD_MUTEX_TRYLOCK` set for a later `pgbuf_fix` miss | Unchanged and out of scope (same in base). The new comment now documents that the error stays set. | — |

## Confirmed findings

None.

## Delta review (`75fbefec84..36f29aa591`)

The single commit `36f29aa591` touches three comments and no code:

- `src/storage/page_buffer.c:2718-2720`: the `pgbuf_simple_fix` return description (N1 above).
- `src/storage/page_buffer.h:277-278`: the declaration comment (N2 above).
- `src/storage/docs/buffer-io-durability.md:75-77`: the same release-path wording as the header (N2 above).

The full PR diff against the merge base differs from the previous snapshot only in these lines. The develop merge `1afb3448f0` lies before `75fbefec84` and was covered by the previous review. The `code-style` check (GNU indent) passes at this head, so the re-wrapped C comments keep the required formatting.

## Callers and effects outside the diff

The C code is identical to `75fbefec84`, so the previous review's safety facts S1–S7 apply without change. In short:

| Caller / consumer | Behavior after the PR | Why it is unchanged |
|---|---|---|
| `file_sector_map_dealloc_temp` (`file_manager.c:4023`), reached from `file_destroy` (`:4236`) and `file_temp_reset_user_pages` (`:9100`, used by temp truncate and temp cache put) | Gets the page if it is in the buffer and not a direct victim, otherwise NULL | Both callers already passed `need_fix=false`. The new body is that path without the dead branches (previous S1–S3). |
| `file_destroy` table-page loop (`file_manager.c:4253`) | Same | Same (previous S1). |
| `pgbuf_fix` → `pgbuf_claim_bcb_for_fix` (`page_buffer.c:2420`) | Unchanged locking | The only remaining call passed `already_locked=false` (previous S4). |
| Page-lock lifetime | The double-unlock path is gone, and `pgbuf_simple_fix` neither creates nor removes a page lock | Previous S5. |

### Develop movement since the merge base

The develop tip is now `5fd4f3a5a0`. Five develop commits since the merge base touch the PR's files: `2c48c513d8` (CBRD-28426), `f4c1a82107` (CBRD-27761), `753d46afbf` (CBRD-27623), `18607263cc` (CBRD-28379), and `0606f39e98` (CBRD-28094). They change:

- in `page_buffer.c`, the `waiter_exists` handling in `pgbuf_latch_bcb_upon_fix`, void-zone placement in `pgbuf_unlatch_bcb_upon_unfix`, a holder-list link fix, and a new debug-only `pgbuf_holds_heap_or_btree_page`;
- in `file_manager.c`, the bestspace upkeep and conditional header latching for permanent-file destroy.

None of these changes touches `pgbuf_simple_fix`, `pgbuf_search_hash_chain`, `pgbuf_claim_bcb_for_fix`, or the temp branches of `file_destroy` and `file_temp_reset_user_pages`. `pgbuf_simple_fix` takes no latch and no holder entry, so the latch and holder changes do not reach it.

`git merge-tree --write-tree origin/develop 36f29aa…` succeeds with no conflict (tree `12868ab7f0`). In that merged tree:

- `pgbuf_simple_fix` has exactly two calls, both with the new two-argument signature (`file_manager.c:4023`, `:4253`).
- `pgbuf_claim_bcb_for_fix` has one call, with the new signature (`page_buffer.c:2420`).
- No reference to `need_fix` remains in `src/storage` or `unit_tests`.

Recovery and HA: not applicable, as before. `pgbuf_simple_fix` asserts a temporary volume. Temporary pages are not WAL-logged or replicated, and the delta changes no code.

## Coverage and verification

Coverage table: [coverage.md](coverage.md).

| Check | Command / source | Result |
|---|---|---|
| Delta inventory | `git diff --stat 75fbefec84… 36f29aa591…` | 3 files, +7/-5, all comment lines |
| N1 wording against code | read `pgbuf_search_hash_chain` at head (`page_buffer.c:8244-8346`) | matches both phases |
| N2 wording against code | `grep -n "disk_unreserve_ordered_sectors\|file_temp_reset_user_pages (\|file_sector_map_dealloc_temp\|pgbuf_simple_fix"` in `file_manager.c` at head, plus a read of `file_temp_reset_user_pages` | only `file_destroy` unreserves sectors; reset keeps them |
| Merge into develop tip | `git merge-tree --write-tree origin/develop 36f29aa…` | exit 0, no conflict |
| Call sites in the merged tree | `git grep -n "pgbuf_simple_fix *(\|pgbuf_claim_bcb_for_fix *(\|need_fix" <merged-tree> -- src/storage unit_tests` | 2 + 1 call sites, all with the new signatures |
| CI at head `36f29aa` (author's run, read, not rerun) | `gh pr checks 8804` | `gha-ci` build release and debug, `test_sql`, `test_medium`, `test_shell`, `test_sql_by_cci`: pass. `code-style`, `cppcheck`, `license`, `pr-style`, `memory-monitor-check`: pass. `Check TC PRs` fails, as expected while the TC PRs are open. |

Limits:
- No coordinator build or runtime replay this round. The delta changes only comments, and CI builds release and debug at this exact head. The previous round's local release and debug builds and the author's runtime hit/miss equivalence run cover the unchanged C code.
- The merged tree (develop tip plus PR) was not compiled. The grep above covers every caller of the two changed signatures. `pgbuf_claim_bcb_for_fix` is `static`.
- `cubrid-static-check` was not rerun. The delta has no code.

## Unverified risks and dropped candidates

- No material unverified risk.
- No candidate was raised for the delta. One hypothesis was checked and rejected: that the N1 sentence is wrong for the one-phase scan. It is right: a one-phase non-EBUSY error does not return. It falls through to the two-phase scan, which sets the error and returns NULL.
- Pre-existing PRE-1 still applies, unchanged (see the previous report).

## Budget accounting

- Mode: bounded (no absolute budget supplied). No hard cap was enforced.
- Agents: none. The delta changes 7 comment lines, the previous round's two specialist reviews cover the unchanged C code, and the kickoff asked to limit fan-out on the shared slot. The coordinator did the whole review. This is a deliberate reduction from the skill's default reviewer set, and it is recorded here.
- Coordinator usage: not measured. Account-level allowance telemetry: unavailable.

## Artifacts

- Coverage: [coverage.md](coverage.md)
- Previous review: [../code-review-pr8804-75fbefe/report.md](../code-review-pr8804-75fbefe/report.md)
