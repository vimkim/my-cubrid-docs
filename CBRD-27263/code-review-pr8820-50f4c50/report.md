# Code review: CUBRID/cubrid#8820 (CBRD-27263) — dealloc protection ownership in page buffer

- Goal: defect review of PR #8820 (author hornetmj) and companion TC PR CUBRID/cubrid-testcases-private-ex#5253, draft-only (nothing published or posted).
- Snapshot: base `f08c159c3173c6a98f0b46e67bef94b4e9561c42` (origin/develop), merge base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`, head `50f4c509b8e7854b1dcaf66934f598832aece611`; `git diff 26c69b7c69..50f4c509b8`, patch sha256 `cb036e769089767eac81f268e280ed8b37256ad570b843922fffc9c6a310969f`. 1 file: `src/storage/page_buffer.c` (+116/-16).
- TC snapshot: tc/pr-8820 head `0a94c2c3bc984bfac98734163fd4fc6c97c09474` (+214/-0, 2 new files).

## Verdict

- **Engine #8820: `no-confirmed-findings`.** Follow-up review required: **no**. No P0–P2 defect; the residual risks below are P3, pre-existing in class, strictly narrower than base, and already documented by the author in code comments.
- **TC #5253: `no-confirmed-findings`.** Not a placeholder — a real gdb-driven shell regression for path A that discriminates before/after the fix.

## What the change does and why it is safe

The BCB dealloc-protection count (low 16 bits of `count_fix_and_avoid_dealloc`) is now released only by the request that registered it:
- `pgbuf_fix_internal` tracks `avoid_dealloc_registered`; the lock-free READ path never registers and therefore no longer releases (fixes A: a lock-free fix stole another request's protection).
- A failed conditional latch from `pgbuf_ordered_fix` hands the registration (BCB pointer) to the caller; every other failure releases it under the BCB mutex with a `VPID_EQ` check (fixes C/D: base leaked on these paths).
- `pgbuf_ordered_fix` keeps the protection through the unknown-group reorder (fixes H: page was unprotected and unfixed while waiting), releases it on a successful refix only when the refixed BCB is the remembered BCB, otherwise at `exit:` under the BCB mutex with `VPID_EQ` (fixes E/F).

Safety facts (all verified at source level 3 by ≥2 reviewers; the coordinator re-read these source facts at the head):
1. Every registration in `pgbuf_fix_internal` is released or handed off exactly once — both `goto try_again` (2475) and `goto fast_path` (2432) precede registration (2530); hand-off clears the local flag (2555).
2. `pgbuf_ordered_fix` has a single `return` (14080); the kept pointer is nulled at both release sites (13911, 14049), so no double release; the requested page never appears among saved holders (13477), so the holders loop cannot also release it.
3. The kept BCB pointer is never dangling (static BCB table). A BCB with nonzero count and fcnt 0 **is** victimizable (10169-10187), but the count is reset at every VPID change under the BCB mutex (8772, 9283, 9850), so skipping the release on VPID/pointer mismatch never leaks and never touches another page's count.
4. Unmutexed unregister sites hold a fix (no concurrent reset); new mutexed sites hold no other BCB/hash mutex (latch-failure returns always drop the BCB mutex), so no new lock order / self-deadlock.
5. Consumers (`vacuum.c:1962`, `heap_file.c:3642-3651`) only skip removal on a nonzero count — they never wait, so the longer protection in path H only defers reclaim.
6. Counter is in-memory only; no log record, recovery path, on-disk format or replication item is touched → recovery and HA not applicable. SA_MODE: BCB lock macros empty, `pgbuf_has_prevent_dealloc` false, compiles clean.

## Confirmed findings

None.

## Unverified / residual risks (non-blocking, P3)

| ID | Risk | Status | Reviewers |
|---|---|---|---|
| R-1 | Same BCB victimized and reloaded with the **same** page between the failed latch and the release (2584-2589, 13902-13912, 14037-14049) passes the pointer+`VPID_EQ` check and can decrement a registration made by another request on the new load → vacuum could remove that page → `ER_PB_BAD_PAGEID`/assert on refix. Needs two victimizations of one slot within a reorder window plus a µs window. | Source-only (level 3), unproven at runtime. Author-accepted in comments; base had a strictly wider hole (released on whatever BCB held the page). Fix direction if wanted: per-BCB load generation recorded with the kept pointer. | C-1 (opus), S-1, V-2 (sonnet) — same root cause, deduplicated |
| R-2 | Kept protection is lost if the requested page's BCB (fcnt 0) is victimized during the H wait; vacuum may then remove the page. | Pre-existing (base lost it earlier); documented in PR comment at 13739-13742. Follow-up design choice (victim selection ignoring the count is intentional, 17508-17519). | V-1 |
| R-3 | Holder release at `exit:` (14052-14076) and restore (13940-13943) still use hash search / refixed BCB, the same unowned-decrement class the PR fixed for the requested page. | Pre-existing, out of PR scope; the PR comment at 14039-14041 calls it "wider". Candidate follow-up: store registered BCB in `PGBUF_HOLDER_INFO`. | S-2 |
| R-4 | New `PGBUF_BCB_LOCK` on a remembered BCB that was victimized and is being reclaimed can wait behind its disk read (claim holds the BCB mutex during `fileio_read`, 9291-9330). No deadlock. | Informational, same rare window as R-1. | S-3 |
| R-5 | A leaked count survives `pgbuf_dealloc_page` and is carried to a reallocated page until victimization (extra vacuum skip only). | Pre-existing, informational; PR reduces leaks. | V-3 |

Dropped / rejected hypotheses (by reviewer): self-deadlock on new BCB lock (all — rejected, mutex dropped on all latch-failure returns); lock-order inversion with victim/flush/hash threads (concurrency — rejected, those only TRYLOCK); plain-store reset racing CAS (concurrency — rejected); double release after hand-off (all — rejected); callers depending on old early release (vacuum — rejected); recovery/HA impact (vacuum — rejected); compile/indent issues (systems — rejected with level-4 evidence).

## Checks actually run

| Check | Result | Artifact |
|---|---|---|
| Coordinator debug build+install of head (`just configure-build-and-install`, preset debug_gcc) | exit 0; 0 warnings in page_buffer | local run log |
| `cubrid-static-check 26c69b7c69 50f4c509b8` | 0 new cppcheck / clang-tidy / CPD; lizard flag only from body move into `pgbuf_fix_internal` | local run log |
| Systems reviewer: `g++ -fsyntax-only` debug/NDEBUG × SERVER/SA, extra -Wunused-*; GNU indent `-st -l120 -lc120` | all exit 0, no new warnings; indent zero diff | systems reviewer report (local) |
| Systems reviewer: -O2 disassembly of `pgbuf_fix_release` | 3 instructions + `jmp pgbuf_fix_internal` | systems reviewer report (local) |
| Coordinator source-fact replay (victimizable, reset sites, zero-wait demotion, single return) | confirmed | local evidence file |
| Existing CI: gha-ci run 46431029684 (issue_comment, started 2026-11-30T13:41Z after head commit 13:21Z) | build debug/release, test_medium/sql/shell/sql_by_cci passed; exact engine SHA not independently pinned | `gh pr checks 8820` |
| Runtime replay of R-1/R-2 | **not run** (no candidate reached confirmed status) | — |
| Author's K1–K6 gdb scripts | **not replayed** (author evidence only) | JIRA attachments |

CI note: `Check TC PRs` is failing — the TC Merge Gate (TC PRs not yet merged/closed). Not a code finding.

## Coverage

See [coverage.md](coverage.md). All changed hunks owned; shared challenge answered independently by opus and sonnet; HA marked not applicable with a source reason. Coverage complete for assigned invariants; runtime interleavings of R-1/R-2 are unexamined (accepted as non-material because pre-existing and narrowed).

## TC #5253

See [tc-review.md](tc-review.md). The breakpoint `pgbuf_get_holder()` at fast_path (2642, `!NDEBUG`) sits before the release at 2653, so S1 is observed with its registration; the lock-free condition (READ holder, fcnt>0, no waiter) makes S2's lock-free fix deterministic and the TC checks it explicitly. Pre-fix NOK / post-fix OK per author. Non-blocking: only path A is in CI; H/C–F/K6 rely on JIRA-attached scripts.

## Budget

Bounded mode, no hard cap enforced; no usage telemetry available. 3 in-process reviewers (concurrency opus xhigh ~33 tool calls; systems sonnet xhigh ~60; vacuum sonnet xhigh ~40) + coordinator. Subagent tokens reported by harness: 149,528 / 217,402 / 182,266. No retries, no overshoot beyond targets (systems hit its ~60 target).

## Follow-up issue

The pre-existing holder-page part of R-3 (and the residual R-1, same root cause: a registration has no identity of its own) is filed as [CBRD-28573](https://jira.cubrid.org/browse/CBRD-28573) (sub-task of CBRD-27193). R-2 (protection lost to victimization) is a design trade-off the original code comment already accepts (base `page_buffer.c:17407-17419`).

## Publication

Published to my-cubrid-docs on 2026-12-02; GitHub reviews posted on #8820 (APPROVE, two non-blocking inline comments) and #5253 (APPROVE) after user approval. Raw logs, reviewer transcripts and the static-check output stay in the local review run directory.
