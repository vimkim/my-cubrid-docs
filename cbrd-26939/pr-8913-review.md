# Code review: CUBRID/cubrid#8913 and TC CUBRID/cubrid-testcases-private-ex#5394

- **PR:** [CUBRID/cubrid#8913](https://github.com/CUBRID/cubrid/pull/8913), "[CBRD-26939] Read the OOS values of a DML from the log in cdc and flashback, not from the OOS file". Author `H2SU`.
- **Companion TC PR:** [CUBRID/cubrid-testcases-private-ex#5394](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5394), `tc/pr-8913`.
- **Issue:** [CBRD-26939](http://jira.cubrid.org/browse/CBRD-26939).
- **Reviewed snapshot:** `git diff 1232b013953eefdba0fafe2610ded23443a572a2 051b23b0b7f270b37dc97466ffb7625f06cc97f3`.
  - The base is the `develop` tip and also the merge base.
  - Head is `051b23b0b7f270b37dc97466ffb7625f06cc97f3`.
  - The patch has SHA-256 `ccf5294b1925921c8942b7b49162a0289457e0180ee6f80a5bebb4ee7e639d6c`.
  - The TC head is `78eceefccb23161f32daedca0e0324f4d63eaaba`.
  - Both heads were rechecked unchanged at the end of the review.
- **Review date:** 2026-12-08 (Asia/Seoul).
- **Reviewer:** cubrid-code-review run for `vimkim`. Five specialist agents covered systems, concurrency, storage/performance, recovery and HA/CDC compatibility. One more agent checked the TC rulebook. The coordinator ran the build, the TC and the runtime probes.

## Result

**Verdict: `changes-required` (low priority).** There is one confirmed defect, R1 (P3).
- **R1.** The new archive-keep guarantee for CDC does not hold when a client reconnects and resumes from the start of the bundle it was last given. That start is a position the server itself accepts again: the `LOG_EXTRACT_LSA_PREVIOUS` re-request.
- The core change is sound. CDC and flashback read OOS values from the log through the new `LOG_SUPPLEMENT_OOS_REF/COPY` records, and the new records are inert for recovery and HA.
- Runtime checks at the PR head passed: the PR's own TC, plus a multi-chunk, incompressible, savepoint-rollback scenario that the TC does not reach.

**Follow-up review required: yes.**
- Fix R1, and preferably U1, which is the same mechanism after a server restart. Then do a delta review of `cdc_set_extraction_lsa` / `cdc_update_arv_num_to_keep`.
- Alternatively, the author and reviewers record R1/U1 as an accepted follow-up issue. They narrow the PR's guarantee but are not a regression against `develop`: there the same rows fail with `-1398`.
- The unverified risks U2–U6 are optional evidence and do not block merge.

## What the PR changes

| Area | Change | Files |
|---|---|---|
| Write path | Before each DML supplemental record, logs one `LOG_SUPPLEMENT_OOS_REF` (head OID, identity stamp, LSA of the head chunk's `RVOOS_INSERT`) for values this DML inserted. It also logs `LOG_SUPPLEMENT_OOS_COPY` pieces (one page or less, TDE-aware) for every other OOS value of the row images: the old value, a reused stub, a deleted value. Old stubs are captured at the entry of each UPDATE/DELETE physical path. | `heap_file.c`, `heap_oos.cpp`, `oos_file.cpp`, `locator_sr.c`, `log_manager.c` (`log_append_supplemental_oos_copy`), `log_record.hpp`, `thread_entry.hpp` |
| Read path | `cdc_make_dml_loginfo` walks `prev_tranlsa` back from the DML record and collects the REF/COPY group. It rebuilds the row with stubs replaced (`heap_oos_expand_record_with`) and reads REF values by following the chain's `RVOOS_INSERT` redo images. It falls back to the OOS file (with an identity-stamp check) only when the log is gone. Otherwise it returns new error `-1433 ER_CDC_OOS_VALUE_NOT_IN_LOG`, and the producer retries after 1 s. | `log_manager.c`, `flashback.c`, `error_code.h`, `cubrid.msg` |
| Archive retention | Keeps per-transaction "first log since the last DML/DDL supplemental record" (`dml_pending_lsa`). Each loginfo entry carries `keep_lsa`. The last handed-out end and its keep (`resume_lsa`/`resume_keep_lsa`) drive `cdc_update_arv_num_to_keep`. On resume the producer rebuilds the pending map from `keep_lsa`. After a restart it rebuilds from the first record of the archive named in the log header. | `log_manager.c`, `log_impl.h`, `network_interface_sr.cpp` |

## Confirmed finding

### R1 (P3): a CDC client that reconnects and resumes from its last bundle's start loses the archive keep and the pending rebuild

**Where (head `051b23b0b7`):**
- [`log_manager.c:15563`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/transaction/log_manager.c#L15563): `cdc_update_arv_num_to_keep` widens the keep only when `bundle_start == resume_lsa`.
- [`log_manager.c:17140`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/transaction/log_manager.c#L17140): `cdc_set_extraction_lsa` schedules the pending rebuild only when `lsa == resume_lsa`.
- [`log_manager.c:17644`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/transaction/log_manager.c#L17644): `cdc_make_loginfo` moves `resume_lsa` to the bundle end as soon as the bundle is built.
- [`network_interface_sr.cpp:13364`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/communication/network_interface_sr.cpp#L13364): a reconnect (session takeover) clears `consumer.next_lsa` but keeps `resume_*`.
- [`network_interface_sr.cpp:13551`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/communication/network_interface_sr.cpp#L13551) and [`:13577`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/communication/network_interface_sr.cpp#L13577): the server explicitly supports a client asking for its last bundle again "due to a problem like shutdown".

**Mechanism:**
1. The server hands bundle `[S, E)` to a client and sets `resume_lsa = E`.
2. The client dies before storing `E`. With at-least-once processing it stores the position only after it handles a bundle. It reconnects and asks for `S` again.
3. `S != resume_lsa`, so `cdc_set_extraction_lsa` sets `pending_rebuild_from_lsa = NULL`.
4. `cdc_update_arv_num_to_keep(S)` keeps `S` itself and writes `cdc_Gl.arv_keep_lsa = S` ([`:15620`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/transaction/log_manager.c#L15620)). Archive removal then narrows the header from that value.
5. The producer restarts at `S` with an empty `dml_pending_lsa`. Every later entry's `keep_lsa` ignores logs of transactions still in progress at `S`.

The PR description (section 3) states the intended guarantee: "클라이언트가 새 연결로 이어받아 producer가 다시 시작하면, `keep_lsa`부터 이어받을 위치까지 로그 헤더를 다시 읽어 위 목록을 되살립니다". It holds for `E` but not for `S`.

**Runtime replay (coordinator, PR head debug build):**
- **Setup.** Database `probe8913` with `supplemental_log=1` and `cdc_logging_debug=1`. Transaction T inserts into `ti(k int primary key, v varchar(60000) storage force_outline, n int)` and stays open, so it has a pending log at `(184|10272)`. Autocommit inserts go to another table.
- **Driver.** A `cubrid_log` client calls `find_lsa`, then extracts four bundles and exits without `cubrid_log_finalize` (a client crash). A second process reconnects and extracts from a given LSA, then exits the same way.
- **Live session:** bundles starting at `(185|2768)` and `(185|6896)` log `the bundle starting at (184|10272) keeps archive 0`. T's pending log is kept.
- **Control** (reconnect, resume from the last handed-out end `185|11024`):
  ```
  scdc_get_loginfo_metadata : request from client contains start_lsa (185|11024)
  cdc_update_arv_num_to_keep : the bundle starting at (184|10272) keeps archive 0
  cdc_rebuild_pending_dml_logs : 1 transactions have logs pending at (185 | 11024) from (184 | 10272)
  ```
- **Experiment** (reconnect again and resume from `185|11024`, which is now the start of the last bundle; `resume_lsa` had moved to `186|12032`):
  ```
  scdc_get_loginfo_metadata : request from client contains start_lsa (185|11024)
  cdc_update_arv_num_to_keep : the bundle starting at (185|11024) keeps archive 0
  ```
  T is still open, but the keep moves past its pending log and no rebuild runs.

**Impact.**
- The demonstrated part is the lost keep and the lost pending set. The end-to-end failure is a source argument (evidence level 3) that two reviewers made independently.
- The end-to-end failure needs three things:
  - the resume point falls inside one DML's window (its `RVOOS_INSERT` chunks or heap record before `S`, its supplemental record after `S`);
  - the archive holding that window is removed before the producer reaches the DML (more than `log_max_archives` archives behind a lagging client);
  - vacuum or a rollback has reclaimed the chain.
- The REF read and then the OOS-file fallback both fail. The producer returns `-1433` and retries every second forever, which is the same stall the PR fixes for the ordinary case.
- Before the PR the same row already failed (`-1398`), so this is a gap in the new guarantee, not a regression.

**Fix direction (either):**
- Also accept the previous bundle start. Remember the pair (`consumer.start_lsa`, its keep), which equals `cdc_Gl.arv_keep_lsa` from the last request. Use it in both `cdc_update_arv_num_to_keep` and `cdc_set_extraction_lsa`.
- Or, when `resumes == true` and `lsa != resume_lsa`, fall back to the header-archive rebuild already used after a restart.

## Unverified risks

None of these was replayed. Each lists its owner and the next decisive check.

| ID | Priority | Risk | Evidence | Next check |
|---|---|---|---|---|
| U1 | P3 | **Restart resume when the header names `nxarv_num`.** A client that kept up leaves `LOG_HDR_CDC_ARV_NUM` equal to `nxarv_num` (the archive not created yet). After a restart, [`cdc_first_lsa_of_archive`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/transaction/log_manager.c#L17057) finds no volume and fails. [`cdc_set_extraction_lsa`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/transaction/log_manager.c#L17127) then neither keeps older log nor rebuilds the pending map: the same gap as R1. Fix direction: use the first record at or after `log_Gl.hdr.nxarv_pageid` as `kept_from`. | Level 3. Concurrency and recovery reviewers found it independently. | Keep a CDC session in the active log while T is in progress, `kill -9` the server, restart, resume from the stored LSA. At head, no `cdc_rebuild_pending_dml_logs` line appears. |
| U2 | P3 | **OOS expansion runs before the schema-changed check.** [`cdc_make_dml_loginfo`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/transaction/log_manager.c#L14376) expands stubs before [`cdc_check_if_schema_changed`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/transaction/log_manager.c#L14391). The expansion itself does not depend on the schema, but a row whose value is gone from both the log and the OOS file now fails with `-1433` and the producer retries forever. Before, `develop` emitted an error loginfo for a schema-changed row and moved on. Flashback then reports `-1433` (no client message) instead of `ER_FLASHBACK_SCHEMA_CHANGED`. Fix direction: do the schema check first, or expand after it. | Level 3 (coordinator read of the call order). | Insert an OOS row, `ALTER TABLE ... ADD COLUMN`, delete it, vacuum, then make the log unavailable (remove the archive or force `ER_CDC_OOS_VALUE_NOT_IN_LOG` in gdb). Compare with `develop`. |
| U3 | P3 (perf) | **COPY work under the heap page latch, and log volume.** For UPDATE/DELETE, [`heap_oos_append_supplemental_values`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/storage/heap_oos.cpp#L1350) runs from [`heap_update_logical`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/storage/heap_file.c#L32060) / [`heap_delete_logical`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/storage/heap_file.c#L31763) while the home page (and forward page) are still latched. Under those latches it reads every untouched OOS value in full (`oos_get_length`, a whole-value `oos_read`), LZ4-compresses it and appends it. The latch order heap → OOS matches vacuum, so no deadlock was found. With `supplemental_log=1` the model cost is high: an UPDATE of an `int` column on a row with a 40 KB OOS value now logs about 40 KB more, and non-bulk loaddb logs each value twice (`RVOOS_INSERT` + COPY). With `supplemental_log=0` there is no extra cost. Fix direction (optional): capture stubs under the latch, read and log after `heap_unfix_watchers`. | Level 2–3, model only, not measured. | Two sessions on one heap page with cold OOS pages: compare latch waits and log growth with `supplemental_log` 0 and 1. |
| U4 | P4 | **A failed pending rebuild pins archives.** [`cdc_loginfo_producer_execute`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/transaction/log_manager.c#L11961) only logs a `cdc_rebuild_pending_dml_logs` error. Entries already added for transactions whose end lies in the unread part are never erased, so every later `keep_lsa` stays behind them until the next reset. Fix direction: on error, clear `dml_pending_lsa` and fall back. | Level 3 | gdb fault injection in `cursor.read_record_header` during the rebuild. |
| U5 | P4 | **Stale per-thread capture.** `supp_oos_old_refs` / `supp_oos_old_owner` (`thread_entry.hpp`) are reset only by the next capture or append. An UPDATE/DELETE that fails between capture and append leaves them on the pooled thread. `css_set_thread_info` clears `oos_oids` but not these. A later same-OID DML on a non-capturing path (`REC_ASSIGN_ADDRESS`) could add a COPY of a reclaimed chain and fail. The owner OID and identity stamp prevent wrong bytes. Fix direction: reset them per request next to `oos_oids.clear()`. | Level 2–3, four reviewers | Unit-level. |
| U6 | P4 (latent) | **BIGONE insert passes the forwarding record.** For `REC_BIGONE`, [`heap_insert_logical`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/storage/heap_file.c#L31546) passes `context->recdes_p` (the 8-byte map record) to the append. `OR_RECORD_HAS_OOS` misreads about half of overflow page IDs as OOS-bearing (a probe on the production macro showed 2048 of 4096). It is unreachable from SQL today, because user rows that need BIGONE are rejected with `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE`. Fix direction: skip the append for `REC_BIGONE`. | Level 4 for the macro, level 3 for the path | Heap-level unit test. |

Minor items (non-blocking):
- Flashback reads and LZ4-decompresses every REF/COPY record (`cdc_get_undo_record`) and then discards it in `default: break`. This happens twice, in the summary and in loginfo. An early skip by `rec_type` would avoid it.
- Only `-1433` and OOM sleep before a retry. Other persistent errors from the new read path (unzip failure, `ER_HEAP_OOS_CORRUPTED_RECORD`, page read errors) hot-spin. The behavior for other errors is unchanged from `develop`.
- `cdc_log_cursor` sends every page below `nxarv_pageid` to the archive file. Every failed archive fetch sets a FATAL-severity error with a call stack and marks the archive unavailable. This is noisy when archives are gone.
- The comment at [`log_manager.c:17125`](https://github.com/CUBRID/cubrid/blob/051b23b0b7f270b37dc97466ffb7625f06cc97f3/src/transaction/log_manager.c#L17125) says a position found by time "has none before it to protect". A DML just after such a position can still REF an `RVOOS_INSERT` logged before it. The PR description accepts this narrow window; the comment should say so.
- Complexity grew in `cdc_log_extract` (CCN 57 → 62) and in the new functions `cdc_collect_supplemental_oos_values` (22), `cdc_read_oos_value_from_log` (21) and `heap_oos_append_supplemental_values` (23), per `cubrid-static-check`.

## Safety facts outside the diff

| Effect | Fact that makes it safe | Evidence |
|---|---|---|
| New supplemental types in recovery | `LOG_SUPPLEMENTAL_INFO` is skipped by analysis, redo, restart undo and both rollback walks. `LOG_SUPPLEMENT_LARGER_REC_TYPE` only initializes a local and is not persisted. Existing values 0–8 are unchanged, and the new ones are 9 and 10. | Level 3 (recovery, HA reviewers) |
| HA | The applier ignores supplemental records (`default: break`), and its OOS reassembly looks only for UNDOREDO/REDO. `oos_published_ref.log_lsa` is not read by replication items. copylogdb copies pages. The only HA effect is the extra log volume shipped when `supplemental_log>0`. | Level 2–3 |
| REF points at the right chunk | Chains are written tail-first. `log_lsa_out` is taken from `tdes->tail_lsa` right after the head chunk's `oos_log_insert_physical`, and the same thread logs nothing in between (sysop records also update `tail_lsa`). No-logging gives `NULL_LSA`, so COPY is used. | Level 3 |
| Collector boundary | REF/COPY records are appended contiguously just before the DML record. The walk stops at the first record that is not REF/COPY, so it cannot take a previous DML's group. Records of a crashed or rolled-back statement are separated from the next DML by its heap record. | Level 3 (CDC, recovery, storage reviewers) |
| Savepoint rollback, slot reuse | CLRs are `LOG_COMPENSATE` and are skipped. The backward search returns the latest `RVOOS_INSERT` at a slot, and the identity stamp rejects older chains. The OOS-file fallback is also stamp-checked. | Level 3, plus the runtime check below |
| Concurrent producer and flashback | `cdc_log_cursor` has a per-instance buffer, `cdc_read_log_data` allocates per call, and the expansion has no statics. `dml_pending_lsa` is touched only by the producer. `pending_rebuild_*` is guarded by `producer.lock` and written while the producer is paused. | Level 2–3 |
| Exceptions | Collect, fetch and expand all run inside the `try` of `cdc_expand_oos_record`. `cdc_read_log_data` frees its unzip buffer on rethrow. The writer paths catch `bad_alloc`. This matches the earlier fixed threads. | Level 2–3; zip round-trip probe passed (incompressible and 16416-byte inputs) |
| `supplemental_log=0` | Every capture and append is guarded by `do_supplemental_log`, so there is no extra log and no extra OOS read. | Level 2 |

## Checks run

| Check | Command / identity | Result |
|---|---|---|
| Build | `just configure-build`, preset `debug_gcc`, head `051b23b0b7` | Server, SA and CS libraries and utilities built. **Two OOS unit tests do not compile:** `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp` call `heap_alloc_new_pages` with 5 arguments, but the function takes 6. The same lines exist at base `1232b0139` and the PR does not touch them, so this is **pre-existing on `develop`**. Installed with `cmake --build -k 0` + `cmake --install`. |
| Static | `cubrid-static-check 1232b0139 051b23b0b7` | cppcheck 0 new, clang-tidy bugprone 0 new, duplicates 0 new. Seven complexity flags (minor items above). |
| PR TC | Native testkit, contained (`TESTKIT_NATIVE=shell`), selection `shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_26939` at TC head `78eceefcc`, engine `051b23b0b7` | `total=1 success=1 fail=0`, testkit verify passed. All six checks OK, about 36 s. |
| Multi-chunk OOS, savepoint rollback, vacuum (coordinator) | Table `tm(k int primary key, v varchar(60000) storage force_outline, n int)`, `supplemental_log=1`. One transaction: INSERT random 40000-char A; UPDATE v=B; UPDATE n; SAVEPOINT; UPDATE v=C; ROLLBACK TO SAVEPOINT; DELETE; COMMIT. | Before vacuum, `Oos_num_recs=6` (multi-chunk chains). After vacuum it is 0. CDC (`all_in_cond=1`) gives identical output before and after reclaim, and every old and new image hash matches the generated values (A `fb0b0eaa`, B `dd5af235`, C `4826703a`). Flashback output is byte-identical before and after with exit 0. The server error log has no `-1398` or `-1433`. |
| R1 replay | See R1 | Mechanism reproduced. |
| CI at head | `gh pr checks 8913` | At report time: build debug/release pass, test_medium pass, test_shell/test_sql/test_sql_by_cci pending. `Check TC PRs` fails because the TC PRs are open, which is expected until the final merge handoff. |

## Coverage

| Area | Owner (model) | Result |
|---|---|---|
| Log parsing, value reassembly, exceptions, error catalogs (`log_manager.c` read path, `heap_oos.cpp` expansion, `error_code.h`, `cubrid.msg`) | systems (Sonnet) | Complete at source level. Zip probe passed. No defect. |
| CDC global state, per-thread state, flashback concurrency | concurrency (Opus) | Complete. R1 and U1 found; U5 low. |
| Write-path capture placement, REF/COPY choice, `RVOOS_INSERT` LSA, performance (`heap_file.c`, `heap_oos.cpp`, `oos_file.cpp`, `locator_sr.c`) | storage (Sonnet) | Enumeration complete (19 paths). U3 and U6 found. Performance not measured. |
| Archive retention, reading `RVOOS_INSERT` after rollback/sysop, recovery compatibility | recovery (Opus) | Complete. R1, U1 and U4 found. |
| Supplemental readers, enum, HA, flashback, producer errors | HA/CDC (Sonnet) | Complete; 20 readers listed. U2 found. |
| TC #5394 rulebook | separate agent (Sonnet) plus coordinator run | See the TC section. |
| Shared question Q1 (every stub has a matching REF/COPY) | storage and HA/CDC (both Sonnet) | Both answered yes for INSERT, UPDATE (reused stub), DELETE, trigger DML, multi-insert, savepoint rollback and update-after-insert. Model diversity for this pair was reduced (same model). |
| Shared question Q2 (archive kept until read) | concurrency and recovery (both Opus) | Both independently found that it holds for the live session and for resume from the last end, and that it breaks for resume from the previous start (R1) and for a restart with the header at `nxarv_num` (U1). |

Not covered: an end-to-end run of R1 through the archive-removal and reclaim stall, U1/U2 runtime, the performance measurement, SA_MODE runtime, the release build, and HA runtime.

## Pre-existing issues seen during the review (not caused by this PR)

- `unit_tests/oos/test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` fail to compile on `develop` `1232b0139` because of the `heap_alloc_new_pages` signature. CI does not build them.
- `log_startof_nxrec` (`log_recovery.c:6213`) adds a supplemental record's raw `length` without stripping the zip flag. This PR makes zipped supplemental records much more common (every COPY piece of 255 bytes or more). Effect: a false "guess next address" in `diagdb`; restart analysis reaches it only with a corrupted tail.
- CDC and flashback emit a DML that was rolled back to a savepoint. This was observed on a plain table without OOS at the PR head, so it is unrelated to OOS.
- Untriaged: the first `cubrid_log` session after a takeover by a client with `all_in_cond=1` produced entries with only the PK in the condition columns. A later session produced all columns. The probe did not isolate this further.

## TC PR CUBRID/cubrid-testcases-private-ex#5394 (head `78eceefcc`)

**Verdict:** the TC is useful and passes against the engine head. It brackets the bug path well: `Oos_num_recs` 2 → 2 → 0 proves that the baselines were taken before reclaim and that reclaim happened. Its comparison of flashback and CDC before and after reclaim is the right oracle. There are no blocking defects. There are coverage gaps and small rulebook deviations.

| ID | Item | Where |
|---|---|---|
| T1 | **Only single-chunk values.** `enable_string_compression=yes` together with `repeat()` compresses each 40000-character value into one OOS record. That is why check 1 expects `Oos_num_recs = 2`. The multi-chunk read (`next_chunk_oid` following in `cdc_read_oos_value_from_log`) and multi-piece COPY are never exercised. Uniform bytes also make the length/FNV oracle blind to chunk order. The coordinator's random-value run (6 records) shows the path works, so adding an incompressible value is cheap. | `cbrd_26939.sh:18`, `:42`, `:90` |
| T2 | **Claimed scenarios not covered:** ROLLBACK and ROLLBACK TO SAVEPOINT (an explicit PR test row), JSON, loaddb multi-insert (COPY), TDE, and server restart / resume from a stored LSA. The archive-retention code is not reached at all, because `log_max_archives=2147483647` and both extractions start from `find_lsa`. The PR body does not say why they are left out. The shell rulebook (test-perspectives) asks for that. | `:91`, PR body |
| T3 | The abort path ends with `exit 0`. The writing rules say an abort path ends with `write_nok`, cleanup, `finish`, `exit 1`. CTP judges by `.result` only, so the effect is cosmetic. | `:57` |
| T4 | The vacuum wait is bounded by 60 rounds, not by time, and does not use `wait_until`. A slow vacuum gives a false NOK "2 -> 2". | `:194` |
| T5 | Minor rulebook items: a blank line before the description block, an unquoted heredoc with no variables, command substitutions inside `[ ]`, `sleep 1` at `:137` without a reason, and `-gt 0` at `:172` without a reason. The title is still "Draft: TC changes for PR ...", which must be renamed before merge. Only a debug-build run is reported, and the rulebook asks for release and debug. | various |

## Budget

- **Mode:** bounded (no absolute budget from the user), pstack budget "large (xhigh)". No hard cap was enforced.
- **Agents:** 6. Five reviewers had a target of 60–90 minutes each, all stopped at about 50–60 minutes. The TC-rulebook agent took about 8 minutes.
- **Usage:** about 0.9M subagent tokens as reported by the harness, plus coordinator usage that was not measured.
- **Retries:** none.

## Artifacts

The local run directory is `~/.local/state/cubrid-code-review/runs/cubrid-8913-051b23b0/`. It holds the manifest, coverage, reviewer reports and evidence, static check, TC run (`~/tk/pr8913-tc5394-1`) and probe logs. These files are not published.
