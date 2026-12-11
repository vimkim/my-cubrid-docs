# Code review: CUBRID/cubrid#8979 and CUBRID/cubrid-testcases-private-ex#5487 (CBRD-28272)

Goal: the first full review of the engine fix and its shell TC. Before the fix, NEXT VALUE and the CACHE write-back of a serial whose `_db_serial` row was relocated wrote the whole row over the home slot. The home slot holds only the relocation link, so this corrupted the serial heap. The fix writes the row in its forward slot. It also makes client full-row writes (ALTER SERIAL) on a relocated row keep the issued value and log a one-slot logical undo.

**Result: neither PR has a confirmed defect.**

- **Engine.** Four specialist reviewers each traced their own scope through the pinned source: systems/storage, concurrency, recovery, and HA. None found a defect that the PR introduces or exposes.
- **Two independent checks.** Two pairs of reviewers, each pair using two different models, answered the two consequential questions independently. Both pairs reached the same conclusion with source paths:
  - Write target and latch (SQ1): the written (page, slot) is write-latched and is the slot the row was read from.
  - Consumers of the new log pair (SQ2): every consumer handles it correctly.
- **One pre-existing low risk.** Two reviewers found it independently. The PR narrows it but does not close it (R1). It does not block merge.
- **Execution limit.** This round ran no build and no runtime. The host became unstable at 20:20, and the user then barred local compiles until it settles. The runtime checks the review planned are listed under [Deferred runtime checks](#deferred-runtime-checks). Existing gha-ci evidence covers the build and the new TC at the engine head.

## Snapshot

| | Engine | TC |
|---|---|---|
| PR | [CUBRID/cubrid#8979](https://github.com/CUBRID/cubrid/pull/8979) (author hornetmj) | [CUBRID/cubrid-testcases-private-ex#5487](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5487) (tc-sync bot, branch `tc/pr-8979`) |
| Base = merge-base | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (develop) | `57e5665dbe5ce3f5588c89c25493c22f243e3173` (develop) |
| Head | `23775ba7320f14ed19ed392706bca917ae04e34b` | `0e3d9ec3805aa8ed9c7431d6e11ca660e6e7a517` |
| Changed paths | `src/query/serial.c` (+113/−43), `src/storage/heap_file.c` (+128/−15) | `shell/_06_issues/_26_2h/cbrd_28272/cases/cbrd_28272.sh` (new, +153) |
| Comparison | `git diff 7c02f03b… 23775ba7…` (patch sha256 `9d7ae1ca…`) | `git diff 57e5665d… 0e3d9ec3…` (patch sha256 `11be0c88…`) |

The base and head SHAs of both PRs were rechecked before publication. Neither had moved.

## Verdict and follow-up

| PR | Verdict | Blocking | Follow-up review required |
|---|---|---|---|
| #8979 engine | `no-confirmed-findings` | 0 | **No.** All four reviewer assignments and both shared questions are complete at source level. The unexecuted recovery paths reuse the same functions as the REC_HOME logical undo that develop already ships, with only the record type changed (see [Safety facts](#safety-facts-and-effects-outside-the-diff)). The deferred runtime checks are optional extra evidence. They are not a precondition for merge. |
| #5487 TC | `no-confirmed-findings` | 0 | **No.** The items below are P3 or nits. TC-1 is resolved by the next gha-ci run, which the PR needs anyway after its develop sync. |

## What changed and why it is safe

### NEXT VALUE and CACHE write-back (`serial.c`)

At base, both writers worked as follows:

- They read the row with `heap_get_visible_version`.
- They wrote with `scan_cache.page_watcher.pgptr` and `serial_oidp->slotid`. That is the home page and home slot.
- For a REC_RELOCATION row, the record they read is a copy of the REC_NEWHOME record in the forward page, and the forward page was released after the read. So the write overwrote the relocation link with the whole row.

At head:

- Both writers use `heap_init_get_context` + `heap_get_last_version`. The home and forward pages stay write-latched until `heap_clean_get_context`.
- [`serial_row_target`](https://github.com/CUBRID/cubrid/blob/23775ba7320f14ed19ed392706bca917ae04e34b/src/query/serial.c#L1688-L1708) chooses the target:
  - REC_HOME → (home page, home slot)
  - REC_RELOCATION → (forward page, forward slot)
  - REC_BIGONE → `ER_QPROC_CANNOT_UPDATE_SERIAL` before any log record
- `serial_update_serial_object` uses that single (page, slot) for the space check, the redo record, and `spage_update`.

Safety facts (systems S1–S6, concurrency S1–S4, recovery F1–F2):

- **Latch mode.** `heap_scancache_quick_start_modify_with_class_oid` sets `PGBUF_LATCH_WRITE`. `heap_init_get_context` copies it, and both pages are fixed in that mode.
- **Retry.** If the forward fix unfixed the home page, `heap_prepare_get_context` re-reads the slot once with both pages latched. A second unfix returns `ER_PAGE_LATCH_ABORTED`, which becomes `ER_QPROC_CANNOT_FETCH_SERIAL`. That is an error, not a wrong write. This is the same function base used.
- **No page fix between read and write.** For a row at the latest `_db_serial` representation, nothing fixes a page between the read and the write:
  - `heap_attrinfo_start` now runs before any latch.
  - `read_dbvalues` takes the recache short-cut.
  - System classes have no OOS.
  - `lock_get_object_lock` does not block.
- **Deadlock freedom.** Every unconditional wait is ordered (`pgbuf_ordered_fix`). The writer holds both pages and waits for nothing else. Lock order is unchanged: entry mutex → page latch. The serial-cache claim runs after the pages are released.
- **Record type.** The logged type is the slot's own type: REC_NEWHOME on the forward slot. `spage_update` never changes a slot type. Redo (`heap_update_physical`) rewrites the type only when it differs. Runtime and redo therefore agree. At base they diverged: runtime left REC_RELOCATION holding a full row, and redo turned it into REC_NEWHOME.
- **WAL.** The redo record's LSA is set on the forward page. The append precedes `spage_update`, which dirties that page. All of this happens under the forward page's write latch.
- **Cleanup.**
  - `context` is initialised before every path that reaches `exit`/`exit_on_error`.
  - The new early `return` after a `heap_attrinfo_start` failure skips nothing the old path released. The caller releases claimed cache entries.
  - `heap_clean_get_context` hands the home page to the scan cache, and `heap_scancache_end` unfixes it once.

### Client full-row writes on a relocated row (`heap_file.c`)

- **When the merge happens.** `heap_update_relocation` now reads the forward record before the space checks. When the row is a `_db_serial` row, it merges the page's issued value with `serial_row_write_keep_value`.
- **Re-check after an unfix.** If `heap_fix_header_page` unfixed the pages, the function re-reads the forward record, re-merges, and recomputes `fits_in_home` / `fits_in_forward`. The recompute applies to every table.
- **Logging in the in-place branch.** That branch keeps the forward slot. It logs an undo-only `RVHF_SERIAL_DDL_UPDATE_UNDO` record and a redo-only `RVHF_UPDATE` record on the forward page and slot. This is the same scheme `heap_update_home` uses for REC_HOME.
- **Payload version 2.** The undo payload now carries `rec_type`, so a rollback restores the forward slot as REC_NEWHOME. Version 1 records are read as REC_HOME.

Safety facts (concurrency item 3, recovery F3–F8, HA 1.2–1.4):

- **The forward page stays latched from merge to write** in the in-place branch. A NEXT VALUE that runs while `heap_fix_header_page` has the pages unfixed is caught by the re-read. `page_was_unfixed` is sticky:
  - It cannot miss an unfix.
  - A stale `true` only causes one redundant re-read under the latch.
- **Branch choice is always valid.** For any boolean result of the recompute, the four branches remain exhaustive. For non-serial tables the recompute can now pick the in-place or move-to-home branch where base always inserted a new forward record. Each branch logs exactly as it does without an unfix.
- **Rollback and restart.** These were traced for each crash point (recovery report, table in item 2):
  - The CLR is `RVHF_UPDATE` with the payload's REC_NEWHOME type.
  - A crash between the undo and redo records leaves the old row, and rule 0 restores it.
  - CLR redo is idempotent under the page LSA.
  - Without the version 2 `rec_type`, rollback would turn the forward slot into REC_HOME. That field is what makes this branch correct.
- **`_db_serial` is MVCC-disabled.** The `prev_version_lsa` and vacuum-notify paths, which would now point at a redo-only record, are unreachable for it.
- **Supplemental logging and flashback.** `check_supplemental_log` is false for system classes, so the `supp_undo_lsa`/`supp_redo_lsa` copies never run for `_db_serial`. Flashback asserts a non-system class.
- **HA.**
  - The repl item carries the home OID and key, not a slot. Its LSA is the redo-only `RVHF_UPDATE`, which has the same shape as REC_HOME NEXT VALUE.
  - The applier never runs master undo records.
  - On the slave, `serial_row_write_undo` returns early for `LOG_CHECK_LOG_APPLIER`, so the slave logs the physical undoredo.
  - `serial_repl_apply` is honoured in the relocation path exactly as in the REC_HOME path.
- **Payload layout.** `rec_type` occupies the version 1 padding byte at offset 5, so `offsetof(repid) == 8` and `sizeof == 112`. The `static_assert` pins this. The release and debug gha-ci builds at this head passed.

## Shared challenge questions

| ID | Question | Reviewers (model) | Independent answers |
|---|---|---|---|
| SQ1 | Is the (page, slot) that `serial_update_serial_object` checks, logs and writes always write-latched and the slot that holds the row that was read, including after `heap_prepare_get_context` retries? | systems (sonnet), concurrency (opus) | Both: **yes** for REC_HOME and REC_RELOCATION, including the retry. Both independently named the same caveat, R1. |
| SQ2 | Does every consumer handle the undo-only `RVHF_SERIAL_DDL_UPDATE_UNDO` + redo-only `RVHF_UPDATE` pair: rollback, savepoint, restart undo/redo, CDC, flashback, HA applier, log copy? | recovery (opus), HA+TC (sonnet) | Both: **yes**. Rollback, restart undo and restart redo are correct. CDC and flashback do not apply to `_db_serial`. The HA applier and log copy are unaffected. Each consumer is cited with file:line in both reports. |

## Findings

No `P0`–`P2` defect. Non-blocking items:

### Engine

- **R1 (unverified risk, pre-existing, low). An older-representation row can still unfix the row's pages between read and write.** Found independently by systems F1 and concurrency CONC-R1.
  - **Path.** `heap_attrinfo_start(..., -1)` caches only the latest `_db_serial` representation. A row stored under an older repid makes `heap_attrinfo_read_dbvalues` call `heap_attrinfo_recache` ([heap_file.c:11777](https://github.com/CUBRID/cubrid/blob/23775ba7320f14ed19ed392706bca917ae04e34b/src/storage/heap_file.c#L11777-L11845)). On a classrepr cache miss with a failed conditional fix, that reaches `heap_get_class_record`, which does an ordered fix of a root class page. That fix can unfix and re-fix the latched serial pages. Nothing checks `page_was_unfixed` afterwards.
  - **Preconditions, all required:**
    - a `_db_serial` row last written under an older representation (the first write after a schema-changing upgrade)
    - a cold classrepr cache for that repid
    - a concurrent writer holding the root class page
    - a concurrent mover of the row inside that window
  - **Not introduced.** Base had the same window with the home page latched. The PR moves `heap_attrinfo_start` out of the latch, which narrows the window.
  - **Comment.** The new comment at [serial.c:1142](https://github.com/CUBRID/cubrid/blob/23775ba7320f14ed19ed392706bca917ae04e34b/src/query/serial.c#L1142) says the start runs "before any page of the row is latched". That is accurate for the start call, but the comment implies the window is closed, and it is not closed for older-repid rows.
  - **Optional fix.** After `heap_attrinfo_read_dbvalues` in both callers, fail with `ER_QPROC_CANNOT_FETCH_SERIAL` or re-read when either watcher's `page_was_unfixed` is set. Alternatively, narrow the comment.
  - **Cheapest decisive check.** Read the upgrade/migration scripts for any `_db_serial` schema change that leaves rows at an old repid.
- **O1 (P3, informational). A pre-PR develop binary replays a version 2 payload as REC_HOME.**
  - If a database crashes under this head with an uncommitted in-place ALTER on a relocated serial, and is then restarted with a pre-PR develop binary, that binary ignores `rec_type` and writes REC_HOME into the forward slot.
  - The payload exists only on develop and is in no release, so this is ordinary develop log compatibility.
  - Optional: add one clause to the PR's compatibility note.
- **O2 (P3, cosmetic).** The `if (attr_info_p != NULL)` guard in both `exit_on_error` blocks is now always true.

### TC #5487

- **TC-1 (P3). The head TC's `relocated_slots` has not run in CI.**
  - gha-ci run [47518465791](https://github.com/CUBRID/cubrid/actions/runs/47518465791) passed `cbrd_28272` at engine `23775ba7` with TC revision `bef0d9a954c5`, not the head `0e3d9ec3` ([evidence/tcc-cbrd_28272.txt](evidence/tcc-cbrd_28272.txt)).
  - The only delta replaces the per-page `show slotted page slots | grep -c RELOCATION` with `show heap capacity`'s `Num_relocated_recs` ([evidence/tc-delta-ci-to-head.patch](evidence/tc-delta-ci-to-head.patch)).
  - Source supports the new counter: `Num_relocated_recs` counts `REC_RELOCATION` slots (`heap_file.c:10582`), and the parse uses the same idiom as the previous version.
  - The author reports local runs at head. The next gha-ci run covers this; the PR needs one anyway after its develop sync.
- **TC-2 (P3, coverage).** Check 2 is a regression guard for the ALTER path on a relocated row. It does not distinguish between branches, and it does not exercise the merge with a concurrent NEXT VALUE. The PR documents why: two ordered sessions are needed, so the case stays in the engine script `cbrd28272-c7.sh`. Check 2 is a full `rollback` after a `savepoint`, so `ROLLBACK TO SAVEPOINT` of the new undo is not exercised.
- **Nits.**
  - **Verdict numbering drift.** A failing check can emit two or three `write_nok` lines (message, then `query.log`, or `restart.log`), which shifts the later case numbers.
  - **Broad cleanup pattern.** `rm -f *.log *.sql` is broad; prefer explicit names.
  - **`deletedb` stdin.** `cubrid deletedb` runs without `< /dev/null` (writing-rules.md:115).
  - **Random comments.** They are not logged, so a NOK run is hard to replay.
  - **Vacuum wording.** The DESCRIPTION's "and a vacuum" is misleading: `_db_serial` deletes are physical, and the drops themselves free the room.

The rulebook check (`cubrid-tc-rules-check`, head SHA, base `57e5665d`) exits 0 but skips shell TCs ([evidence/tc-rules-check.txt](evidence/tc-rules-check.txt)). The HA+TC reviewer compared the TC with `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md` and `shell/rules/writing-rules.md`. Placement, header, `cubrid_createdb` sizes, `abort_test` form, `write_nok <file>` use, `change_db_parameter` restoration by `finish`, cleanup order and timeouts all conform.

## Safety facts and effects outside the diff

| Effect | Owner | Safety fact | Evidence level | Remaining uncertainty |
|---|---|---|---|---|
| NEXT VALUE now holds the forward page too | concurrency, systems | Ordered fixes and no wait while both pages are held, so no deadlock cycle | 3 | Not stress-tested (deferred C3) |
| Write target for relocated rows | systems, concurrency | `serial_row_target` uses the latched watcher from the last `heap_prepare_get_context` pass | 3 | R1, older repid only |
| `heap_update_relocation` recompute for all tables | systems, concurrency, recovery | The recompute runs under the latch, branches stay exhaustive, and each branch logs as without an unfix | 3 | Not forced at runtime (deferred C4) |
| Rollback and restart of the forward-slot logical undo | recovery, HA (SQ2) | v2 `rec_type`; the same functions as the shipped REC_HOME undo; idempotent CLR | 3 | Restart undo and CLR redo not executed (deferred C1, C2) |
| HA slave applying a relocated row | HA | Same keep-page rules as REC_HOME; physical undo on the applier | 2–3 | The PR body reports a 2-node HA run; not replayed here |
| CDC, flashback | HA, recovery | System class, so no supplemental log | 3 | — |

## Coverage and verification

Coverage per path and invariant: [coverage.md](coverage.md). Reviewer reports: [systems-storage](reviewers/systems-storage.md), [concurrency](reviewers/concurrency.md), [recovery](reviewers/recovery.md), [ha-tc](reviewers/ha-tc.md).

| Check | Revision | Result |
|---|---|---|
| `cubrid-tc-rules-check --repo <tc> --branch 0e3d9ec3… --base 57e5665d…` | TC head | exit 0; shell TC skipped (rules not implemented) |
| gha-ci run 47518465791: build (debug), build (release), test_medium | engine `23775ba7` | passed |
| gha-ci run 47518465791: `cbrd_28272` shell (shard 36, optdebug) | engine `23775ba7`, TC `bef0d9a9` | PASS |
| `cubrid-tc-health pr 8979 --head 23775ba7…` | engine head | 2 failed TCs, both PR-unrelated: `cbrd_28239` (untriaged, repeated across PRs) and `cbrd_27099` (flaky); `likely_new` 0 ([evidence/tc-health.txt](evidence/tc-health.txt)) |
| Local debug build and install of the head | — | **not run.** Started, then interrupted by the 20:20 host restart. Not resumed, because the user forbade local compiles until the host is stable. |
| Focused shell run of `cbrd_28272` at the TC head | — | **not run** (needs the local build) |
| `cubrid-static-check` | — | **not run** (needs a compile database) |

### Deferred runtime checks

These are optional evidence for a later round on a stable host. Each needs a debug build of the head and a 4K-page database set up like `cbrd_28272`.

- **C1. Loser restart undo.**
  1. Session A runs `alter serial s29 comment '<1000 chars>'; savepoint sp1;` and keeps the transaction open.
  2. Session B calls `s29.next_value` three times.
  3. Kill `cub_server` with kill -9 and restart.
  4. Expect: the old comment, values that continue after B's, 2 relocated slots, and `checkdb` 0.
- **C2. CLR redo.** Set `FI_TEST_SERIAL_DDL_UNDO_HOLD_AFTER_CLR`, run ALTER then rollback, and kill the server during the hold. Expect the same result as C1.
- **C3. ROLLBACK TO SAVEPOINT, then a cross-page stress.**
  1. Run `alter X; savepoint; alter Y; rollback to savepoint; commit`. Expect X.
  2. Run a stress with crossed home/forward pages: 4 sessions of NEXT VALUE plus an ALTER loop. Expect no hang, no duplicate, and `checkdb` 0.
- **C4. Header-unfix re-merge.** Hold the `_db_serial` header from a CREATE SERIAL stopped in gdb while ALTER waits in `heap_fix_header_page`, and run NEXT VALUE in between. Expect `heap_file.c:30568` to be hit and no value reissued.
- **C5. The TC at its head**, on the local debug build (6 OK), and optionally on base (checks 3–6 NOK).

## Budget accounting

- **Mode.** Bounded; the user set no absolute budget. No hard cap was enforced. Targets were prompt-level only.
- **Agents.** Four reviewers at effort xhigh:
  - systems/storage: sonnet, about 62 tool calls
  - concurrency: opus, about 62
  - recovery: opus, about 67
  - HA+TC: sonnet, about 45
- **Targets.** Each target was about 60 calls, plus about 40 after the restart. Three reviewers slightly exceeded 60.
- **Restart.** The 20:20 host restart stopped all four mid-run. They were resumed from their transcripts and were not restarted.
- **Measured usage.** Unavailable per agent. The harness reported 191k–262k subagent tokens for each agent's final segment only.
- **Coordinator.** Coordinator usage was not measured.
