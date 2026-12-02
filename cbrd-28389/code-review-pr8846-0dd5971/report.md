# Code review — CUBRID/cubrid#8846 [CBRD-28389]

PR: [CUBRID/cubrid#8846](https://github.com/CUBRID/cubrid/pull/8846) · reviewed 2026-12-02

Goal: review whether removing `set_waiter_exists (&bufptr->atomic_latch, true)` before the `PGBUF_LATCH_FLUSH` wait in `pgbuf_discard_page ()` is correct and safe.

**Most consequential result:** no confirmed defect. The flag is only consumed by latch-fix/unfix paths that need a fixer; flush-waiter wakeup and victim protection are both queue-driven (`next_wait_thrd`) and FLUSHING-flag driven, so nothing relied on the removed set. The change aligns the discard path with the post-CBRD-27970 convention already used by `pgbuf_bcb_safe_flush_internal ()`.

## Verdict and follow-up

- Verdict: `no-confirmed-findings`
- Follow-up review required: **no**. Open items below are pre-existing or outside the diff; none is a material unproven safety fact for this change.
- Snapshot: head `0dd59712ff609b9dfa60538dffb377f8b21f1b1d`, merge base `fe55e3d2eeb5d1622ab74f604314df4331d73f0f`; PR head rechecked unchanged before writing this report (GitHub baseRefOid now `18607263cc98adad6f33c6de8f5148180ae10efb`; develop drift reviewed, see below).

## Confirmed findings

None.

Minor (non-blocking, P3, cosmetic): the new comment at `page_buffer.c:3651-3653` reads well; one reviewer noted only a sentence-start-after-parenthesis style nit. Not worth a change.

## Safety facts and effects outside the diff

Changed behavior: a thread in `pgbuf_discard_page ()` waiting for an in-flight flush no longer sets `waiter_exists`; the BCB therefore no longer reaches the invalid list with a stale bit, and a contract-violating fixer during that wait would now get its latch instead of spinning on the idle CAS (CBRD-27084 shape).

| # | Safety fact | Source (head) | Level | Owners |
|---|---|---|---|---|
| S1 | Every reader of `waiter_exists` (2952 promote, 7000 heal, 7037–7119 fix CAS, 7357 unlatch, 8435/8516 lock-free READ, 7727 assert exempting FLUSH) requires a fixer/holder; none relies on a FLUSH waiter setting it. No reader outside `page_buffer.c`. | page_buffer.c lines listed | 3 | both reviewers |
| S2 | No lost wakeup: enqueue and "clear FLUSHING + wake queue" serialized by BCB mutex; entry lock held across mutex release → suspend; `pgbuf_wakeup_uncond` sets `resume_status`. | 7749–7777, 11795–11828, 16640–16648, 12502–12510 | 2–3 | both |
| S3 | Victim protection while discard is queued uses `next_wait_thrd` (`pgbuf_is_bcb_fixed_by_any` 10057) and FLUSHING in `PGBUF_BCB_INVALID_VICTIM_CANDIDATE_MASK` (266–270), not the bit. | 10045–10062, 16609–16611, 17338 | 3 | both (shared Q1) |
| S4 | Only two `pgbuf_block_bcb (…, PGBUF_LATCH_FLUSH, …)` callers (3655 discard, 9671 safe_flush); at base the removed line was the only `set_waiter_exists (…, true)`. Confirms PR claim. | 3655, 9650–9671, 7740 | 2 | concurrency |
| S5 | Retry/interrupt paths unchanged and correct: `goto retry` re-validates VPID/fcnt/dirty/flushing/avoid_victim under mutex; interrupt clears error and re-waits (one-shot `resume_status`, no spin). | 3603–3689, 7778–7812 | 2 | both |
| S6 | Recovery/HA N/A: bit is in-memory only (`PGBUF_ATOMIC_LATCH`, 493); durability wait for the flush before sector unreserve is unchanged; no log/disk/protocol change. Both callers (`file_destroy` file_manager.c:4209, `pgbuf_rv_discard_unreserved_pages` via log_recovery.c:4320) behave the same. SA_MODE: `pgbuf_block_bcb` is a no-op. | as cited | 2–3 | systems-storage |
| S7 | Develop drift: 18607263cc (#8753, CBRD-28379) adds VOID_ZONE placement only when `blocked_reader_writer`; with this patch a FLUSH-only queue never sets it — consistent. 2c48c513d8 (debug helper) and f4c1a82107 (holder link field) don't touch the FLUSH-wait protocol. `git merge-tree` with origin/develop is clean. | git show of each | 2 | concurrency + coordinator |

Shared challenge Q1 (opus concurrency, sonnet systems-storage): both independently concluded no reader relied on the discard's set; same root safety facts (S1, S3), different source routes. Agreement is not proof; level 3 source argument, not executed.

## Coverage and verification

See [coverage.md](coverage.md); reviewer reports: [r1-concurrency.md](reviewers/r1-concurrency.md) (opus), [r2-systems-storage-recovery-ha.md](reviewers/r2-systems-storage-recovery-ha.md) (sonnet); identity and budget: [manifest.md](manifest.md). All changed paths (one hunk, `src/storage/page_buffer.c`) covered by two reviewers. Recovery/HA marked N/A with code reasons (S6).

Checks run: source reading only; `git merge-tree --write-tree origin/develop HEAD` (clean); coordinator re-read of hunk context and sibling at 9640–9660; coordinator check of `pgbuf_bcb_flush_with_wal` early returns ([source at head](https://github.com/CUBRID/cubrid/blob/0dd59712ff609b9dfa60538dffb377f8b21f1b1d/src/storage/page_buffer.c#L11676-L11712)). No build, no runtime probe (budget: account quota). Author's instrumented before/after (112 FLUSH waits: all 1 → all 0), C2 load (debug 8 min / release 4 min), related TCs, and CI (one known-unrelated flaky shell NOK) are reported in the PR description and were not replayed.

Untested: no executed interleaving of discard-wait vs. concurrent fixer; reliance on the existing "no fix of a destroyed file's page" contract (btree drop ordering vs. vacuum not traced).

## Unverified risks and dropped candidates

Pre-existing, not attributed to this PR:
- R1 (P3, source-only): `pgbuf_bcb_flush_with_wal ()` returns after `pgbuf_bcb_mark_is_flushing ()` (11682) on `tde_encrypt_data_page` failure (11692–11696) and `dwb_set_data_on_next_slot` failure (~11705) without visibly clearing FLUSHING or waking flush waiters in that excerpt; a later `pgbuf_discard_page ()` (or safe_flush) on that BCB could wait indefinitely. Coordinator confirmed the early returns in source; did not trace whether callers clean up. Candidate for a separate ticket, not a blocker here.
- R2 (P3, diagnostic only): interrupted FLUSH wait that no longer finds itself in the queue writes `latch_last_thread` without the mutex (7833).
- Optional hardening (declined by author in PR, reasonable): assert `waiter_exists == 0` on entry to the invalid list.

Dropped/rejected hypotheses: concurrency 5 (lost wakeup; victimization while queued; 7727 assert; lock-free READ during wait; 8199 FLUSH assert in wakeup_reader_writer), systems-storage 4 (missed wakeup; victimization/invalidate while queued; external reader of the bit; interrupt spin) — all disproven at source level.

## Budget accounting

- Mode: bounded, no explicit user limit; small envelope due to ai3 weekly quota. No hard cap enforced (prompt targets only).
- Agents: 2 in-process (opus concurrency: 17 tool calls / ~82k subagent tokens; sonnet systems-storage: 39 tool calls / ~136k subagent tokens — over its ~35 target slightly). No retries. Coordinator usage not measured.
