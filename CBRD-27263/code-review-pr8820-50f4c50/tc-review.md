# TC PR CUBRID/cubrid-testcases-private-ex#5253 — coordinator review notes

- Head: 0a94c2c3bc984bfac98734163fd4fc6c97c09474 (tc/pr-8820 -> develop), author cubrid-tc-sync-bot (content by engine author), +214/-0, 2 new files:
  - shell/_40_guava/cbrd_27263/cases/cbrd_27263.sh (+131)
  - shell/_40_guava/cbrd_27263/cases/cbrd_27263.py (+83)
- Not a placeholder: a real gdb-driven shell regression for path A (lock-free fix steals another request's dealloc protection).
- Reviews at snapshot: lht1199 APPROVED; vimkim requested.

## Source checks
- Breakpoint target pgbuf_get_holder() is called at the start of fast_path (src/storage/page_buffer.c:2642 at engine head 50f4c509), before the
  `if (avoid_dealloc_registered)` release at :2653. So S1, stopped there after a latch-path fix of OLD_PAGE_PREVENT_DEALLOC, still has its
  registration (avoid >= 1), as the TC assumes. The block is `#if !defined (NDEBUG)` — matches the TC's release-build skip.
- Caller-frame filter accepts pgbuf_fix_internal (head) and pgbuf_fix_debug/release (pre-fix build), so the same TC discriminates before/after.
- Lock-free condition (pgbuf_lockfree_fix_ro, page_buffer.c:8514..): latch_mode == READ, no waiter, fcnt > 0. S1 holds READ on P and is stopped,
  so S2's READ fix of P deterministically goes lock-free (S2 hit records avoid==1, the TC checks this explicitly → no silent pass if S2 takes the latch path).
- Discrimination: pre-fix S2 decrements 1 -> 0 at the common release (fetch_mode test) → TC NOK; post-fix avoid_dealloc_registered=false → stays 1 → OK.
  Author's table: before-fix optdebug NOK, after-fix optdebug/debug OK, release skipped OK.

## Observations (non-blocking)
1. Coverage: only path A is regression-tested. H (unknown-group early release), C/D/E/F (failed latch / early exit / refix failure) and the
   1c17ee0c5 victimized-BCB skip are covered only by the author's ad-hoc gdb scripts attached to JIRA (K2/K3/K6), not by CI.
2. Missing gdb / gdb-python is NOK (documented, consistent with cbrd_27547). Release build writes OK without checking (documented).
3. S1 selection = first TT_WORKER fix through pgbuf_fix with avoid>=1 after arming; it relies on 'select 1' fixing the root-class heap page with
   PREVENT_DEALLOC first. If a future change makes another PREVENT_DEALLOC page fixed first by a worker that S2 does not READ-fix, the TC NOKs with
   "S2 did not fix the page lock-free" — a false NOK, not a false OK (fails safe).
4. Runtime under gdb with a Python-conditioned breakpoint on a hot function (every worker pgbuf_fix after arming) — author measured 74 s on optdebug; acceptable for _40_guava.
