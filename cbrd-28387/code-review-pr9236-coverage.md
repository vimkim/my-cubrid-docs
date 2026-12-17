# Coverage: CUBRID/cubrid#9236 @ 61758f91f4 + CUBRID/cubrid-testcases-private-ex#5829 @ 5ab65d4590

| Path / invariant | Primary reviewer | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `xts_reserve_location_in_stream` clears every reserved byte, in bounds, after realloc, never over packed data | systems + storage (shared Q1) | source (L3) both; systems release-flag probe of the production reserve function (L4): head nonzero_in_stream=0, base 18743 | Correct | none |
| 26 temp-buffer `xts_save_*` savers: memset(buf_p,0,size) before packing, same size as memcpy | systems + storage (shared Q1) | awk audit `reviewer-systems/audit_save.out`, `reviewer-storage/coverage-check.txt` (26/26); 5 of 26 are in `#if 0` | Correct | none |
| Removed debug-only clears (header pad, regu/xasl tails, arith tail) still covered | systems | source (L3) | Covered by the new clears | none |
| `xts_process_indx_info` dummy ints always written; reader unaffected (Q2) | systems, storage | size includes them (xasl_to_stream.c:7811); reader reads only under `use_iss` (stream_to_xasl.c:6469); single standalone save/restore pair | Correct, layout unchanged | none |
| Stored length == `xts_Free_offset_in_stream` for function index, filtered index, partition expression | systems, storage | execute_schema.c:3656/16957/17357/17757, class_object.c:903/8492 (L3) | Correct | none |
| Temp buffers outside the 26 (upddel class info array, update assignment array, ODKU info) | systems, storage (disagree) | `#define PTR_SIZE OR_INT_SIZE` (xasl_to_stream.c:52) makes sizes equal packed bytes; storage's "PTR_SIZE=8" premise is wrong | No gap in practice (coordinator adjudicated) | none |
| Image savers, `xts_save_packable_object` (query XASL only, release) | systems, storage | source (L2-3); skipped for `xts_Index_stream`; query streams are memory-only | Not covered by PR; not stored; out of the TDE scope | optional follow-up / narrow PR wording |
| End-to-end: catalog records after DDL under MALLOC_PERTURB_ (release) | coordinator | native testkit: head 3/3 pass (6/6 OK each), base 1/1 NOK at checks 2 and 4 | Fix effective; TC detects on release | none |
| Prepare-time cost (Q3) | storage (model), coordinator (perf + ABBA timing) | see report, `evidence/bench/` | see report | none |
| TC rulebook, host dependence, bug path (Q4) | tc-ci | `reviewer-tc-ci/report.md` probes (L4) | Sound; CI shell runs optdebug, so CI cannot detect a regression | note (non-blocking) |
| CI attribution at head (Q5) | tc-ci, coordinator replay | `cubrid-tc-health pr 9236` replay `evidence/tc-health-replay.txt`: 0 likely-new, 3 rebase, 7 lax-flaky; sql_by_cci = known job rule | All PR-unrelated; Check TC PRs now pass | none |
| Concurrency | n/a | xts_* globals are per-process client serializer state, no locks/latches/threads changed | not applicable | — |
| Recovery | n/a | no log record, page, or recovery code changed; catalog bytes change only in padding values | not applicable | — |
| HA | n/a | no replication/log format change; stream layout unchanged (debug builds already wrote the same layout) | not applicable | — |

Shared challenge Q1 ("every unwritten byte of a stored stream is zero; no clear is wrong"): systems (opus) and storage (sonnet) answered independently. Both: catalog streams fully covered; query-XASL images and packable object not covered. They disagreed on the three DML buffers; coordinator resolved it by `PTR_SIZE` = `OR_INT_SIZE`.
