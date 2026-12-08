# Code review: CUBRID/cubrid#9031 (CBRD-28064) at `576206120b`

- **PR:** [CUBRID/cubrid#9031](https://github.com/CUBRID/cubrid/pull/9031), "[CBRD-28064] Reuse OOS read buffers and reduce per-value read cost" (Draft, author `vimkim`, base `develop`)
- **JIRA:** [CBRD-28064](https://jira.cubrid.org/browse/CBRD-28064)
- **Review goal:** the `cubrid-pr-flow` self-review gate for the pinned head (attempt 1): find confirmed defects that block Ready-for-review.
- **Snapshot (2026-12-08 15:11 KST):**
  - base `aeca2712b364e972b336a076d73a25eb12293c04`
  - head `576206120b9ae666ee7b486a01ca03c8ace06dcb`
  - merge-base `e228a2a9d0342c4c0c04950932300f467a1d3a5c`
  - Comparison: `git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c 576206120b9ae666ee7b486a01ca03c8ace06dcb`. The patch has 8 files, +969/-253, sha256 `d172bfc4…85bc8a2`.
  - The head and base were rechecked just before publication and had not changed.
- **Reviewer:** `cubrid-code-review` (coordinator plus 2 specialist subagents)

## Verdict

**`no-confirmed-findings`.** **Follow-up review required: no.**

The review found no confirmed P0, P1 or P2 defect within the inspected scope. Coordinator checks against the pinned implementation:

- A debug build.
- 7 OOS unit-test binaries (74 tests), including the 3 new tests in `test_oos_sql_crud`.
- Two SQL probes of the newly shared value paths.
- A static analysis run.

None showed wrong behavior.

The main design change is that OOS `DB_VALUE`s now borrow `HEAP_ATTRVALUE::oos_buf` (decoded with `copy = false`) instead of owning a copy. Both reviewers traced it independently. For strings and bit strings, the borrowed value lives at least as long as the owned copy did in the base. Every consumer that newly shares the value finishes using it before the slot is read again. Five non-blocking items are listed under minor findings.

A zero-finding result does not guarantee that the PR is safe to merge. CI and the TC Merge Gate are judged separately.

## What changed

1. **Per-slot reusable OOS buffer.** `HEAP_ATTRVALUE` gains `oos_buf` and `oos_buf_cap`. `heap_attrinfo_start` and `heap_attrinfo_start_with_index` initialise them, and `heap_attrinfo_end` frees them.
   - [`heap_attrvalue_ensure_oos_buf`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/storage/heap_file.c#L12505) clears the previous value, marks the slot `HEAP_UNINIT_ATTRVALUE`, then grows the buffer by doubling.
   - Both the scalar path ([`heap_attrvalue_read_oos`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/storage/heap_file.c#L12899)) and the grouped path decode from `oos_buf` with `copy = false`.
2. **Narrower clearing.** [`heap_attrvalue_can_skip_clear`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/query/heap_attrinfo.h#L125) also skips `pr_clear_value` for VARBIT, BIT, VARCHAR and CHAR values that own no memory (`!need_clear`, and for CHAR/VARCHAR `!compressed_need_clear`).
3. **New VARBIT kernel.** [`heap_attr_readval_varbit`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/storage/heap_file.c#L12740) is a type-fixed decode kernel for variable VARBIT.
4. **Single-pass grouped decoder.** [`heap_oos_grouped_decoder::decode_attr`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/storage/heap_oos.cpp#L782) replaces `heap_oos_attr_has_inline_ref` followed by `heap_oos_value_ref::decode`. Up to 16 OOS attributes use stack arrays; more use `read_large`. Payloads go straight into each slot's `oos_buf`.
5. **`oos_read_many` refactor.** [`oos_read_many_impl`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/storage/oos_file.cpp#L3019) is a template. Up to 8 requests use a stack bitmask and continuation array; more use vectors.
6. **Dispatch and offsets.** `num_values < 2` skips grouped dispatch. In `heap_recdes_read_var_offsets`, `/ offset_size` becomes `>> (offset_size >> 1)`.
7. **Unit tests.** Three new tests in `unit_tests/oos/sql/test_oos_sql_crud.cpp`.

## Confirmed findings

None.

## Minor findings (non-blocking, P3 or cleanup; all source-only)

| ID | Location | Issue | Suggested direction |
| --- | --- | --- | --- |
| M-1 | [`heap_file.c:12519-12543`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/storage/heap_file.c#L12519) | Buffer growth and retention. The new capacity is `max(needed, 2*cap)`, bounded only by `INT_MAX`, and has no exact-size retry. A 700 MB value after a 600 MB one asks for about 1.2 GB, which can fail with `ER_OUT_OF_VIRTUAL_MEMORY` where the base allocated exactly 700 MB. Buffers stay at their high-water mark per OOS column per attr_info until `heap_attrinfo_end`. Not measured. | Clamp the doubling (for example to `DB_MAX_STRING_LENGTH` or `needed` above a threshold), retry with `needed_size` when the larger allocation fails, or release large buffers at `heap_attrinfo_clear_dbvalues`. |
| M-2 | [`heap_file.c:12776`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/storage/heap_file.c#L12776) | The VARBIT kernel's bounds check overflows. `BITS_TO_BYTES (bit_len)` wraps for `bit_len >= 0x7FFFFFF9`, which only corrupt data can produce. The wrapped value passes the check. Not a regression: the generic base path has no bounds check. | Reject `bit_len > DB_MAX_VARBIT_PRECISION` before the size check. |
| M-3 | [`heap_attrinfo.h:125-146`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/query/heap_attrinfo.h#L125) | `heap_attrvalue_can_skip_clear` checks `expected_attrepr->type`, not the stored `DB_VALUE`'s own type. `heap_attrvalue_read` resolves the new plan before clearing, so after a representation change that alters an attribute's type without rewriting rows, an old owned value (for example a SET) could be skipped and leaked. The base had a narrower form of the same ordering. Reaching it looks impractical, because type-changing ALTERs rewrite rows. | Also require `DB_VALUE_DOMAIN_TYPE (&value->dbvalue) == expected_attrepr->type`. |
| M-4 | [`object_primitive.c:7171`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/object/object_primitive.c#L7171) via `copy_raw = false` | Collection lifetime. OOS SET, MULTISET and SEQUENCE values are now read with `copy = false`, so `ref->disk_set` points into `oos_buf`. A set shared with `pr_share_value` and unpacked after the slot's next OOS read, or after `heap_attrinfo_end`, would read stale bytes. No such consumer was found (see "Shared challenge" below), and inline sets already have the shorter page/record lifetime. | Document the borrow contract. A debug-only poison fill of `oos_buf` before reuse would catch a late consumer in CI. |
| M-5 | [`heap_file.c:12605`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/storage/heap_file.c#L12605), [`heap_file.c:14625`](https://github.com/CUBRID/cubrid/blob/576206120b9ae666ee7b486a01ca03c8ace06dcb/src/storage/heap_file.c#L14625) | Comments and dead code. The comment "Transient OOS data requires COPY because PEEK would dangle after cleanup" is now false (it also appears at 13235). `copy_raw` is false at every call site, so the new `&& !copy_raw` guard is dead. The borrow-contract comments of `heap_attrinfo_set_converted` and `heap_attrinfo_set` mention the record and scan-cache area but not `oos_buf`, which ODKU and MVCC re-evaluation now also borrow. | Update the comments; drop or assert the dead guard. |

## Safety facts and effects outside the diff

| Fact | Owner | Evidence | Level |
| --- | --- | --- | --- |
| The grouped decoder classifies and decodes every attribute exactly as the base (`heap_oos_attr_has_inline_ref`, `heap_oos_value_ref::decode`, `heap_recdes_get_oos_inline_stub`). This covers header and length checks, the `max_location` bound, OOS flag and zero width, stub bounds, the disk fast path being identical to the `decode_stub` disk branch, pending (NULL-OID) references falling through to `decode_stub`, and the over-16 prefix re-decode. | lifetime-concurrency, cross-checked by systems | Source comparison at `heap_oos.cpp:782-1050` vs `heap_oos_value_ref.cpp:49-110`, `heap_file.c:12209-12340`. Only corrupt records change error ordering. | 3 |
| `oos_read_many` behaves as the base: validation order, `done` tracking (uint8 mask only when `size <= 8`), at most one continuation per request, page unfix on every return, and `bad_alloc` handled on the vector path. | systems | Source comparison at `oos_file.cpp:3005-3222` | 3 |
| The VARBIT kernel produces the same `DB_VALUE` as `tp_Varbit.data_readval (copy = false)`. | systems | Probe of the verbatim kernel against the production reader in `libcubridsa`: 315 cases, 0 diffs. It covered precision -1/0/1/8/255/1024/MAX, 11 bit lengths, size -1 and padded sizes, NULL, and `oracle_style_empty_string` on and off. The probe uses a copy of the static kernel. | 4 |
| Skipping the clear is safe for VARBIT and BIT, and for uncompressed VARCHAR and CHAR. Compressed strings set `need_clear = true` and are always cleared. | systems | VARBIT malloc-delta probe: 12 cases, 0 unsafe. VARCHAR by source (`object_primitive.c:10925-10955`); the VARCHAR probe is blocked by `lang_init`. | 4 (VARBIT) / 3 |
| Lifetime containment. For strings and bit strings, a borrow of `oos_buf` stays valid until the slot's next OOS read or `heap_attrinfo_end`. The base's owned copy was freed at the slot's next transform, `heap_attrinfo_clear_dbvalues` or `heap_attrinfo_end`. The head lifetime therefore contains the base lifetime. | both (shared question) | `heap_file.c:12505-12545`, `12899-12934`, `13008-13017`, `11898-11909`; base `heap_file.c:12483-12486` | 3 |
| Newly shared paths finish before the source is re-read. ODKU (`query_executor.c:22280-22346`) and MVCC re-evaluation (`locator_sr.c:16718-16724`, `qexec_settle_row`) use `heap_attrinfo_set_converted`. They now share `need_clear = false` OOS strings instead of copying, and the source attr_info is not re-read or ended before the record is built. | lifetime-concurrency | Source, plus probe P1 (multi-row ODKU with buffer shrink and grow): expected rows returned | 3, P1 at 5 |
| Allocator pairing. `oos_buf` is allocated and freed in the same thread and private-heap contexts as `attr_info->values`. Parallel workers start and end their own XASL-clone caches on the worker thread. No `db_change_private_heap (…, 0)` window performs an attr_info read. | both | `px_scan_task.cpp:164-229, 511-537`, `px_scan.cpp:1649-1656`, `locator_sr.c:10839-10852`, and the heap-0 windows in `px_scan_result_handler.cpp`, `partition.c`, `memoize.cpp`, `query_executor.c` | 3 |
| MVCC: `oos_buf` is refilled from the current record's stub on every read and is never keyed by OID or version, so a buffer filled for one version is never served for another. | lifetime-concurrency | Source | 3 |

Not applicable:
- **Recovery and HA.** The change touches only the read path. It adds no log record, WAL ordering, undo/redo, vacuum, on-disk format or replication-stream change.

## Shared challenge

**Question.** Is there a reachable path where an in-use `DB_VALUE`, or something derived from it, refers to `oos_buf` after it is overwritten, reallocated or freed, where the base was safe?

**Answers.**
- **Systems/storage (sonnet):** no path found (level 2-3). The reviewer named shared collections and a hypothetical late consumer as residual risk, and proposed a poison run.
- **Lifetime/concurrency (opus):** no path found (level 3). The reviewer traced query scans and the val_list, parallel scans, CDC, LOB delete, the histogram sampler, `expr_batch`, catalog, serial and dblink readers, btree, index-key generation, ODKU, MVCC re-evaluation, partition and filtered-index evaluation. Shared collections (M-4) are the only class whose lifetime shrinks, and no consumer unpacks a shared set late.

**Coordinator.** I accept "no reachable path". The PEEK-lifetime rule already applies to inline values, which point into the page or the record and live no longer than `oos_buf`, as `query_executor.c:25521-25533` documents. Probe P3, a nested-loop self-join over an OOS `SEQUENCE` column, returned the expected rows.

## Checks run

| Check | Command / location | Result |
| --- | --- | --- |
| Debug build (`debug_gcc`) at the pinned head | `just configure-build`, then `ninja -k 0` in `build_preset_debug_gcc` | All PR-touched targets built. 3 targets failed, none attributable to the PR: `test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp:1048/1096/1431` call `heap_alloc_new_pages` with 5 arguments while the merge-base already declares 6 (pre-existing on `develop`; the PR touches neither file), and `pl_build` (Gradle/JDK environment). |
| OOS unit tests | With a scratch `CUBRID_DATABASES` in the worktree install, ran `setup_unittestdb.sh`, then the binaries | `test_oos_sql_crud` 18/18 (includes `GroupedReadLargeOosAndAttributeCounts`, `OosBufferReuseAcrossRowTransitionsAndTypes`, `ReusedOosBufferCleansUpAfterError`), `test_oos_sql_update_delete` 7/7, `test_oos_sql_boundary` 12/12, `test_oos_sql_visible_version` 4/4, `test_oos_sql_bigone` 4/4, `test_oos` 21/21, `test_oos_boundaries` 8/8. All exited 0. |
| SQL probe P1 | `csql -S`: multi-row `INSERT … ON DUPLICATE KEY UPDATE c = a, a = b, b = c` over 2 `FORCE_OUTLINE` VARCHAR columns with 100 B to 50 KB values (grouped read, buffer shrink and grow) | Expected `(1,9000,1,5000,1,1,1) (2,100,1,100,1,1,1) (3,40000,1,50000,1,1,1)`, which matched |
| SQL probe P3 | `csql -S`: `SELECT /*+ USE_NL */ t1.id, t2.id FROM t_set t1, t_set t2 WHERE t2.s = t1.s` over a `SEQUENCE(VARCHAR) STORAGE FORCE_OUTLINE` column | Expected `(1,1) (1,3) (2,2) (3,1) (3,3)`, which matched |
| Reviewer probes | VARBIT kernel equivalence (315 cases, 0 diffs) and VARBIT skip-clear allocation delta (12 cases, 0 unsafe), linked against `libcubridsa` from this build | Passed |
| `cubrid-static-check aeca2712b3 576206120b` | cppcheck, clang-tidy `bugprone-*`, PMD CPD, lizard | 0 new cppcheck, clang-tidy or clone findings. Complexity grew in `heap_attrvalue_resolve_plan` (CCN 26→32), `heap_oos_read_grouped_payloads` (17→23) and the new `heap_oos_grouped_decoder::decode_attr` (18). Informational. |
| Not run | Probe P2 (two-session MVCC re-evaluation of `UPDATE … SET c = a, b = a`) | It needs a running server and two sessions. The source argument covers it (level 3). |
| Not run | Release-build performance measurement | The PR body's measurements (`perf-report.md`) were not reproduced. Performance was not part of the defect verdict. |

## Testcase PRs

Before judging, I read the rulebooks from `origin/develop`: `AGENTS.md`, `sql/AGENTS.md`, `sql/rules/test-perspectives.md` and `sql/rules/writing-rules.md` in cubrid-testcases, and `AGENTS.md`, `shell/AGENTS.md` and `shell/rules/*.md` in cubrid-testcases-private-ex.

| TC PR | Head | Changed files | `cubrid-tc-rules-check` |
| --- | --- | --- | --- |
| [CUBRID/cubrid-testcases#4831](https://github.com/CUBRID/cubrid-testcases/pull/4831) (Draft, `tc/pr-9031` → `develop`) | `0da23c8ee9` | 0 | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped` (exit 0) |
| [CUBRID/cubrid-testcases-private-ex#5561](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5561) (Draft, `tc/pr-9031` → `develop`) | `0b6bb33819` | 0 | `PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped` (exit 0). The warning is checker-level: `rulebook-missing: the base has no sql/rules/writing-rules.md` (this repo holds shell TCs). |

Checker output:

```
$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 9031 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9031 (0da23c8ee9) vs origin/develop (merge-base bbf7e68f84)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases-private-ex/develop --pr 9031 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9031 (0b6bb33819) vs origin/develop (merge-base ec88118bf4)
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

**Judgement.** Neither TC PR has changes, so there are no labels, Coverage lines, bug path, placement, file split or known wrong results to judge.

The engine change is a read-path performance refactor with no intended SQL-visible behavior change. Its new coverage is the engine unit tests listed above, so no TC changes are required. The rulebooks say to close an unused Draft TC PR. The author's workflow keeps both open until the final merge handoff (`/cubrid-pr-merge`), which closes them together with the engine merge. Leaving them open now is not a breach.

## Coverage

| Path / invariant | Reviewer | Result |
| --- | --- | --- |
| `src/query/heap_attrinfo.h` (fields, `can_skip_clear`) | systems | Checked; M-3 |
| `src/storage/heap_file.c`: buffer lifecycle, `ensure_oos_buf`, `clear_if_needed`, `read_oos`, VARBIT kernel, `resolve_plan`, var-offset shift | systems | Checked; M-1, M-2, M-5 |
| `src/storage/heap_file.c`: `heap_attrvalue_read` prefetched path, loop, grouped dispatch, lazy mode | lifetime-concurrency | Checked; no issue |
| `src/storage/heap_file.h` export | coordinator | Trivial |
| `src/storage/heap_oos.cpp`, `heap_oos.hpp`, `heap_oos_value_ref.hpp` | lifetime-concurrency, cross-checked by systems | Equivalent to the base |
| `src/storage/oos_file.cpp` | systems | Equivalent to the base |
| `unit_tests/oos/sql/test_oos_sql_crud.cpp` | coordinator | Built and passed 18/18 |
| `DB_VALUE` lifetime borrowing `oos_buf` (shared question) | both, independently | No reachable path; M-4 residual note |
| Recovery, HA | N/A | Read path only |
| TC PRs | coordinator | 0 changes; checker PASS |

**Limits.**
- Probe P2 and a poison-fill run were not executed.
- The VARCHAR skip-clear probe was blocked by locale initialisation; it is verified by source.
- Performance claims were not re-measured.
- Neither reviewer read every `heap_attrinfo_read_dbvalues` caller line by line. `scan_manager.c` lock-and-re-evaluate and the FK cascade rely on the containment argument.

**Dropped candidates.** No P0, P1 or P2 candidate was raised.
- **Systems:** 3 candidates, now M-1, M-2 and M-3. These hypotheses were rejected with evidence: kernel drift, `oos_read_many` tracking, growth overflow, uint8 mask, uninitialised lengths, allocator pairing, and compressed-string or JSON aliasing.
- **Lifetime/concurrency:** 3 candidates, now M-4, M-5 (from LC-2) and M-1 (LC-3, duplicate). Its 13 hypotheses, including CDC, ODKU/re-evaluation, parallel frees, heap-0 windows, MVCC version reuse, the over-16 fallback, the missing header check, partial-failure leaks, lazy mode and C-string over-read, were rejected with evidence.

## Budget

- **Mode:** bounded, with no user-supplied absolute budget. No hard cap was enforced, and no per-agent telemetry was available.
- **Agents:** 2 subagents (sonnet and opus, effort xhigh) plus the coordinator.
- **Systems reviewer:** about 55 minutes against a 45-minute target (overshoot of about 10 minutes); about 325k subagent tokens.
- **Lifetime/concurrency reviewer:** about 45 minutes against a 45-minute target, at the target; about 325k subagent tokens.
- **Coordinator:** diff read, build, tests, probes, TC checks and publication. Usage was not measured.
- No retries or continuation agents were used.

## Approval

The PR author `vimkim` is also the authenticated account, so a formal GitHub approval is not applicable. The Korean summary comment on the PR is the only review output.
