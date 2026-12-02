# Coverage — CUBRID/cubrid#8820 @ 50f4c509b8e7854b1dcaf66934f598832aece611 (merge base 26c69b7c6962fc56f69a7273a6b2fb225e1a030e)

| Path / invariant | Primary | Second | Evidence (level) | Result | Remaining action |
|---|---|---|---|---|---|
| page_buffer.c `pgbuf_fix_internal` exit paths (register 2527-2531, hand-off 2548-2556, E2 release 2579-2590, E3 2558-2578, fast_path 2653-2658) | systems (sonnet) | concurrency (opus) | full exit table, both reviewers (3); 4-variant `g++ -fsyntax-only` (4) | each registration released or handed off exactly once | none |
| `pgbuf_ordered_fix` exit paths (single return 14080, refix release 13902-13912, exit release 14037-14049) | systems | concurrency | exit table (3); coordinator grep: single `return` at 14080 | kept registration released exactly once | none |
| BCB victimization / reuse vs kept pointer (shared challenge) | concurrency (opus) | systems (sonnet), vacuum (sonnet, independent) | victimizable ignores count (10169-10187); count reset at 8772/9283/9850 under BCB mutex — replayed by coordinator (source-facts.txt) (3) | VPID/pointer-mismatch skip never leaks; same-BCB same-page reload can still decrement a foreign registration (R-1) | optional gdb check (R-1) |
| register/unregister atomicity and mutex rules | concurrency | systems | ATOMIC_INC / CAS clamp at 0 (17474-17528) (3) | all unmutexed sites hold a fix; mutexed sites re-check VPID | none |
| Lock order of new PGBUF_BCB_LOCK (2584, 14043) | concurrency | systems | failure returns of latch fn drop mutex; bcbmon one-mutex rule (3) | no deadlock; rare wait behind a page read (R-4) | none |
| Lock-free fast path (path A) | concurrency | systems | `pgbuf_lockfree_fix_ro` never registers (8514-8590) (3); author K1 + TC #5253 (5, author-run) | fixed | none |
| Vacuum consumers (vacuum.c:1962, heap_file.c:3642-3651) | vacuum | concurrency | readers only skip; never wait (2-3) | longer protection in path H only defers reclaim | none |
| Callers of ordered fix with PREVENT_DEALLOC (heap_file, scan_manager, locator_sr) | vacuum | — | caller list (2-3) | none depends on old early release | none |
| Recovery / WAL / on-disk | vacuum | — | counter in-memory only; no log record change; no recovery caller (3) | not affected | none |
| HA | vacuum | — | no log/replication item produced or changed | not applicable | none |
| Compile variants (debug/release × SERVER/SA), GNU indent | systems | coordinator build | systems: 4 variants syntax-only exit 0, indent zero diff (4); coordinator debug build+install exit 0, 0 page_buffer warnings (4) | clean | none |
| Static analysis | coordinator | — | cubrid-static-check: 0 new cppcheck/clang-tidy/CPD; lizard flag = body move (4) | clean | none |
| Performance of wrapper | systems | vacuum | -O2 disassembly: `pgbuf_fix_release` = 3 insns + jmp (4, code-derived); no measurement | negligible by code; unmeasured | optional (author K5 not replayed) |
| TC CUBRID/cubrid-testcases-private-ex#5253 | coordinator | — | source read vs engine head ([tc-review.md](tc-review.md)) (3); author runs (5, author-run); gha-ci test_shell pass run 46431029684 (started after head commit; tested SHA not independently pinned) | valid regression for path A | none |

Shared challenge question: "Can any exit leave a registration leaked or decrement one it did not make, incl. victimization/reuse?" — concurrency (opus) and systems (sonnet) answered independently; vacuum (sonnet) independently checked the reuse half. All three: no leak; only the same-BCB same-page reload window remains (author-accepted). Model diversity: opus + sonnet (achieved).
Runtime replay of residual races: not run (no candidate reached confirmed status; all residuals are pre-existing-class and author-documented).
