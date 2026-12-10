# Code review (round 2): CUBRID/cubrid#8913 and TC CUBRID/cubrid-testcases-private-ex#5394

- **PR:** [CUBRID/cubrid#8913](https://github.com/CUBRID/cubrid/pull/8913), "[CBRD-26939] Read the OOS values of a DML from the log in cdc and flashback, not from the OOS file". Author `H2SU`.
- **Companion TC PR:** [CUBRID/cubrid-testcases-private-ex#5394](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5394), `tc/pr-8913`.
- **Issue:** [CBRD-26939](http://jira.cubrid.org/browse/CBRD-26939).
- **Previous review:** [pr-8913-review.md](pr-8913-review.md), head `051b23b0b7`, verdict `changes-required` (R1, P3), follow-up required.
- **Reviewed snapshot (this round):** `git diff dd84074ab80659cbc9300d01b36803c032a7a06c 370e7d1a84a3b00c195580c5374e3d265763b778`.
  - Base is the `develop` tip and also the merge base.
  - Head is `370e7d1a84a3b00c195580c5374e3d265763b778`. The patch has SHA-256 `4b553f4faea092062534700d4c7159a4adf1759048950da469435bd679a7afad` (15 files, +1468/-71).
  - The kickoff named head `56e18a717a`. The PR moved to `370e7d1a84` by a `develop` merge only. The PR's changed lines are identical (checked with a `-U0` diff of both merge-base diffs).
  - TC head is `60aa41a0dd876d1ddbbce6c4270c21f4060a61ba`, base `071a6e03a6d90bf896fa09e5a886dd5f1545e136`.
  - Both heads were rechecked unchanged before publication.
- **Delta since round 1:**
  - Author commits `fa392a331a` (R1, U1, U2, U3, U4, U5, U6) and `cc56044433` (archive descriptor).
  - Four `develop` merges.
  - TC commits `650c820976` and `8182157d27`.
- **Review date:** 2026-12-10 (Asia/Seoul).
- **Reviewers:** cubrid-code-review for `vimkim`. Three agents covered retention (Opus), the heap write path (Sonnet) and the TC (Sonnet). The coordinator ran the build, the TC and the runtime replays.

## Result

**Verdict: `no-confirmed-findings`.** No confirmed defect remains in the reviewed scope.

- **R1 is fixed and replayed at runtime.** R1 was the round-1 confirmed defect: a client resuming from the start of its last bundle lost the archive keep and the pending rebuild.
- **U1 is fixed and replayed at runtime.** U1 was a restart with the log header naming `nxarv_num`.
- **U2, U3, U5 and U6 are fixed (source level).** U2 also has a macro-level probe.
- **U4's change opens a narrower risk, RET-1 (P4, unverified).** It is a different trade-off.
- **The PR's TC passes against the head** and now covers multi-chunk values and a rolled-back insert.
- **CBRD-28614 (partition UPDATE reuse), merged from `develop` since round 1, works with the PR at runtime.** A partition move and reused stubs give full old and new images before and after the chains are reclaimed.

**Follow-up review required: no.** The remaining items (RET-1, HW-1, HW-3, PRE-1 and the minor items) are non-blocking. They are optional follow-up for the author or a separate issue.

## Disposition of round-1 items

| ID | Round-1 item | Change in the delta | Status | Evidence |
|---|---|---|---|---|
| R1 (P3) | Resume from the last bundle start loses the keep and the pending rebuild | `cdc_Gl.last_bundle_start_lsa` / `last_bundle_keep_lsa`; `cdc_keep_lsa_of` serves both `cdc_update_arv_num_to_keep` and `cdc_set_extraction_lsa` | **Fixed** | Level 5 (coordinator replay below) and level 3 (retention reviewer, A1) |
| U1 (P3) | Restart resume with the header at `nxarv_num` | `cdc_first_lsa_of_archive` reads the first record at or after `nxarv_pageid` from the active log | **Fixed** | Level 5 (replay below, archive 0 not yet created) and level 3 (A2) |
| U2 (P3) | OOS expansion before the schema-changed check | The representation check runs first and reads only the record header repid | **Fixed** | Level 3. Level-4 probe of `or_rep_id` over 672 header combinations (0 mismatches) |
| U3 (P3 perf) | COPY read and log under the heap page latch | COPY and the DML supplemental record are written after `heap_unfix_watchers` | **Fixed** | Level 3. Shared question Q3 below |
| U4 (P4) | A failed rebuild pins archives | On failure, keeps only transactions active now | **Changed.** Over-keep is replaced by a narrower under-keep (RET-1) | Level 3 |
| U5 (P4) | Stale per-thread capture | `heap_oos_reset_supplemental_old_refs` at UPDATE/DELETE entry, plus `scope_exit` | **Fixed** | Level 3 |
| U6 (P4) | BIGONE insert scans the forwarding record | `heap_insert_logical` skips the append for `REC_BIGONE` | **Fixed** | Level 3 |
| New | `cdc_check_lsa_range` dismounted the descriptor `log_Gl.archive` owns (EBADF, then a fatal stop) | `cc56044433` reads `log_Gl.archive.hdr.fpageid` instead | **Correct** | Level 2–3 (A4). Every writer of `log_Gl.archive` holds `LOG_ARCHIVE_CS` |

## Runtime replays (coordinator, head `370e7d1a84`, debug build)

### R1

- **Setup.** Database `probe8913` with `supplemental_log=1` and `cdc_logging_debug=1`. Transaction T inserts a 40000-byte value into `ti` and stays open. Autocommit inserts go to `ta`.
- **Driver.** `resume_probe` (the `cubrid_log` client from round 1) takes four bundles and exits without `cubrid_log_finalize`. It then resumes from the last end (control), and resumes again from the same LSA, which by then is the start of the last handed-out bundle (experiment).
- **Experiment** (request `(203|3048)` after `resume_lsa` moved to `(213|3360)`):
  ```
  scdc_get_loginfo_metadata : request from client contains start_lsa (203|3048)
  cdc_set_extraction_lsa : set LOG_LSA (203 | 3048) to produce
  cdc_update_arv_num_to_keep : the bundle starting at (184|8744) keeps archive 0
  cdc_rebuild_pending_dml_logs : 1 transactions have logs pending at (203 | 3048) from (184 | 8744)
  ```
- **Comparison with round 1.** At head `051b23b0b7` the same step logged `the bundle starting at (185|11024) keeps archive 0` and no rebuild. Now the keep stays at T's pending log and the pending map is rebuilt.

### U1

- **Steps.**
  1. T stays open.
  2. The client keeps up to `(190|9256)`. No archive has been created yet, so the header names archive 0 == `nxarv_num`.
  3. `kill -9` the server; `cub_master` restarts it.
  4. Resume from `(190|9256)`.
- **Result:**
  ```
  cdc_set_extraction_lsa : set LOG_LSA (190 | 9256) to produce
  cdc_rebuild_pending_dml_logs : 1 transactions have logs pending at (190 | 9256) from (0 | 0)
  RESUME RC=0 N=82
  ```
- **Comparison with round 1.** Round 1 predicted no rebuild in this case.

### Partition move and reused stubs (new; CBRD-28614 merged since round 1)

- **Setup.** `t(k int primary key, v varchar(60000), n int)`, range-partitioned into `p0` (k < 100) and `p1` (k < 1000). Values A and B are 40000 incompressible hex bytes, so the chains are multi-chunk.
- **One transaction:**
  - UPDATE `n` (same partition, reused stub → COPY);
  - UPDATE `k` 1 → 500 (partition move: an INSERT into `p1` and a DELETE from `p0`);
  - UPDATE `n`;
  - UPDATE `k` 2 → 3 (same partition);
  - DELETE both rows;
  - COMMIT.
- **Result.** CDC (`all_in_cond=1`) shows every old and new image with A `d3af7255` or B `6faef7e6` (FNV-1a over 40000 bytes, matching the generated values).
- **After reclaim.** Vacuum reclaimed every chain (`Oos_num_recs` 6 + 3 → 0). The CDC output after reclaim is byte-identical to the output before. `EXTRACT_RC=0`, and the server logs contain no `-1398` or `-1434`.

## Shared question Q3: is reading the COPY after unfix safe?

Both reviewers answered independently that it is safe (Opus and Sonnet, level 3). No unsafe actor schedule was found. The facts:

- A DML's own dropped chains become postpones: `RVOOS_RECLAIM_POSTPONE` (non-MVCC) or `RVOOS_UPDATE_DROP_POSTPONE` (MVCC, handed to vacuum after commit). They run only after `heap_*_logical` returns. The heap physical helpers open no sysop.
- Other transactions need the row X lock, or the class X/SCH_M lock. Vacuum reclaims only dead versions and the committed drop list (old refs minus new refs). Stub reuse (CBRD-27230/28614) stays within one row, and a partition move writes new chains.
- System and MVCC-disabled classes emit no supplemental log (`check_supplemental_log`).
- If an unexpected overlap still happened, `oos_read` checks the head identity stamp and, since CBRD-27981, every continuation link stamp. The result would be an error, not foreign bytes.
- The one exception is the hidden `no_logging` parameter (HW-3). With it, postpones run at once. The delta did not change this: COPY was already read after the physical operation.

## Unverified risks (non-blocking)

| ID | Priority | Risk | Evidence | Next check |
|---|---|---|---|---|
| RET-1 | P4 | **A failed pending rebuild erases transactions that ended after the resume position.** The change at [`log_manager.c:12066`](https://github.com/CUBRID/cubrid/blob/370e7d1a84a3b00c195580c5374e3d265763b778/src/transaction/log_manager.c#L12066) keeps only transactions for which `logtb_is_active` holds now. A transaction T that was pending at the resume point S has its `RVOOS_INSERT` before S and its DML after S. If T ended after S but before the rebuild, it is erased although the producer has not read its DML yet. After a restart, every pre-crash transaction is in this state. Later entries' `keep_lsa` then ignore T, and archive removal can delete T's log before the producer reaches T's DML. Effect: the `-1434` retry loop, as in R1. Preconditions: a rebuild read failure (I/O error, OOM, or an archive removed outside the server), plus the R1 window (archive removed, chain reclaimed). Fix direction: on failure, keep all entries and erase inactive ones only after `process_lsa` passes a fence (`append_lsa` at failure time), or retry the rebuild. | Level 3 (retention reviewer, coordinator read of the hunk) | gdb fault injection: force `cdc_rebuild_pending_dml_logs` to fail on the R1 setup after T ends with a DML after S. Expect `0 running transactions kept` and a later keep past T's log. |
| HW-1 | P3 | **A COPY record is lost silently on allocation failure.** `log_append_supplemental_info_internal` returns without error when the zip buffer or `prior_lsa_alloc_and_copy_data` fails (`log_append_supplemental_oos_copy`). The stub then has no log value, and CDC falls back to the OOS file or fails with `-1434`. The pattern predates the PR, but COPY now depends on it. OOM only. | Level 3 | Fault injection on the allocation. Fix direction: return an error so the DML fails. |
| HW-3 | P4 | **Hidden `no_logging` mode.** Postpones run at once, so a dropped chain can be reclaimed before the COPY read. The DML then fails, or the COPY is missing. Not changed by the delta; an unsupported parameter. | Level 2 | A run with `no_logging=yes` and `supplemental_log=1`. |

Minor items (non-blocking):

- The comment in `heap_update_logical` says the COPY is read "without the row's pages fixed". A scan cache with `cache_last_fix_page` can keep the home page fixed. Modify scan caches set it to false, so this does not apply to UPDATE/DELETE (HW-4).
- `cdc_check_lsa_range`, `cdc_first_lsa_of_archive` and `cdc_get_start_point_from_file` now share a "mounted `log_Gl.archive` or mount it" pattern, written three times. A helper would remove the duplication.
- From round 1, not touched by the delta:
  - flashback decompresses REF/COPY records and discards them;
  - errors other than `-1434` and OOM hot-spin in the producer;
  - every failed archive fetch in `cdc_log_cursor` logs at FATAL severity.
- The error code is now `-1434`. CBRD-27240 took `-1433` for `ER_LOG_2PC_TOO_MANY_PREPARED`. The renumbering is consistent in `error_code.h`, both `cubrid.msg` files and the PR body, and the TC does not grep for either code.
- Complexity grew per `cubrid-static-check`:
  - `cdc_loginfo_producer_execute` CCN 14 → 23;
  - `cdc_log_extract` 57 → 62;
  - `cdc_set_extraction_lsa` 1 → 7;
  - new functions `cdc_first_lsa_of_archive` (17), `heap_oos_append_supplemental_values` (23), `cdc_collect_supplemental_oos_values` (22) and `cdc_read_oos_value_from_log` (21).
- Residual by design: a client that pipelines requests (asks for E before it stores S) and later resumes from S gets no keep for S. The PR's documented guarantee covers the last start and the last end only. Stating this client contract in the CDC API documentation would help.

## Pre-existing issues seen during the review (not caused by this PR)

- **PRE-1 (P3 for `develop`): `LOG_ARCHIVE_CS` leak in `cdc_check_lsa_range`.** When `fileio_mount` returns `NULL_VOLDES` for an existing archive file (EMFILE, EACCES, or a file removed outside the server), the function leaves without `LOG_ARCHIVE_CS_EXIT` ([`log_manager.c:17066`](https://github.com/CUBRID/cubrid/blob/370e7d1a84a3b00c195580c5374e3d265763b778/src/transaction/log_manager.c#L17066)). Every later archive fetch, archive creation and archive removal then blocks. `first_lsa` is also left uninitialized on that path. The same code is at base `dd84074ab8`. `cc56044433` edited the neighbouring branch, so fixing it in this PR would be cheap but is not required.
- From round 1: `log_startof_nxrec` adds a zipped supplemental record's raw `length`, and CDC/flashback emit a DML rolled back to a savepoint (CBRD-28460).

## Checks run

| Check | Command / identity | Result |
|---|---|---|
| Build | `just preset debug_gcc && just configure-build-and-install`, head `370e7d1a84` | Built 1697/1697, including the OOS unit tests that failed to compile at round 1 (fixed on `develop`). Installed. |
| Static | `cubrid-static-check dd84074ab8 370e7d1a84` | cppcheck 0 new, clang-tidy bugprone 0 new, duplicated code 0 new. Eight complexity flags (minor items). |
| PR TC | Native testkit, contained (`TESTKIT_NATIVE=shell`), selection `shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_26939` at TC `60aa41a0dd`, engine `370e7d1a84` | `total=1 success=1 fail=0`, testkit verify passed. Checks 1–6 OK (`Oos_num_recs` 8 → 0). |
| R1 replay | See above | Fixed. |
| U1 replay | See above | Fixed (archive 0 not yet created). |
| Partition / reuse probe | See above | Old and new images correct before and after reclaim. |
| `or_rep_id` probe | `reviewer-heapwrite/probe_repid.cpp`, linked to the built `libcubrid.so` | 672 combinations, 0 mismatches. |
| CI at head | `gh pr checks 8913` | Lint, cppcheck, license, memory-monitor and pr-style pass. `Check TC PRs` fails because the TC PRs are open, which is expected until the final merge handoff. `gha-ci` is not triggered at this head; triggering it is the author's call. |

## Coverage

| Area | Owner (model) | Result |
|---|---|---|
| CDC retention delta (A1 R1, A2 U1, A3 failed rebuild, A4 `cc56044433`, A5 error paths); `develop` merge interaction in `log_manager.c` and `network_interface_sr.cpp` (CBRD-27981, 27240, 28305, 28550, 28614) | retention (Opus) | Complete at source level. RET-1 and PRE-1 found. |
| Heap write path delta (B1 COPY after unfix and record adjacency, B2 reset, B3 BIGONE and insert paths, B4 schema check order, B5 exceptions); `develop` OOS interactions (CBRD-28614, 28022, 28312, 28251, 28706, 27981) | heap write (Sonnet) | Complete at source level plus a level-4 macro probe. HW-1 to HW-4 found. |
| Shared question Q3 (COPY read after unfix) | retention (Opus) and heap write (Sonnet), independent | Both: safe, except the hidden `no_logging` mode. |
| TC #5394 delta | TC (Sonnet) plus the coordinator run | See the TC section. |
| Unchanged PR hunks (recovery inertness, HA, REF LSA, collector boundary): changed lines identical to round 1 apart from the delta commits | round-1 reviewers | Carried forward. |

Not covered: the RET-1/HW-1 fault injections, an SA_MODE runtime, a release-build runtime, an HA runtime, and a performance measurement of U3.

Contract deviation: the TC reviewer ran the script's commands on a scratch copy of the install, on its own port, contrary to its read-only brief. The server was stopped and the coordinator's environment was unaffected.

## TC PR CUBRID/cubrid-testcases-private-ex#5394 (head `60aa41a0dd`)

**Verdict: no blocking defects.** The TC is a good oracle for the fix:
- It now uses incompressible values C and D (MD5 hex) that take three OOS records each, so chunk order is covered by FNV-1a.
- It adds a rolled-back three-chunk INSERT (E), which CDC can only read from the log, because `RVOOS_INSERT` undo removed the chain.
- It holds vacuum back with a background `select sleep (900)` until the baselines are taken.

The coordinator run and the TC reviewer's independent run both match `cbrd_26939_cdc.answer` byte for byte.

| ID | Round 1 | Status at `60aa41a0dd` |
|---|---|---|
| T1 | Only single-chunk values | **Addressed.** Rows with C, D (3 chunks each) and E. `Oos_num_recs` 8. |
| T2 | Scenarios not covered | **Partly addressed.** Full ROLLBACK is added. The reasons for leaving out savepoint rollback (CBRD-28460), loaddb, TDE and restart/resume are now written. JSON/CHAR, an OOS primary key, a table without a PK, a partition-moving UPDATE (the coordinator probe covers it) and `all_in_cond=0` are not named as omitted. |
| T3 | Abort path `exit 0` | **Addressed** (`exit 1`). |
| T4 | Vacuum wait bounded by rounds | **Addressed** (`wait_until 300 vacuum_round`). |
| T5 | Minor rulebook items | **Mostly addressed.** The blank line, quoted heredoc, sleep comments, exact `-eq` counts, release run and title are fixed. Still open (literal, fail-safe): command substitution inside `[ ]` at `:140`; unquoted numeric tests at `:236`, `:255-256`, `:290`; `deletedb` without `< /dev/null` at `:70`, `:150`; the placement under `_37_elderberry` (precedent `cbrd_27179`). |

Other non-blocking notes:
- `cdc_client` reuses `EXTRACT_RC=-6` for its own deadline.
- The comment at `:211-212` says the 1-second gap is for flashback, but flashback never lists the rolled-back transaction.
- The answer file assumes that CDC keeps emitting a rolled-back INSERT before its ROLLBACK. A CBRD-28460 fix may change that.
- The release-build OK in the PR body was taken at engine `cc5604443`, not at the current head.
- `cubrid-tc-rules-check` has no shell rules (0 TC files checked, PASS).

## Budget

- **Mode:** bounded (no absolute budget from the user), pstack budget "large (xhigh)". No hard cap was enforced.
- **Agents:** 3.
  - Retention (Opus): about 18 minutes, about 298k tokens.
  - Heap write (Sonnet): about 15 minutes, about 90k tokens.
  - TC (Sonnet): about 13 minutes, about 224k tokens.
  - Total about 0.61M subagent tokens as reported by the harness. Coordinator usage was not measured.
- **Retries:** none.

## Artifacts

The local run directory is `~/.local/state/cubrid-code-review/runs/cubrid-8913-370e7d1a/`. It holds the manifest, coverage, reviewer reports, static check, coordinator checks and probe evidence (`coordinator/evidence/{r1,part}`), and the TC attempt `~/tk/pr8913r2-1`. These files are not published.
