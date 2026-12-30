# Code Review Report — CUBRID/cubrid#9527 (CBRD-29110)

**Goal:** find defects that PR #9527 introduces or exposes, and check it against the seven items of [CBRD-29110](https://jira.cubrid.org/browse/CBRD-29110).

**Result:** no confirmed defect. Each `realloc ()` failure that leaks, reads out of range or crashes on base passes on the PR head in fault-injection probes that compile the production source files.

| Item | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` |
| Follow-up review required | `no` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Base (also the merge base) | `391590645966b2aec335514c301c7fc8b7799692` |
| Head | `6b3186056342ec5f4df01bf3b2f3db00aa314fa0` |
| Patch SHA-256 (`git diff --binary`) | `200fc68c7c0aab2be9245ff13226657abdbf8149dc7defd5cfdf3d23183ba5d5` |
| Size | 6 files, +45 / -31 |
| Reviewed | 2026-12-30 |

## Issue items

| Item | Result on the head |
| --- | --- |
| 1a `hb_cluster_job_failback ()` | Fixed. The buffer is freed; all servers still get `SIGKILL`. |
| 1b `hb_kill_all_heartbeat_process ()` | Fixed. The processes collected before the failure are deregistered. |
| 1c `pt_alloc_packing_buf ()` | Fixed. The old array and its slot count stay valid. |
| 1d `remote_tbl_cols`, both buffers | Fixed. Sizes change only after success. |
| 2a `er_estimate_size ()`, `er_vsprintf ()`, `er_set_internal ()` | Fixed. Each `va_copy ()` has one `va_end ()` on every path; the unused copy is gone. |
| 2b `logpb_fatal_error_internal ()` | Fixed. The consumed `va_list` is not read again. |
| 3 `<cmath>` condition in `numeric_opfunc.c` | Fixed. |

## Execution evidence

The probes include `parser_support.c`, `name_resolution.c`, `master_heartbeat.c` and `error_manager.c` from each revision, make one chosen `realloc ()` return NULL, and run under AddressSanitizer with leak detection. `kill ()` is replaced by a recorder. The rest of the code comes from the debug build of the head.

| Probe | Base | Head |
| --- | --- | --- |
| Packing: `realloc ()` fails at level 11, then all levels exit | 41,600 bytes leaked in 21 allocations | Pass, no leak |
| Packing: the same failure, then a retry at level 11 | `heap-buffer-overflow` | Pass; the array grows to 20 slots |
| Packing: level 11 allocates nothing and exits, **no failure injected** | `heap-buffer-overflow` (read) | Pass |
| `remote_tbl_cols`: attribute buffer growth fails, then more columns are added | `SEGV` | Pass; 40 columns correct |
| `remote_tbl_cols`: name buffer growth fails, then `reset_attrs ()` and reuse | `SEGV` | Pass; 40 columns correct |
| `remote_tbl_cols`: 500 columns, no failure | Pass | Pass |
| Kill-all: third `realloc ()` fails, 4 processes | 0 of 4 deregistered, 8 bytes leaked | 2 of 4 deregistered, no leak |
| Kill-all: first `realloc ()` fails | 0 of 4 deregistered | 0 of 4 deregistered |
| Kill-all: a second request after either failure | 4 of 4 deregistered | 4 of 4 deregistered |
| Failback: third `realloc ()` fails, 4 servers | 4 `SIGKILL`, 8 bytes leaked | 4 `SIGKILL`, no leak |
| Error formatting: 10 mixed arguments, repeated and reordered positions, NULL string | Pass | Pass, same text |

Two results go beyond the PR description:

- The issue says that base does not crash after a failed packing `realloc ()`. The retry probe shows an out-of-range access there.
- The new `slot < packing_heap_num_slot` check also fixes an out-of-range read that needs no allocation failure, only an 11th nested packing level that allocates nothing. No SQL statement that reaches this was identified.

Other checks:

| Check | Result |
| --- | --- |
| Debug GCC build of the head (configure and build, no install) | Pass; no compiler warning in the changed files |
| `cubrid-static-check` base..head (cppcheck, clang-tidy, duplication, complexity) | 0 new findings |
| `cppcheck --language=c++`, `memleakOnRealloc` | Base: 3 (`master_heartbeat.c` 2, `name_resolution.c` 1). Head: 0. The PR reports 4 on base; cppcheck 2.22 did not report `parser_support.c` here, with or without `--force`. The probes cover that function. |
| `log_page_buffer.c` with `-DCUBRID_DEBUG`, syntax only | Fails with the same 7 errors on base and head, none in `logpb_fatal_error_internal ()`. That configuration cannot be built, so the changed line was not run. |

## Safety facts and effects outside the diff

| Fact | Source at head | Evidence |
| --- | --- | --- |
| The kept pointer and its count or size describe the same allocation at all five `realloc ()` sites | [`master_heartbeat.c#L1513-L1527`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/executables/master_heartbeat.c#L1513-L1527), [`parser_support.c#L4721-L4738`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/parser/parser_support.c#L4721-L4738), [`name_resolution.c#L333-L384`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/parser/name_resolution.c#L333-L384) | Level 4, probes |
| The caller's `va_list` is not advanced, so `er_set_internal ()` can format after estimating | [`error_manager.c#L3337`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/base/error_manager.c#L3337), [`#L3755`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/base/error_manager.c#L3755) | Level 4, probe |
| `MASTER_ER_SET` under `hb_Resource->lock` cannot deadlock: `css_Master_er_log_lock` is taken last, only around `er_set ()`, and base already uses this order in the failback path | [`master_util.h#L47-L54`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/executables/master_util.h#L47-L54) | Level 3, source |
| A partial kill-all leaves the other processes registered and supervised, and a second request handles them | [`master_heartbeat.c#L6789-L6813`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/executables/master_heartbeat.c#L6789-L6813) | Level 4, probe |
| Flush, sync and exit in `logpb_fatal_error_internal ()` do not change; only the text printed under `CUBRID_DEBUG` does, now limited to `LINE_MAX` | [`log_page_buffer.c#L11700-L11703`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/transaction/log_page_buffer.c#L11700-L11703) | Level 3, source |

## Existing defects next to the change

These are the same on base. They do not count as findings against this PR and do not block it.

### E-1: packing slot growth does not cover a skipped level

[`pt_alloc_packing_buf ()`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/parser/parser_support.c#L4721) grows the array only when `packing_heap_num_slot == packing_level - 1`. If level 11 allocates nothing and level 12 allocates, line 4740 reads `packing_heap[11]` of a 10-slot array. A probe that calls the packing functions directly gives `heap-buffer-overflow` on base and head. The new comment in `pt_free_packing_buf ()` describes such a level, but only the free side is guarded. No SQL path that skips a level was found. Growing while `packing_heap_num_slot < packing_level`, and sizing the first `calloc ()` the same way, would close it.

### E-2: the loaddb caller does not check for NULL

[`name_resolution.c#L6518-L6519`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/parser/name_resolution.c#L6518-L6519) writes through the result of `get_col_attr ()` without a check. The other three callers check it. When either buffer allocation fails, loaddb crashes here. This follows from the source; it was not run.

### E-3: kill-all never reports a result

`hb_kill_all_heartbeat_process ()` never sets `*str`, so [`css_process_kill_all_ha_process ()`](https://github.com/CUBRID/cubrid/blob/6b3186056342ec5f4df01bf3b2f3db00aa314fa0/src/executables/master_request.c#L1284) sends an empty reply for full, partial and failed runs. Only the master error log shows a failure.

## Coverage

| Path | Reviewer | Result |
| --- | --- | --- |
| `src/base/error_manager.c` | Systems (Opus), second reading by Boundary | Complete |
| `src/executables/master_heartbeat.c` | Boundary (Sonnet: concurrency, HA, recovery), second reading by Systems | Complete |
| `src/parser/name_resolution.c` | Systems | Complete |
| `src/parser/parser_support.c` | Systems, second reading by Boundary | Complete |
| `src/query/numeric_opfunc.c` | Systems | Complete |
| `src/transaction/log_page_buffer.c` | Boundary, second reading by Systems | Complete |

- **Shared question:** both reviewers judged independently whether the state after a failure in the packing buffer and in kill-all is safe and no worse than base. Both answered yes; the probes agree.
- **Not applicable:** WAL, recovery, replication data and storage I/O. The patch changes no log record, flush, page or replication code.
- **Rejected:** "deregistering after an allocation failure leaves a worse state". It needs a further, separate allocation failure, and a second request recovers.

**Limits**

- The probes ran the functions, not a live HA cluster or a SQL session.
- Only the x86-64 Linux debug build was built locally. Windows was not checked.
- CI was not used for the verdict. At the time of review `test_shell` and `test_sql_by_cci` were failing. `cubrid-tc-health` listed one failing testcase, `cbrd_28971.sh`, as flaky. The `test_sql_by_cci` failure was not identified.

## Budget

Bounded mode with no hard cap. Two reviewers, about 25 tool calls each as a target; actual use was 20 calls (143,195 tokens) and 27 calls (134,236 tokens), so the second went slightly over. No retries. Coordinator usage was not measured.
