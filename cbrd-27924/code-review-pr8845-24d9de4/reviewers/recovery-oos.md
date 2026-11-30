## Recovery + OOS reviewer report: PR #8845 (CBRD-27924), attempt 2 (delta `e6cea5272c..24d9de4fde`)

**Verdict:** I found no defect caused by this change in the new per-row system operation. All seven assigned invariants hold.
- On the error path, the row, its OOS chains and its index entries return to their pre-row state.
- No postpone logged inside an aborted system operation runs, either at commit or during restart postpone.
- Four crash points restart to a consistent state.

The coverage limit: my fault injection fails a row only after every callee has returned. It does not drive a callee's own error exit (see U-1).

### Pinned identity
- `git -C ~/gh/cb/CBRD-27924 rev-parse HEAD` = `24d9de4fde4b58e5eb0412c5f9eea17adae2940a`. Every probe output also records this value.
- Base is `7bfcaf7c8c`. Previous reviewed head is `e6cea5272c`.
- Binaries: the private install `scratchpad/inst-24d9de4`, a debug_gcc build of the pinned head, used through `coordinator/env.sh`.
  - `CUBRID_DATABASES=.../scratchpad/rv-recovery/dbs`, `CUBRID_TMP=/run/user/1000/rv8845/rec`.
  - SA mode only. No server or `cub_master` was started.
  - Every `rvrec*` database was deleted; `databases.txt` is empty and no `rvrec` process is left.

### Paths inspected
- **Changed code:** `src/storage/compactdb_sr.c:504-632` (new system operation at 600-616) and `src/executables/compactdb.c:366-470`.
- **Locator:** `src/transaction/locator_sr.c`
  - `locator_attribute_info_force` 9858-10078
  - `locator_update_force` 7376-8112
  - other callers that reset the OOS insert state: 8850-8866, 9645-9660
- **Log manager:** `src/transaction/log_manager.c`
  - system operation functions: `log_sysop_start` 3820, `log_sysop_end_final` 3988, commit 4046-4135, `log_sysop_abort` 4259-4314, `log_sysop_abort_and_defer_wake` 4322, `log_sysop_attach_to_outer` 4343-4383
  - `log_append_postpone` 3030-3064
  - `log_rollback` 7993-8336 (the `LOG_SYSOP_END` case at 8208; the postpone-cache reset at 8334)
  - postpone path: `log_get_next_nested_top` 8353, the commit postpone call 8488-8507, `log_do_postpone` 8567-8800
- **Postpone cache:** `src/transaction/log_postpone_cache.cpp:46-236`
- **Restart:** `src/transaction/log_recovery.c`, analysis of `LOG_SYSOP_END` (1643-1672) and `log_recovery_finish_postpone` (4581-4634)
- **Heap:** `src/storage/heap_file.c`
  - nested system operations: 3196-3279, 14535-14632
  - `heap_update_relocation` 26081-26420 (PE-2 code at 26157-26167)
  - `heap_attrinfo_prepare_record` layout code 15536-15640
- **OOS:** `src/storage/heap_oos.cpp` (180-320, 886-905, 975-1140) and `src/storage/oos_file.cpp` (system operations at 1170-1231, 1670-1685, 3155-3169; `oos_rv_reclaim_on_postpone` 4113-4190)
- **Other:** `src/transaction/lock_manager.c:8398-8410`, `src/loaddb/load_server_loader.cpp:1022-1066`, `src/loaddb/load_object.c:95-110, 880-895`

### Probes (scripts and raw output are in `~/.local/state/cubrid-code-review/runs/pr-8845-24d9de4fde-a2/reviewer-recovery-oos/evidence/`)
Every probe is a gdb batch run on `cubrid compactdb -S -v <db> dba.t` with `follow-fork-mode child`. It injects `er_set(ER_INTERRUPTED)` and sets `error_code = ER_INTERRUPTED` at `locator_sr.c:8004`, just after `locator_update_index` returns. At that point the row's OOS insert, heap update, `RVOOS_RECLAIM_POSTPONE` and index changes are already logged.

| Probe | Schema / condition | Exit | Key output |
|---|---|---|---|
| `probe-inject.sh` → `probe-inject-hit5.txt` | 5 rows. Row 5 references a deleted object, so its key on index `i_t_rf` changes: the aborted operation holds B-tree writes. Inject at row 5. | 0 | Row 5 aborted. `checkdb` exits 0 twice. The index query finds 1 NULL row. Run 2 rewrites row 5. |
| `probe-inject-hit3.txt` / `hit0.txt` | Same schema, inject at row 3 / control | 0 | Run 1: "Only 4 out of 5", `oid: 0\|4801\|3, Has been interrupted.` Rows 4 and 5 are still rewritten after the abort. Control: 5/5. |
| `probe-trace.sh` → `probe-trace.txt` | Shows that `repeat()` values are compressed and never go out of row | 0 | No `oos_insert_many` call. This motivated the random-value schema below. |
| `probe-oos.sh` → `probe-oos-row3-none.txt` (**decisive**) | Random base64 values (incompressible): v (3500 chars, inline), w (6000 chars, OOS). `ALTER DROP w`, then `ADD z` with a 1000-char default. Each rewrite inserts an OOS chain for v and logs a reclaim postpone for w's chain. Inject at row 3. | 0 | See the trace below. |
| `probe-oos-row3-kill{a,b,c}.txt`, `probe-oos2-row3-killd.txt` | Same, plus `logpb_force_flush_pages` then SIGKILL at points a–d | 0 | See invariant 5. |
| `unflushed/*.txt` | Kills without a log flush first | 0 | Every case restarts as a full rollback and stays consistent. |

**Raw trace from `probe-oos-row3-none.txt` (run 1):**
```
ROW_END error_code=0   tdes: ... posp_nxlsa=166|9488 ppcache_cursor=1            <- row 1 attached; posp_nxlsa set
ROW 3 ... tdes: topops.last=0 tail=167|10000 ... posp_nxlsa=166|9488 ppcache_cursor=3
INJECTED ER_INTERRUPTED after index update
ROW_END error_code=-4  tdes: topops.last=-1 tail=167|13840 tail_topresult=167|13840 posp_nxlsa=166|9488 ppcache_cursor=0
LOG_COMMIT ... PPCACHE do_postpone start=166|9488 cursor=2
LOG_DO_POSTPONE start=166|9488 state=4
  oos_delete ref=0|4930|0 outcome=1 / 0|4930|1 outcome=1 / 0|4931|1 outcome=1 / 0|4932|0 outcome=1
RUN1 ROWS_SEEN=5 RECLAIM_RUNS=4 SKIPS=0
-- compactdb #2:  oos_delete ref=0|4931|0 outcome=1 (RECLAIMED)  ... RUN2 RECLAIM_RUNS=3 SKIPS=0
```
- Run 1 reclaims four chains, one each for rows 1, 2, 4 and 5. Row 3's old w chain, `4931|0`, is not touched.
- In run 2, deleting `4931|0` returns outcome 1 (`OOS_DELETE_RECLAIMED`) with no skip diagnostic, so that chain was still intact.
- Every select prints the same five `(id, length, md5(v), rf is null, length(z), md5(z))` lines before and after both runs (each distinct line appears 3 times). `checkdb -S` exits 0 after each run.

### Invariants

**1. Abort leaves no trace: holds (level 5 for heap, OOS and B-tree; the new chain is not leaked: level 3).**
- `log_sysop_abort` calls `log_rollback` up to the system operation's last-parent LSA (log_manager.c:4290).
- That rollback undoes `RVOOS_INSERT`, `RVHF_UPDATE` and the B-tree logical undos (8208-8270).
- Nested system operations that committed, such as page or OOS-file allocation, are skipped and stay permanent. That is consistent: the heap header's `oos_vfid` and the file are changed in the same committed operation (heap_file.c:14580-14607).
- Executed evidence:
  - OOS probe: row 3's v and z values are unchanged and its old w chain is intact.
  - `probe-inject-hit5`: B-tree writes inside the aborted operation; the index stays consistent and `checkdb` passes.
- No-leak of the new chain from the failed row rests on `RVOOS_INSERT` undo; no orphan count was measured (U-2). Indirect sign: `tail` grew 10000→13840 during the abort, which is the compensation records being written.

**2. Postpones inside an aborted system operation never run: holds (level 5).** Exactly how the forward scan skips them:
- (a) `log_rollback` always ends with `tdes->m_log_postpone_cache.reset ()` (log_manager.c:8334). The only early returns are an empty log and fatal errors.
  - At commit the cache therefore misses `posp_nxlsa`: "PPCACHE … cursor=2" does not contain 166|9488.
  - The commit then falls back to `log_do_postpone`.
  - This reset is load-bearing. Without it, `log_postpone_cache::do_postpone` (log_postpone_cache.cpp:207-223) would run every cached entry from the start index, including the aborted row's entry.
- (b) `log_sysop_abort` appends a `LOG_SYSOP_END_ABORT` record whose `prv_topresult_lsa` links to the previous one and updates `tail_topresult_lsa` (4302-4306).
  - `log_get_next_nested_top` (8353) collects every outermost `LOG_SYSOP_END` range, ABORT ranges included, as `[lastparent_lsa, sysop_end_lsa]`.
  - `log_do_postpone` scans up to `start_lsa` and resumes at `end_lsa` (8605-8625).
  - An attached operation writes no `SYSOP_END`, so its postpones stay inside the scanned ranges.
- The restart postpone uses the same path:
  - analysis restores `tail_topresult_lsa` from each `LOG_SYSOP_END` (log_recovery.c:1669);
  - `log_recovery_finish_postpone` then calls `log_do_postpone` (4614-4617).
- Executed evidence: the commit trace above, and the restart trace in kill-d.

**3. Attach transfers postpones: holds (level 5).**
- With `topops.last == 0` and an active SA transaction, `log_sysop_attach_to_outer` copies the operation's `posp_lsa` to `tdes->posp_nxlsa` only when `posp_nxlsa` is NULL (4373-4378).
- Observed: `posp_nxlsa` went from -1|-1 to 166|9488 after row 1.
- The postpones of rows 2, 4 and 5 still ran because the forward scan covers everything after `posp_nxlsa`.

**4. System operation stack balance: holds on every exercised path (level 4). Callee error exits are covered by source only (level 2–3).**
- Observed `topops.last` = 0 inside the operation and -1 at row end for every row, failed rows included.
- Nested operations reachable from the update path pair start with commit or abort on every exit:
  - heap_file.c 3196-3279 (`heap_vpid_alloc`) and 14580-14607 (`heap_oos_find_vfid_internal`);
  - oos_file.cpp 1170-1231 (OOS file creation), 3155-3169 (page allocation), 1670-1685 (page reclaim).
- `locator_attribute_info_force` and `locator_update_force` open no system operation themselves. Their early returns happen before any write.
- B-tree internals were not audited exhaustively (U-1). The same contract is already relied on by the per-row operation in `load_server_loader.cpp:1022-1042` and by `xlocator_force` in server mode.

**5. Crash restart: holds at four points (level 5).** Before each kill the log was flushed, so the records up to the kill point were durable.

| Kill point | Durable state at the crash | Result after restart |
|---|---|---|
| (a) after row 3's writes, before `log_sysop_abort` | rows 1–2 attached; row 3 has its writes and its postpone | Full transaction rollback. Data unchanged; run 2 rewrites all 5 rows and reclaims all 5 original w chains with outcome 1. |
| (b) after `LOG_SYSOP_END_ABORT` | as (a), plus the abort record | Same as (a). |
| (c) at the final `log_commit` entry (3rd commit) | all rows logged, no commit record | Same as (a). |
| (d) during the commit postpone, at the 2nd reclaim | commit-with-postpone record durable; row 1's reclaim done | See below. |

- Kill (d), from `probe-oos2-row3-killd.txt`:
  - `RESTART finish_postpone` → `LOG_DO_POSTPONE start=167|1560`.
  - The restart reran reclaims `4930|1`, `4931|1` and `4932|0` (rows 2, 4, 5). It did not rerun row 1's reclaim, and it skipped row 3's `4931|0`.
  - Run 2 then reclaimed `4931|0` with outcome RECLAIMED: the chain was intact.
  - md5 values are the same throughout. `checkdb` exits 0 after restart and after run 2.

**6. Order of `heap_oos_begin_insert_publication` before `log_sysop_abort`: harmless (level 3).**
- It clears only `thread_p->oos_oids` and `tdes->oos_insert_lsa_queue` (heap_oos.cpp:892-905).
- Only replication reads those (replication.c:491; locator_sr.c:10479, 11295, 17079). `log_rollback` does not.
- The call is redundant: `locator_attribute_info_force` already resets the state on every error exit after the switch (locator_sr.c:10073-10076).
- It matches the loaddb pattern (load_server_loader.cpp:1031, 1062: reset, then `log_sysop_abort`).

**7. `log_sysop_abort` vs `log_sysop_abort_and_defer_wake`: does not matter here (level 3).**
- `lock_deferred_wake_mark` has a body only in SERVER_MODE (lock_manager.c:8400-8409), and the function under review is built only for SA (`compactdb_sr.c:504`).
- In SA, `HEAP_UPDATE_IS_MVCC_OP` is always false (heap_file.h:288), and there are no concurrent waiters.

**PE-2:**
- `heap_update_relocation` logs the reclaim postpone before `heap_insert_newhome` (heap_file.c:26157 vs 26210). For compactdb that postpone is now inside the row's system operation, so a later failure aborts it and the commit scan skips it (mechanism of invariant 2).
- This is containment, not a regression. The relocation sub-path itself was not executed (level 3).
- PE-2 is still open for other non-MVCC callers.

### Shared challenge answer
Yes, on the exercised and traced paths.
- A failure after an OOS chain insert, a heap update, a logged OOS reclaim postpone and an index change leaves the row, its chains and its index entries as they were. This is level 5 for the failure point at `locator_sr.c:8004`.
- No postpone logged inside the aborted system operation runs at commit or during restart, because of the cache reset plus the ABORT-range skip.
- The system operation stack was balanced on every exercised path. On callee error exits, balance is source-argued for the heap and OOS operations (level 2–3) and not yet verified for B-tree (U-1).

### Candidate findings
None at P1–P3 attributable to the delta.

- **N-1 [P4, note]: the publication reset at compactdb_sr.c:610 is redundant.**
  - Location: `compactdb_sr.c:610`, the new hunk.
  - Fact: locator_sr.c:10073-10076 already performs this reset.
  - Impact: none. Keeping it for symmetry with loaddb is fine. Evidence level 3.
- **N-2 [P4, suggestion]: no debug check of the operation level.**
  - Add `assert (log_get_system_op_level (thread_p) == 0)` before the abort and the attach.
  - It would turn a leaked nested operation in a callee into a debug failure. Today such a leak would silently abort the inner level only.

### Pre-existing items (not attributed to this PR)
- **PE-4 [P3, separate ticket]: one old-representation row makes every later row of the class rewrite.**
  - Cause: `desc_obj->updated_flag` is cleared only in `make_desc_obj` (load_object.c:103), once per class. `get_desc_old` sets it (load_object.c:891), and nothing clears it per row.
  - Effect: after the first old-representation row of a class, every later row in that run is rewritten, even rows already in the current representation.
  - Executed evidence:
    - Run 2 after a failure at row 3 rewrites rows 3–5 (3× "Updating object"). After a failure at row 5 it rewrites only row 5. The control run 2 rewrites none.
    - The OOS probe's run 2 reclaimed chains `4934|0` and `4934|1`, which run 1 had just created for rows 4 and 5.
  - With this PR, each extra rewrite copies OOS chains and logs reclaim postpones, which amplifies F5's cost. There is no correctness impact. Evidence level 5 for the behaviour, level 2 for the cause.
- **PE-1: reproduced again as a side effect.**
  - My first attempt put the dangling reference on a middle row. A later compactdb run without gdb printed "Only 3 out of 5" with no "Couldn't update" line (`probe-inject-hit3-firstattempt-gdb-killed.txt`).
  - The probes that count results therefore put the dangling row last.

### Unverified risks
- **U-1:** callee-internal error exits were not injected. These are an OOS insert failing partway through a batch and a B-tree insert or delete failing after a split or merge system operation.
  - Next decisive check: a gdb `return -1` with `er_set` inside `oos_insert_many` after its first chunk, and inside `btree_insert_internal` after a split. Then check the operation level at `compactdb_sr.c:611` and 619, plus `checkdb`.
- **U-2:** no direct orphan count for the new chain the failed row inserted; the argument rests on `RVOOS_INSERT` undo.
  - Next check: compare OOS record and page counts from `cubrid diagdb` against a control run.
- **U-3:** the `heap_update_relocation` (PE-2) failure path was not executed.

### Rejected hypotheses
- "An aborted row's reclaim postpone runs from the postpone cache at commit": rejected (cache reset at 8334; trace "PPCACHE … cursor=2" falls through to `LOG_DO_POSTPONE`).
- "`posp_nxlsa` set by an earlier row makes the forward scan run the aborted range": rejected (ABORT ranges are in the `nxtop` stack; 4 reclaims, not 5).
- "The restart postpone reruns the aborted row's reclaim or a reclaim already done": rejected (kill-d restart reran exactly rows 2, 4 and 5).
- "Rows rewritten after an aborted row fall back to the old representation": rejected. Run-2 rewrites come from PE-4, not from the abort; the control run shows no rewrites.
- "`decache_heap_repr` or OOS file creation inside the aborted operation leaves a stale `oos_vfid`": rejected. File creation is a committed nested operation that updates the heap header in the same operation (heap_file.c:14580-14607). The vfid is read from the header every time.

### Coverage and budget
- **Coverage:** partial. Invariants 1–7 and the shared question are complete at the levels stated. U-1, U-2 and U-3 remain open.
- **Budget:** about 55 minutes, over the 40-minute target, mainly because of three probe-setup corrections:
  - gdb aborted on a bad expression;
  - compressible values never went out of row;
  - the restart counter followed `cub_pl` until `follow-fork-mode parent` was set.

  All raw outputs, including the first-attempt and unflushed runs, are kept in the evidence directory.
