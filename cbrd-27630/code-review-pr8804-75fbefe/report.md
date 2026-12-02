# Code review: CUBRID/cubrid#8804 — [CBRD-27630] Make pgbuf_simple_fix lookup-only

Goal: check that making `pgbuf_simple_fix` lookup-only removes the page-lock double-unlock without changing what any caller needs, with page buffer concurrency, latch and page-lock lifetime as the main risk.

**Result: no confirmed defect.** The new `pgbuf_simple_fix` is the base `need_fix=false` path with the dead `need_fix=true` branches removed. Both remaining callers already passed `false`, so their behavior is unchanged. The removed branch did contain a real page-lock double-unlock, but no caller has reached it since 424cab5ef (CBRD-28244). Two optional comment-wording nits.

- **Verdict:** `no-confirmed-findings`
- **Follow-up review required:** no. Every assigned invariant has a complete source argument (level 3), the release and debug builds pass at head, and CI regressions pass at head. No material unverified risk remains.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/8804 (author hornetmj, base `develop`) |
| Head | `75fbefec84c2e2496de67d57e728279e0c9c4162` |
| Merge base | `8a9da4defad634c804dd87b15017e08552c6b355` |
| Develop tip at review | `f08c159c3173c6a98f0b46e67bef94b4e9561c42` |
| Comparison | `git diff 8a9da4defad634c804dd87b15017e08552c6b355 75fbefec84c2e2496de67d57e728279e0c9c4162` |
| Patch sha256 | `4e9e8b08046675e3978df25cfd7016d39b728f1e6d56411f1bf7fd5eb2bcdb2a` |
| Changed paths | `src/storage/page_buffer.c` (+25/-75), `src/storage/page_buffer.h` (+3/-2), `src/storage/file_manager.c` (+2/-2), `src/storage/docs/buffer-io-durability.md` (+4/-2) |
| Head rechecked before finalizing | unchanged (2026-12-02) |

## Confirmed findings

None.

## Non-blocking nits (comment wording, introduced by this PR)

**N1: the trylock wording in the return description over-generalizes** (`src/storage/page_buffer.c:2718-2719`)
- The comment says NULL is returned when "the BCB mutex trylock fails (ER_CSS_PTHREAD_MUTEX_TRYLOCK is set)".
- `pgbuf_search_hash_chain` returns NULL there only when the trylock fails with an error other than `EBUSY` (`page_buffer.c:8334-8340`). `EBUSY` makes it release the hash mutex and block on `PGBUF_BCB_LOCK` (`:8341-8346`).
- A reader could conclude that ordinary BCB contention makes the callers skip a buffered page. It does not.
- Suggested wording: "...or the BCB mutex trylock fails with an error other than EBUSY (ER_CSS_PTHREAD_MUTEX_TRYLOCK is set)".

**N2: "sectors are deallocated" is imprecise for temp cache put and temp truncate** (`src/storage/page_buffer.h:277-278`, `src/storage/docs/buffer-io-durability.md:75-76`)
- `file_sector_map_dealloc_temp` is reached from `file_destroy` (`file_manager.c:4236`) and from `file_temp_reset_user_pages` (`:9100`). The second is used by temp cache put (`:9661`) and temp truncate (`:4417`).
- `file_temp_reset_user_pages` keeps the file's sectors and only releases its user pages. Only `file_destroy` returns sectors to the disk manager.
- Suggested wording: "when a temporary file's user pages are released (file destroy, temp cache put, temp truncate)". This is optional.

## Safety facts and effects outside the diff

| # | Behavior | Fact that makes it safe | Evidence |
|---|---|---|---|
| S1 | Both callers (`file_manager.c:4023` `file_sector_map_dealloc_temp`, `:4253` `file_destroy`) | The base `need_fix=false` path and the new body give the same three outcomes: miss → unlock hash mutex, NULL; direct-victim hit → unlock BCB, NULL; other hit → fcnt++, unlock BCB, return the page. The base `er_errid()==ER_CSS_PTHREAD_MUTEX_TRYLOCK` test sat behind `!need_fix ||`, so it never ran for `false`. | Level 3, both reviewers independently; coordinator read of the diff and `pgbuf_search_hash_chain` |
| S2 | Mutex accounting on each exit | Every NULL from `pgbuf_search_hash_chain` (miss, or a non-EBUSY trylock error) returns holding exactly `hash_mutex` (`page_buffer.c:8334-8340`, `:8356`). Every hit holds only the BCB mutex. The new code releases each exactly once. | Level 3, concurrency reviewer and coordinator |
| S3 | Direct-victim NULL | The direct-victim check and `add_fcnt` run under one hold of the BCB mutex, and every assigner holds that mutex. A direct victim is clean and unfixed (`pgbuf_assign_direct_victim` asserts, `:16491-16494`). Skipping it cannot leave a dirty page of a freed temp sector, and a reallocated page is fixed with NEW_PAGE. | Level 3, both reviewers |
| S4 | `pgbuf_claim_bcb_for_fix` without `already_locked` | The function is static. Its only remaining call (`pgbuf_fix`, `:2420`) passed `false`, and `!false && X == X`. | Level 3, both reviewers |
| S5 | Page-lock lifetime | The new body calls none of `pgbuf_lock_page`, `pgbuf_unlock_page`, the claim, or the hash insert. The base double-unlock was real: the [concurrency report](reviewer-concurrency.md) gives a feasible 3-thread schedule that ends with two BCBs for one VPID. No other double-unlock path remains in head. | Level 3, concurrency reviewer |
| S6 | Statistics | No ioreads or fetch counter is reachable from the new body, so removing the TODO about the `Data_page_buffer_hit_ratio` asymmetry is correct. | Level 3, callers reviewer |
| S7 | Compile variants | `need_fix` and `already_locked` have no other references in `src/` or `unit_tests/`. The release (RelWithDebInfo) and Debug `cubrid` targets build at head with no warning in a changed file. | Level 4, coordinator build |

Recovery and HA: not applicable. `pgbuf_simple_fix` asserts a temporary volume. Temporary pages are not WAL-logged or replicated, and the change alters no log record, flush ordering, or replication contract.

## Coverage and verification

Coverage table: [coverage.md](coverage.md).

| Check | Command / source | Result | Artifact |
|---|---|---|---|
| Release build | `cmake --preset release_gcc_nounit && cmake --build build_preset_release_gcc_nounit --target cubrid` at head | pass, exit 0. No warning in changed files. | [evidence/builds.md](evidence/builds.md) |
| Debug build | the same with `debug_gcc_nounit` | pass, exit 0 | [evidence/builds.md](evidence/builds.md) |
| Static check | `cubrid-static-check 8a9da4def… 75fbefec84…` | 0 new cppcheck, CPD or lizard findings. `pgbuf_simple_fix` CCN goes from 10 to 3. clang-tidy could not analyze either file. | [evidence/static-check.md](evidence/static-check.md) |
| CI at head (author's run, read, not rerun) | gha-ci build release/debug, test_sql, test_medium, test_shell, test_sql_by_cci | all pass. Only the TC Merge Gate (`Check TC PRs`) fails, as expected while the TC PRs are open. | PR checks |
| Author's runtime equivalence (not replayed) | gdb hit/miss counts on base and head for the temp-dealloc path | hit ratio 29.7–31.3% on base and 30.6–31.3% on head; no assert | PR description |

Limits:
- No coordinator runtime replay. The change removes code and leaves the remaining path identical to the base, so the builds plus the source argument were judged proportionate.
- The base double-unlock schedule (S5) is a source argument. It cannot be reproduced on develop, because no `need_fix=true` caller remains. Its only role is to support the PR's rationale.
- clang-tidy did not run on the changed files (static check exit 3).

## Unverified risks and dropped candidates

- No material unverified risk.
- **Concurrency reviewer:**
  - 0 candidates introduced by the PR.
  - 3 hypotheses rejected: the unconditional unlock differing from the `er_errid` check; a direct-victim race between the check and fcnt++; feature branches breaking. The last one is a compile break on merge into 12 old `feature/*` branches that still call `simple_fix(..., true)`. 424cab5ef already removed that wrapper, so it is not a runtime defect.
- **Callers reviewer:**
  - 2 comment nits (N1, N2).
  - 4 hypotheses rejected: contention causing a skip; a dirty direct victim; a change to `pgbuf_fix` locking; a caller relying on the load path.
  - One cosmetic suggestion dropped: the `if (perf)` guards in the claim are now always true. It is optional and not reported.

**Pre-existing (not attributed to this PR):**
- **PRE-1** (informational; same in base): after a non-EBUSY trylock error, `simple_fix` returns NULL and leaves `ER_CSS_PTHREAD_MUTEX_TRYLOCK` set. A later `pgbuf_fix` miss in the same thread then fails, because `pgbuf_claim_bcb_for_fix` tests `er_errid()` (`page_buffer.c:9067-9072`).
  - This is reachable only with an invalid mutex.
  - Cleanup direction: replace the `er_errid()` test with an explicit out-flag.
  - Source location confirmed by the coordinator.

## Budget accounting

- Mode: bounded (no absolute budget supplied). No hard cap was enforced.
- Agents: 2 in-process reviewers, no retries.
  - Concurrency + Systems ([report](reviewer-concurrency.md)): opus/xhigh, 42 tool uses, ~138k tokens.
  - Callers + Storage ([report](reviewer-callers.md)): sonnet/xhigh, 42 tool uses, ~150k tokens.
  - Both stayed within their prompt targets of about 60 and about 50 calls (they reported about 37 and 33 analysis calls).
- Coordinator: 2 builds, a static check, and adjudication. Coordinator token usage was not measured.
- Account-level allowance telemetry: unavailable.

## Artifacts

- Coverage: [coverage.md](coverage.md)
- Reviewer reports (verbatim): [reviewer-concurrency.md](reviewer-concurrency.md) (opus), [reviewer-callers.md](reviewer-callers.md) (sonnet)
- Coordinator evidence: [evidence/builds.md](evidence/builds.md), [evidence/static-check.md](evidence/static-check.md)
