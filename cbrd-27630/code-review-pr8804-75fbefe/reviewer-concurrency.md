## Concurrency + Systems review: CUBRID PR #8804 (CBRD-27630)

**Verdict:** I found no defect that this PR introduces. Coverage is complete for invariants 1–5 and the shared question, at evidence level 3 (source path arguments). I did not build or run a probe, as instructed, so nothing is proven at execution level. The new `pgbuf_simple_fix` is exactly the base `need_fix=false` path with the dead code removed. The removed `need_fix=true` path really could unlock another thread's page lock, but no caller reaches it since 424cab5ef. One small issue that already exists in base is listed below.

### Pinned identity
- `git rev-parse HEAD` = `75fbefec84c2e2496de67d57e728279e0c9c4162`. `git status --porcelain` is empty.
- `git merge-base HEAD 8a9da4def…` = `8a9da4defad634c804dd87b15017e08552c6b355`.
- The patch sha256 is `4e9e8b08046675e3978df25cfd7016d39b728f1e6d56411f1bf7fd5eb2bcdb2a`. `git diff <merge-base> HEAD | sha256sum` gives the same value, so the patch is exactly the PR diff.
- `gh pr view 8804` (read-only): headRefOid `75fbefec84c2…`, author hornetmj, state OPEN.

### Inspected paths
- In `/home/vimkim/gh/cb/CBRD-27630/src/storage/page_buffer.c` (head):
  - `pgbuf_simple_fix` 2733–2767, `pgbuf_simple_unfix` 2780–2790, `pgbuf_dealloc_temp_page` 2800–2828.
  - `pgbuf_fix_release` search/claim/unlock sites 2282, 2351, 2387–2430, 2460–2556.
  - `pgbuf_search_hash_chain` 8243–8359, `pgbuf_delete_from_hash_chain` 8540–8625.
  - `pgbuf_lock_page` 8643–8741, `pgbuf_unlock_page` 8756–8832.
  - `pgbuf_claim_bcb_for_fix` 9051–9275, `pgbuf_victimize_bcb` 9382–9425.
  - `pgbuf_is_bcb_fixed_by_any` and `pgbuf_is_bcb_victimizable` 9995–10040.
  - `pgbuf_assign_direct_victim` 16474–16530, `pgbuf_get_direct_victim` 16643–16697, direct-victim predicates 17190–17205.
  - The direct-victim waiter in `pgbuf_allocate_bcb` 8935–8990, `add_fcnt` 1457–1468, BCB lock macros 979–991.
- Base `pgbuf_simple_fix` via `git show 8a9da4def:src/storage/page_buffer.c` lines 2735–2812.
- `/home/vimkim/gh/cb/CBRD-27630/src/storage/page_buffer.h:277-281`.
- In `/home/vimkim/gh/cb/CBRD-27630/src/storage/file_manager.c`: callers at 4023 and 4253, `file_destroy` 4058–4300, the third use of `file_sector_map_dealloc_temp` at 9100 (temp user-page reset), and NEW_PAGE fixes at 5453 and 5522.
- `double_write_buffer.c:3995` (`dwb_read_page`).

### Invariants

**1. Mutex accounting on every exit: holds. Not changed by the PR. Level 3.**

`pgbuf_search_hash_chain` returns in one of these states:
- **One-phase hit** (8253–8297): holds the BCB mutex. The hash mutex is never taken.
- **Two-phase hit:** holds the BCB mutex. The hash mutex is released at 8330 (trylock succeeded) or at 8343 (EBUSY, before the blocking lock).
- **Two-phase miss:** holds the hash mutex (comment at 8356–8357).
- **Trylock fails with a code other than EBUSY** (8334–8337): calls `er_set(ER_CSS_PTHREAD_MUTEX_TRYLOCK)` and returns NULL without releasing the hash mutex, so it still holds the hash mutex.
- **SA_MODE:** the BCB macros do nothing (989–991). The miss path still returns holding the hash mutex.

So every NULL return holds exactly the hash mutex and no BCB mutex. The new unconditional unlock at 2745–2750 is correct.

In base, `!need_fix || er_errid()==…TRYLOCK` short-circuits to the same unconditional unlock when `need_fix=false`. Both remaining callers pass false, so the two versions are identical. The `er_errid()` test only mattered for `need_fix=true`.

The two hit exits each unlock the BCB once: the direct-victim exit at 2752–2757 and the fcnt++ exit at 2759–2765. There is no double unlock and no leaked mutex.

**2. Direct victim: returning NULL is safe, and no remaining caller needed the invalidation. Level 3.**

- **The check is atomic with assignment.** Every assigner holds the BCB mutex: `PGBUF_BCB_CHECK_OWN` at 16495, and the call sites at 4326, 7444, 7546, 10318–10325, 10923, 11118 and 16574 all hold it. `simple_fix` checks the flag and calls `add_fcnt` within one continuous hold of the BCB mutex. After fcnt++, `pgbuf_is_bcb_fixed_by_any` (fcnt > 0) blocks any later assignment until `pgbuf_dealloc_temp_page` decrements it under the mutex.
- **A direct victim is clean and unfixed.** `pgbuf_assign_direct_victim` asserts this at 16491–16494.
- **The waiter proceeds normally.** Because the flag is no longer invalidated, `pgbuf_get_direct_victim` clears `VICTIM_DIRECT`, removes the BCB from the LRU, and it is victimized. Victimizing deletes it from the hash chain and runs `VPID_SET_NULL` at 8622.
- **If the waiter is interrupted** (8981–8985), the flags are cleared and the BCB stays in the hash chain, still clean. That is harmless; see the shared question below.
- **Both remaining callers** (file_manager.c:4023, 4253) were `need_fix=false` and never invalidated. Ordinary `pgbuf_fix` still invalidates at 2389–2393; that code is unchanged.
- **Side benefit:** removing the invalidate-and-fix path also removes the VOID-zone BCB leak described in 424cab5ef's commit message.

**3. Removing `already_locked`: behavior unchanged. Level 3.**

`git grep` on base finds exactly two calls: 2421 (`pgbuf_fix`, false) and 2764 (`simple_fix`, true, now deleted). Head has only 2420. `!false && X` equals `X`. The function is `static` (prototype at 1172), so no other translation unit calls it.

**4. Page-lock lifetime: the new `simple_fix` creates and removes no page lock, and the base defect was real. Level 3.**

The head function contains no call to `pgbuf_lock_page`, `pgbuf_unlock_page`, the claim function, or the hash-chain insert. `pgbuf_unlock_page` matches a lock record by VPID only (8800–8808), so it cannot tell its own record from another thread's.

A feasible schedule for the base defect. It needs a `need_fix=true` caller, which existed until 424cab5ef.
1. **A** (`simple_fix(P, true)`): misses while holding the hash mutex (base 2750). `pgbuf_lock_page` links record R_A, then releases the hash mutex. The claim runs with `already_locked=true`. `pgbuf_allocate_bcb` fails (interrupt, or a timeout waiting for a victim). The claim then calls `unlock_page(true)` (base 9171): it takes the hash mutex, unlinks R_A, releases the hash mutex, and wakes B.
2. **B** (`pgbuf_fix(P)`, asleep on R_A): resumes as WAITER and goes to `try_again`. It misses, claims, links R_B, releases the hash mutex, and starts reading P with no mutex held.
3. **C** (`pgbuf_fix(P)`): misses, finds R_B, and sleeps on it.
4. **A**: calls the second `unlock_page(true)` (base 2767). Under the hash mutex it finds R_B by VPID, unlinks it, and wakes C.
5. **C**: resumes as WAITER and retries. It misses because B has not inserted its BCB yet. It links R_C, becomes HOLDER, and reads P into a second BCB.
6. **B**: inserts its BCB into the hash chain (2549). Its `unlock_page(false)` then unlinks R_C. C inserts its own BCB. The hash chain now has two BCBs for P, and updates to one copy are lost.

Other double-unlock paths in head: none.
- The claim's failure paths (9121, 9178, 9201) each unlock once, and `pgbuf_fix` returns at 2421–2430 without unlocking again.
- After a successful claim, the failure paths at 2467 and 2511 unlock once. The success path unlocks once at 2549–2556.
- The `dwb_read_page` failure branch (9161–9166) would leak both the page lock and the BCB mutex. It cannot run, because `dwb_read_page` always returns `NO_ERROR` (`double_write_buffer.c:3995`, every return is `NO_ERROR`).

**5. Unlatched fcnt++: nothing introduced. Level 3.**

The hit path matches base `need_fix=false` line for line.
- **No half-loaded page is visible.** At head the only hash-chain insert is at 2549, after the read and the latch. A BCB that `simple_fix` can see has finished loading.
- **Victimization is caught.** The BCB leaves the hash chain under its BCB mutex and gets `VPID_SET_NULL` (8622) before that mutex is released. `search_hash_chain` re-checks the VPID after locking the BCB (8284, 8347) and retries.
- **fcnt updates are not lost.** `add_fcnt` is a compare-exchange loop (1457–1468), so it cannot lose an update against `pgbuf_lockfree_fix_ro`'s compare-exchange.
- **The removed load path** was the only place `simple_fix` inserted into the hash chain or the LRU. Removing it opens no new visible state.

### Shared challenge question
Yes. Every caller still gets what it needs, which is "drop the buffered copy if there is one, otherwise skip it". All three NULL cases behave exactly as base `need_fix=false`, because the head body is that path verbatim.

- **Miss:** nothing is buffered, so nothing needs dropping. A concurrent loader of a page belonging to a file being destroyed, reset or truncated is ruled out by temp-file ownership. That contract is the same as in base.
- **Direct victim:** the BCB is clean and unfixed (asserts at 16491–16494). It is either victimized (VPID nulled) or, if the waiter was interrupted, left in the hash chain still clean. A clean stale copy means the same as stale contents on disk: it is never flushed, and if the page is reallocated it is fixed with NEW_PAGE (file_manager.c:5453, 5522), which clears its contents (page_buffer.c:2537). I did not exhaustively check whether some temp-page reader relies on `ptype==PAGE_UNKNOWN` for such a leftover. Level 2–3.
- **Trylock error other than EBUSY:** the BCB may be left dirty, and a later flush writes a dead temp page. That only wastes I/O; there is one BCB per VPID, so no copies conflict. This only happens for an invalid mutex, so in practice it cannot be reached.

### Candidate findings (introduced by the PR)
None.

### Issue that already exists in base (not introduced; same in base)
**PRE-1 (P4, informational): a stale trylock error code can fail a later fix in the same thread.**
- **Location:** `pgbuf_simple_fix` 2745–2750 at head (the trylock-error NULL), and `pgbuf_claim_bcb_for_fix` 9067–9072.
- **Failure:** on that NULL, `simple_fix` leaves `ER_CSS_PTHREAD_MUTEX_TRYLOCK` (fatal severity) set in the thread's error state. Both callers treat NULL as "not buffered" and do not clear it. A later `pgbuf_fix` miss in the same thread checks `er_errid()==ER_CSS_PTHREAD_MUTEX_TRYLOCK` in the claim and returns NULL with `retry=false`, so the fix fails although nothing is wrong. Example: during `disk_unreserve_ordered_sectors` in `file_destroy`.
- **Reachability:** requires `pthread_mutex_trylock` to return something other than 0 or EBUSY, which happens only for an invalid mutex. The behavior is identical in base.
- **Fix direction:** a separate cleanup, not this PR. The claim should get an explicit out-flag instead of testing `er_errid()`, or the callers should handle the error.
- **Evidence:** level 2.

### Cleared risks
- Leaked or doubly released hash mutex on the NULL path (invariant 1).
- A remaining caller depending on the direct-victim invalidation (invariant 2).
- Any change to `pgbuf_fix` from removing `already_locked` (invariant 3).
- Any remaining double unlock of a page lock in develop (invariant 4).
- Seeing a half-loaded or victimized BCB, or losing an fcnt update (invariant 5).
- `dwb_read_page` failure leaking a page lock: the branch is dead.
- Compile variants: the header declaration is unconditional, SA_MODE locking matches base, and no callers exist in `unit_tests` or anywhere else in the repo (`git grep` at HEAD finds only file_manager.c:4023 and 4253).
- CI: the gha-ci build (release and debug), medium, sql, sql_by_cci and shell checks all pass on PR head 75fbefec84. Only "Check TC PRs" fails, which is the expected TC gate. The workflow run's `headSha` field shows the default-branch commit because the run was triggered by a comment, so the claim that head was tested rests on the status being attached to the head commit.

### Rejected hypotheses
- **"The unconditional unlock differs from the old `er_errid()` check":** for `need_fix=false` the old condition already short-circuited to an unconditional unlock.
- **"A direct-victim assignment can slip in between the flag check and fcnt++":** both happen under one hold of the BCB mutex, and every assigner holds that mutex.
- **"Removing the API breaks pending merges":** 12 `origin/feature/*` branches that predate 424cab5ef still call `simple_fix(…, true)`, directly or through `qmgr_get_old_page_simple_fix`. Merging develop into any of them would fail to compile, not misbehave at runtime, and 424cab5ef already deletes the wrapper. Not a defect.

### Unresolved
- **No execution evidence of my own** (building was not allowed). The author's gdb hit/miss counts on base and head, and CI, are the only execution evidence; I did not replay them. The cheapest decisive check would be a debug build with a fault-injected `pgbuf_allocate_bcb` failure on base with a temporary `need_fix=true` caller. That would prove the base defect only; head has no such path to test.
- Whether any temp-page reader depends on `ptype==PAGE_UNKNOWN` for a clean leftover copy (direct-victim case). This is the same in base, so it does not block the PR.

**Coverage: complete** at the source level, evidence level 3; execution unproven. Budget: about 37 tool calls.

_Model: opus / xhigh; 42 tool uses, ~138k subagent tokens, 419 s (harness telemetry)._
