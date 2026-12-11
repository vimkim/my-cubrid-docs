# Recovery reviewer report: CUBRID/cubrid#8979 (head 23775ba7)

## Summary

I found no recovery defect introduced by this PR. All four assigned invariants and shared question SQ2 clear at source level, at evidence level 2–3. Nothing was executed: the coordinator's instruction after the 20:20 restart ruled out builds and runtime probes. As a result, restart undo and CLR redo on the forward slot have no execution evidence. That is listed below as an unproven fact with deferred probes. There are two informational observations (O1, O2). Neither blocks the PR.

## Pinned identity

- `git -C /home/vimkim/gh/cb/CBRD-28272 rev-parse HEAD` returned `23775ba7320f14ed19ed392706bca917ae04e34b`. I checked it at the start and again after the restart. The worktree is clean.
- Comparison: `7c02f03bcbb62165edde8970b5f4dce16ea41f6a..23775ba7`, from `engine.patch` and `git show <base>:<path>`.
- Evidence file: `/home/vimkim/.local/state/cubrid-review-flow/runs/pr-8979-23775ba7/reviewer-recovery/source-evidence.txt`. It holds 123 lines of quoted head and base source, written with exit 0.

## Paths inspected (head line numbers)

**`src/query/serial.c`**
- `serial_row_target` (~1688)
- `serial_update_serial_object` (1723–1851)
- `SERIAL_DDL_UNDO` and `static_assert` (2670–2697)
- `serial_row_write_begin` (2547)
- `serial_row_write_undo` (2744)
- `serial_rv_undo_ddl_update` (2997–3105)

**`src/storage/heap_file.c`**
- `heap_rv_undo_update`, `heap_rv_redo_update`, `heap_rv_undoredo_update` (24252–24330)
- `heap_get_record_data_when_all_ready` (8175)
- `heap_update_relocation` (30484–30887)
- `heap_update_relocation_serial_keep_value` (30894)
- `heap_update_home` (30926)
- `heap_update_physical` (31191)
- `heap_log_update_physical` (31267)
- `heap_update_logical` (31863)
- `check_supplemental_log` (3399)

**`src/transaction/`**
- `log_manager.c`:
  - log appends: `log_append_undo_crumbs_internal` 2474, `log_append_redo_crumbs` 2629, repl LSA capture 2398–2410 and 2729–2745, `log_can_skip_redo_logging` 4647
  - compensate: `log_append_compensate_internal` 3322
  - rollback: `log_rollback_record` 7734, `log_rollback` 8055
  - CDC: `cdc_get_recdes` 12052
- `log_recovery.c`: `log_rv_undo_record` ~300, `log_recovery_undo` 4886
- `log_recovery_redo.hpp`: 398–401
- `recovery.c`: 293–298 and 936–941
- `recovery.h`: 290, 311
- `log_applier.c`: `la_get_log_data` 4780 and 4948, `la_get_recdes` ~5770–5820, `apply_update` 6352–6365
- `flashback.c`: 476, 1048, 1112–1215

**Other**
- `src/storage/slotted_page.c` `spage_update` (2573–2635)
- `src/query/vacuum.c` `vacuum_rv_check_at_undo` (8142, 8176)
- `src/transaction/mvcc.c` 631–657
- `src/storage/oid.c` 108, 394
- `src/storage/heap_file.h` 290–293
- `src/storage/tde.h` 110–111

## Invariants and safety facts

### Item 1: NEXT VALUE and write-back, redo-only `RVHF_UPDATE` on the forward slot

- **The redo keeps the record type (F1).** Redo runs `heap_rv_redo_update` → `heap_rv_undoredo_update` → `heap_update_physical`. That function calls `spage_update_record_type` only when the old type differs from the new one (heap_file.c:31229–31233).
  - The logged type is `recdesc->type`, which `spage_get_record(COPY)` copies from the forward slot. For a relocated row that is `REC_NEWHOME` (heap_file.c:8201–8203).
  - `heap_record_replace_oos_oids` returns early under `HEAP_RECDES_DONT_CONSUME_RAW_BYTES` and leaves the type alone (heap_oos.cpp:639–643).
  - So the logged type equals the slot type, and redo changes nothing.
  - At runtime `spage_update` never changes the type (slotted_page.c:2570 note). Runtime and redo state therefore agree.
  - In the base engine, runtime kept the home slot as `REC_RELOCATION` with a full row, while redo set it to `REC_NEWHOME`. That divergence was the base defect, and it is now gone.
- **The page actually written is the page dirtied and the page logged (F2).**
  - `addr` is `LOG_DATA_ADDR(NULL, pgptr = row_pgptr, slotid)` (serial.c:1732). `row_pgptr` is `context->fwd_page_watcher.pgptr` for `REC_RELOCATION`.
  - `log_append_redo_crumbs` sets the LSA on `addr->pgptr` (log_manager.c:2720–2726).
  - `spage_update(addr.pgptr, slotid)` sets the dirty bit on that same page (slotted_page.c:2635).
  - The append happens before `spage_update` (serial.c:1790 before 1793), under the forward page's write latch. `heap_scancache_quick_start_modify_with_class_oid` sets `PGBUF_LATCH_WRITE`, and `heap_init_get_context` takes `latch_mode` from it (heap_file.c `heap_init_get_context` +37).
  - WAL holds: the page cannot be flushed before the log reaches its LSA. `vfid == NULL` is harmless because `log_can_skip_redo_logging` never reads `vfid` (4647–4670). This matches the base engine.
- **Durable states, NEXT VALUE:**
  - Crash before the redo record is durable: the forward slot holds the previous value, and the sysop never ended.
  - Crash after the redo record is durable but before the page is flushed: redo replays the full row into the forward slot as `REC_NEWHOME`, and the type is unchanged.
  - PR C3 executed this second case (kill -9 after NEXT VALUE → next value 4, checkdb 0).

### Item 2: the in-place forward branch for a `_db_serial` row

- **The logging matches `heap_update_home` (F3).**
  - The forward branch logs the undo-only record, then the redo-only record, both on `address(&hfid.vfid, forward page, forward slot)` (heap_file.c:30804–30811). `heap_update_physical` on the same page and slot follows (30846).
  - `heap_update_home`'s `REC_HOME` feature does exactly this (31091–31096).
  - `heap_log_update_physical` adds nothing else for the non-MVCC `RVHF_UPDATE` (31278–31296: no vacuum-status flag, no diff), so replacing it loses nothing.
- **Rollback writes the right type (F4).** Undo calls `serial_rv_undo_ddl_update` with `rcv->pgptr` set to the forward page, which is fixed because the vpid is real (`RCV_IS_LOGICAL_LOG` is false, recovery.h:311). With payload v2 it uses `type = undo.rec_type`, which is `REC_NEWHOME` (serial.c:3018–3023).
  - The CLR is `RVHF_UPDATE` with that type, logged on the forward page with `undo_nxlsa = reference_lsa` (3084–3091).
  - It is applied by `heap_rv_undo_update` → `heap_update_physical`, so the type stays `REC_NEWHOME`.
  - `vacuum_rv_check_at_undo`'s `assert (recdes.type == rec_type)` holds (vacuum.c:8176).
  - Without the new `rec_type`, the base rule (`REC_HOME`, base serial.c:2954) would have turned the forward slot into `REC_HOME` and broken the relocation chain. The v2 field is what makes this branch correct.
  - Fallback (rule 2 → rule 0): rule 0 restores the replaced row, which fits. Heap pages use `SAFEGUARD_RVSPACE` (heap_file.c:3442, 5637, 5830, 20117), so space a shrinking update freed stays reserved for its rollback.
- **Restart undo and restart redo (F5).**
  - Rollback and restart undo both skip `LOG_REDO_DATA` (log_manager.c:8331, log_recovery.c:5220).
  - `RVHF_SERIAL_DDL_UPDATE_UNDO` goes through the manual logical-compensate path (log_manager.c:7851, log_recovery.c:300, recovery.h:290).
  - CLR redo dispatches the undo function, `heap_rv_undo_update` (log_recovery_redo.hpp:398–401). It rewrites with `REC_NEWHOME` and is idempotent under the page LSA check.
  - In the `in_redo` path (a CLR that carries `RVHF_SERIAL_DDL_UPDATE_UNDO`, logged when rollback could not fix the page), rule 0 applies with the payload type, which is correct.
- **Durable states for the forward branch.** Records: U = undo-only, D = redo-only. Page states: R_old, R_new, R_merged.

  | Crash point | Durable before restart | Restart result |
  |---|---|---|
  | (a) U not durable | slot F holds R_old. A page flushed with LSA U would force U durable first, and the latch is held from U through `heap_update_physical`. | Nothing to do. R_old stays. |
  | (b) U durable, D not | F holds R_old | Loser undo sees the page row equal to the old row (memcmp, serial.c:3031), so rule 0 applies. A no-op CLR writes R_old as `REC_NEWHOME`. F = R_old, correct. |
  | (c) U and D durable, page not flushed | F holds R_old or R_new | Redo applies D (F = R_new). Undo uses rule 1 or 2 and writes the CLR. F = R_merged `REC_NEWHOME`, correct. |
  | (d) CLR durable, page not flushed | — | Redo applies D, then the CLR. Undo resumes from the CLR's `undo_nxlsa`, which is before U, so U is not undone twice. |
  | (e) Commit durable | — | No undo. D is replayed if the page is stale. |

- **Savepoints and partial rollback.** U and D are appended back to back by one thread with no possible savepoint, sysop boundary or error return between them; both appends return void. A savepoint LSA therefore cannot split them.
  - If `heap_update_physical` fails after D, the statement rollback applies U to a page that still holds R_old. That is the same as case (b), and correct.
  - Note: TC check 2 is a full `rollback`. The `savepoint` there only forces the client flush. `ROLLBACK TO SAVEPOINT` is not exercised (probe P3).
- **MVCC is not involved (F6).** `mvcc_is_mvcc_disabled_class` returns true for serial (mvcc.c:641–644), so `is_mvcc_op` is false (heap_file.h:290–291; always false in SA, 293). The branches that use `prev_version_lsa` or `heap_mvcc_log_home_no_change` (heap_file.c:30821–30835, 30853) cannot run for `_db_serial`. The fact that `logtb_find_current_tran_lsa` now points at a redo-only record never matters.

### Item 3: payload version 2

- **Layout (F7).** `char version` and four other `char` fields sit at bytes 0–4, `rec_type` at byte 5 (formerly padding), padding at 6–7, ten `int` fields at 8–47, and two `char[32]` arrays at 48–111. So `offsetof(repid) == 8` and `sizeof == 112` on any ABI with a 1-byte `char` and a 4-byte, 4-aligned `int`. That covers the supported 64-bit GCC/Clang and MSVC targets. The `static_assert` (serial.c:2696) encodes exactly this. I found no `#pragma pack` and did not compile, per the coordinator's instruction.
- **v1 compatibility.** Base `serial_row_write_undo` zeroes the header (`memset`, base serial.c:2721). In any case, head reads `rec_type` only when `version >= 2` (3019). v1 records decode as `REC_HOME`, which is correct because base logs this record only in `heap_update_home` (one site in base heap_file.c:30983).
- **Other readers of the payload.** None parse it.
  - Dump: `log_rv_dump_hexa` (recovery.c:936–941) prints hex and ignores the version.
  - TDE: classification only (tde.h:111).
  - The HA applier, CDC and flashback never read `RVHF_SERIAL_DDL_UPDATE_UNDO`. The undo append does not set `repl_update_lsa` (2474–2580), and supplemental logging is off for `_db_serial`.
- The payload first appeared in #8460 (CBRD-27744). No local release tag or branch contains it (`git tag/branch --contains` returned nothing), so v1 logs exist only on develop builds.

### Item 4: the other relocation branches

- **No logical undo outside the forward branch (F8).** `serial_row_write_begin` sets `write->undo = false` (serial.c:2551). `serial_row_write_undo` is called only in the `update_old_forward` branch (heap_file.c:30796) and, in `heap_update_logical`, only for `REC_HOME`.
- The relocation→home, →new forward and →bigone branches log physically: the home update through `heap_log_update_physical` (30736) and the forward delete through `heap_log_delete_physical` (30775). So no logical record is mismatched with a physical one.
- **What those branches cost.** Physical rollback restores the old link and the old forward image and drops values issued after the write. This is exactly the declared gap CBRD-28741 (PR body, line 56). Two more points:
  - Under the writer's own X lock, its own NEXT VALUE writes are redo-only inside the transaction (`own_sysop` false, serial.c:1753). A later move-type write in the same transaction followed by rollback falls in the same gap.
  - Nothing else follows from these branches: restart replay is physically consistent, because NEXT VALUE redo-only records and the mover's records interleave in page-LSA order.
- **Non-serial tables (behavior change).** The forward record is now read before the space checks and re-read when `page_was_unfixed`, and `fits_*` are recomputed. The physical undo image is still fresh in every branch, as it was in base, where the read came after the header fix. Recomputation happens only inside the block that fixed the header, so the branches that need the header still have it. No recovery impact.

## Cleared risks (source evidence, level 2–3)

- Redo changes the forward slot's type: cleared by F1.
- The forward page is not dirtied or not LSA-stamped: cleared by F2 (slotted_page.c:2635, log_manager.c:2720–2726).
- A crash between U and D corrupts the row: cleared by case (b) and serial.c:3031.
- Rollback or restart undo writes `REC_HOME` into the forward slot: cleared by F4 (v2 `rec_type`).
- A v1 log misdecodes: cleared by F7.
- The MVCC `prev_version` path points at a redo-only record: unreachable (F6).
- The other branches carry a logical undo: cleared by F8.

## Rejected hypotheses

- **H1, "HA loses the row image because the record is no longer undoredo."** Rejected. The redo-only append sets `repl_update_lsa` to D (log_manager.c:2729–2733). `la_get_log_data` handles `LOG_REDO_DATA` (log_applier.c:4948), and `apply_update` accepts `RVHF_UPDATE` with `REC_NEWHOME` (6352–6365). The image is the same as the redo half of the old undoredo. The `REC_HOME` precedent has shipped on develop since #8460.
- **H2, "CDC receives `supp_undo_lsa` pointing at a redo-only record."** Rejected for `_db_serial`. `check_supplemental_log` returns false for system classes (heap_file.c:3404–3412). Serial is in `oid_Cache` (oid.c:108; `oid_is_system_class` → `oid_is_cached_class_oid`). So `do_supplemental_log` is false and the `tail_lsa` copies at 30816–30820 never run for serial. For user tables `serial_write` is NULL and the path is the unchanged physical one.

## Candidate findings

None at defect level. Two observations:

**O1 (P4, informational): downgrade replay of a v2 payload by an older develop engine.**
- Failure: a release build of base (or any pre-PR develop build) that replays a v2 record whose `rec_type` is `REC_NEWHOME` ignores the field. It writes `REC_HOME` into the forward slot (base serial.c:2954; debug builds assert at 2953).
- Precondition: a database crashes under head with an uncommitted in-place ALTER on a relocated serial row, and is then restarted with an older develop binary.
- The payload exists only in develop, which is unreleased, so this is within normal develop log-compatibility expectations.
- Suggested action: optional. One clause in the PR's compatibility note.
- Evidence: level 2, source only.

**O2 (P3, coverage gap; makes F4/F5 "unproven" at execution level).**
- No executed test covers restart undo of a loser transaction, or CLR redo, for the forward-slot logical undo carrying a `REC_NEWHOME` payload.
- PR C7 and TC check 2 cover runtime rollback only. C3 covers redo-only NEXT VALUE. PR body line 50 says kill -9 was run only in the default configuration.
- The source argument (case table above) is complete, but its strongest evidence is level 3.
- The cheapest decisive checks are P1 and P2 below.

## Requested coordinator probes (deferred)

Setup for all: 4K-page database with relocated s29 and s30, as in the cbrd_28272 TC setup. Each probe ends with `cubrid checkdb -S` and the TC's relocated-slot count (expect 2).

- **P1: restart undo of a loser.**
  - Session A (`--no-auto-commit`): `alter serial s29 comment '<new 1000-char>'; savepoint sp1;` and keep it open.
  - Session B: `select s29.next_value` three times. These are sysop commits that flush the log.
  - Then kill -9 cub_server and restart.
  - Expect: s29's comment is the old one, the next value continues past B's values (rule 2), and checkdb is 0.
  - Failure looks like: `heap_fwd_record_get_oid` assert or checkdb errors (forward slot not `REC_NEWHOME`), or a duplicate value.
- **P2: CLR redo.** Use a debug build with fault injection `FI_TEST_SERIAL_DDL_UNDO_HOLD_AFTER_CLR` enabled.
  - A: `alter serial s29 comment '<new>'; savepoint sp1; rollback;` The server holds for 60 s after the CLR is flushed.
  - Kill -9 during the hold, then restart.
  - Expect: old comment, still relocated, checkdb 0.
- **P3: rollback to savepoint.**
  - Run `alter serial s29 comment 'X'; savepoint sp1; alter serial s29 comment 'Y'; rollback to savepoint sp1; commit;`
  - Expect: comment X, 2 relocated slots, checkdb 0.
- **P4 (optional): debug-build log dump.** Run `cubrid diagdb` with the log-dump option over P1's log and confirm that U and D show up as a `RVHF_SERIAL_DDL_UPDATE_UNDO` undo record followed by an `RVHF_UPDATE` redo record, both on the same forward vpid and slot.

## Shared question SQ2 (answered independently)

Every consumer handles the undo-only `RVHF_SERIAL_DDL_UPDATE_UNDO` followed by redo-only `RVHF_UPDATE` correctly.

| Consumer | Where | Verdict |
|---|---|---|
| Transaction rollback | `log_rollback` log_manager.c:8055; D skipped at 8331; U goes to `log_rollback_record` 7734 → manual compensate 7851 → `serial_rv_undo_ddl_update` with the forward page fixed | OK. The CLR uses the v2 `REC_NEWHOME` type (serial.c:3018–3023, 3084–3091). |
| Savepoint or statement rollback | Same function with `upto_lsa` | OK. No savepoint can fall between U and D. Not executed (P3). |
| Restart undo | `log_recovery_undo` log_recovery.c:4886; D skipped at 5220; U goes to `log_rv_undo_record` → manual compensate at 300 | OK. Crash cases (b) and (c) above. Not executed (P1). |
| Restart redo | D → `heap_rv_redo_update` heap_file.c:24289 → `heap_update_physical` (type unchanged); CLR → undo function per log_recovery_redo.hpp:398–401 → `heap_rv_undo_update` 24252; U is not redone | OK. Idempotent under the page LSA. `vacuum_rv_check_at_undo` assert at vacuum.c:8176 holds. Not executed (P2). |
| CDC supplemental log | `check_supplemental_log` heap_file.c:3399–3413; `cdc_get_recdes` log_manager.c:12052 | Not applicable to `_db_serial` (system class, `do_supplemental_log` false), so the `supp_undo_lsa`/`supp_redo_lsa = tail_lsa` lines (30816–30820) never run for it. For user tables the path is the unchanged physical one. |
| Flashback | flashback.c:476, 1048, 1112–1215 (reads `LOG_SUPPLEMENTAL_INFO` only) | Not applicable to `_db_serial`. |
| HA, master side | `repl_update_lsa` is set by the D append (log_manager.c:2729–2733); the U append sets no repl LSA | OK. The RVREPL target is D, with the same image as before. |
| HA log applier | `la_get_log_data` log_applier.c:4780 (`LOG_REDO_DATA` case 4948); `la_get_recdes` ~5770 (`REC_NEWHOME` does not take the relocation path at 5814); `apply_update` 6352–6365 | OK. On the slave, `LOG_CHECK_LOG_APPLIER` makes `serial_row_write_undo` return early (serial.c ~2757), so the slave logs physically. The HA reviewer owns end-to-end replication semantics. |
| Log copy (copylogdb) | Copies raw log pages without interpreting records | OK. |
| Log dump / diagdb | recovery.c:936–941 (`log_rv_dump_hexa`) | OK, version-agnostic. |

## Coverage and budget

- **Coverage:** complete at source level for items 1–4 and SQ2, at evidence level 2–3. Execution evidence (level 4–5) is blocked by the no-build, no-runtime constraint; see O2 and P1–P3.
- **Pre-existing versus introduced:** CBRD-28741 is pre-existing and declared. No new pre-existing defect was found.
- **Budget:** about 33 tool calls before the restart and about 34 after, about 67 in total (target was 60, then 40 after the resume). No agents spawned, nothing posted.
