# Code review: CUBRID/cubrid#9031 (CBRD-28064) at `bc1f099e07` (round 5)

- **Review goal:** the `cubrid-pr-flow` self-review gate for the pinned head (attempt 1 at this head). Find confirmed defects that block Ready-for-review, and check the one commit added since round 4.
- **Snapshot:**
  - head `bc1f099e076676467451b132dd8246816e60c71c`
  - base (`develop`, PR `baseRefOid`) `71fa3bcf8437261706c2dcfc94e7bcfd856803c0`
  - merge base `bcd8e54448be160528850060edc971b031c31267`
  - comparison: `git diff bcd8e54448be160528850060edc971b031c31267 bc1f099e076676467451b132dd8246816e60c71c` (8 files, +1286/−279, patch sha256 `5b65967c633c4bef1c56b7876c9842e4ab33447b5e38860e909064d4a9222190`)
  - previous reviewed head: `62eae1535f97bbbc3992150183e3518ac3d354d4` on the same merge base ([round 4](pr-9031-review-round4.md), [round 3](pr-9031-review-round3.md), [round 2](pr-9031-review-round2.md), [round 1](pr-9031-review.md))
- **Review date:** 2026-12-17 (Asia/Seoul).

## Verdict

**`no-confirmed-findings`.** **Follow-up review required: no.**

No P0, P1 or P2 defect was confirmed in the inspected scope. Three independent reviewers (one opus, two sonnet) read the whole PR again, not only the delta. Coordinator probes against the head code then cleared the PR's main safety fact under the conditions tested: OOS values decoded without a copy into the per-slot `oos_buf` are never used after that buffer is overwritten, grown or freed.

- **The new commit `bc1f099e07` closes round-4 items m-1 and m-5, and the m-4 comments.** The exact-size retry now clears the OOM error left by the failed doubled allocation. A comment documents that stream-marked VARBIT images never reach a heap row. The borrowing comments now name catalog defaults and say who must copy.
- **No consumer keeps a borrowed OOS value too long.** Both Q1 reviewers enumerated about 20 consumer families. The lifetime of a borrowed value now contains the base lifetime of the owned copy. Four probes (UPDATE, INSERT…SELECT, ODKU, joins, GROUP BY, DISTINCT, LAG/FIRST_VALUE, MIN/MAX, GROUP_CONCAT on OOS strings, and SEQUENCE values that are now lazy disk-set references) all pass at head.
- **The fast paths match their fallbacks at the thresholds.** Probe C runs 16, 17, 32 and 33 OOS columns; the PR's own test covers 17 and 33.
- **Five non-blocking P3 items** are listed below. None changes a result.

A zero-finding result does not guarantee that the PR is safe to merge. CI and the TC Merge Gate are judged separately.

## What changed since round 4

`git log 62eae1535f..bc1f099e07` contains one commit, `bc1f099e07` ("Clear OOM on OOS buffer fallback retry and tighten tests"): `heap_file.c` +14/−4 and `test_oos_sql_crud.cpp` +165/−4.

| Round-4 item | Status at `bc1f099e07` |
|---|---|
| m-1 (stale `ER_OUT_OF_VIRTUAL_MEMORY` after a successful exact-size retry) | **Fixed.** [`heap_attrvalue_ensure_oos_buf`](https://github.com/CUBRID/cubrid/blob/bc1f099e076676467451b132dd8246816e60c71c/src/storage/heap_file.c#L13325) now calls `er_clear ()` before the retry when the failed allocation left that error. The final failure still sets it. |
| m-2 (each slot keeps its largest buffer) | Unchanged; carried as P3-1. |
| m-3 (test strength) | **Improved.** `ReusedOosBufferCleansUpAfterError` now asserts `oos_buf_cap` growth and reuse plus slot state for 2 and 4 columns; `MixedInternalLobAndOosColumnsReadCorrectly` was added. The OOM retry still has no test (P3-4). |
| m-4 (comment wording) | **Fixed.** The `copy = false` comment names catalog defaults, and the `heap_attrinfo_set_converted` header says callers must copy. |
| m-5 (fast VARBIT reader rejects the stream-marked form) | **Documented.** A comment states that `heap_attrinfo_start_set ()` rejects such images, so a negative length is corrupt data. The behaviour is unchanged, and still fails with an error, never with wrong data. |

## Confirmed findings

None at P0, P1 or P2.

## Minor findings (non-blocking, P3)

- **P3-1 (resource, carried m-2):** each OOS slot keeps its largest `oos_buf` until [`heap_attrinfo_end`](https://github.com/CUBRID/cubrid/blob/bc1f099e076676467451b132dd8246816e60c71c/src/storage/heap_file.c#L12682). Growth doubles up to 1 MiB, then takes the exact size, up to `DB_MAX_STRING_LENGTH`. One very large value early in a long scan stays resident for the whole scan, once per OOS column and per attr cache (pred, rest, parallel workers). Peak memory per row is the same as the base; memory that the base gave back after a large row is now held. Reported by all three reviewers. Not measured. Option: drop a buffer above a threshold in `heap_attrinfo_clear_dbvalues`, or document the bound.
- **P3-2 (robustness, hardening):** when [`ensure_oos_buf`](https://github.com/CUBRID/cubrid/blob/bc1f099e076676467451b132dd8246816e60c71c/src/storage/heap_file.c#L13325) or [`heap_oos_prepare_grouped_slot`](https://github.com/CUBRID/cubrid/blob/bc1f099e076676467451b132dd8246816e60c71c/src/storage/heap_oos.cpp#L1255) skips the clear and marks the slot `HEAP_UNINIT_ATTRVALUE`, `dbvalue` may still point into the previous, possibly freed, buffer. Only the state guards it. Every reader traced checks the state (`heap_attrinfo_access`, `heap_attrinfo_clear_dbvalues`, the lazy fetch path), so this is not reachable today. Option: `db_make_null (&value->dbvalue)` on that path.
- **P3-3 (test gap):** the PR tests the grouped thresholds at 17 and 33 only, and the failure-injection test at 2 and 4 columns. Coordinator probe C passes at 16, 17, 32 and 33. Adding exactly 16 and 32 to `GroupedReadLargeOosAndAttributeCounts` would pin the boundary.
- **P3-4 (test gap):** the exact-size OOM fallback in `ensure_oos_buf`, which the last commit changed, has no fault-injection test. The source is correct by reading (both reviewers, level 3).
- **P3-5 (performance, code-based):** [`small_decoded[SMALL_ATTR_CAP]`](https://github.com/CUBRID/cubrid/blob/bc1f099e076676467451b132dd8246816e60c71c/src/storage/heap_oos.cpp#L1463) (16 `decoded_oos_attr` with a non-trivial union constructor, about 640 bytes) is default-initialised on every call of `heap_oos_read_grouped_payloads`, before the function knows whether grouping applies. That cost is small next to the removed repeated offset lookups. Not measured.

Notes that are not findings:
- OOS strings decoded without a copy are not NUL-terminated (the base copy was). Inline values never were, and no consumer that assumes a C string was found.
- `heap_attrinfo_set_converted` still relies on caller discipline: a borrowed string must live until the record is built. All callers read (UPDATE, ODKU, MVCC reevaluation, compactdb) comply.

## Safety facts and effects outside the diff

| Fact | Owner | Evidence | Level |
|---|---|---|---|
| `oos_buf`/`oos_buf_cap` start NULL/0 at both `HEAP_ATTRVALUE` allocation sites before any error exit; freed once in `heap_attrinfo_end` with `db_private_free_and_init`; no struct copy of `HEAP_CACHE_ATTRINFO` exists | Systems, Storage, Concurrency | `heap_file.c:12317`, `18558`, `12707–12710`; repo-wide grep | 3 |
| Skipping `pr_clear_value` never leaks owned memory: only a READ slot of the same representation and type that owns no memory, or BIT/VARBIT/CHAR/VARCHAR with `need_clear == 0` (and `compressed_need_clear == 0` for the character types) | Systems, Storage | [`heap_attrvalue_can_skip_clear`](https://github.com/CUBRID/cubrid/blob/bc1f099e076676467451b132dd8246816e60c71c/src/query/heap_attrinfo.h#L128); compressed strings set `need_clear` on decode | 3 |
| A borrowed OOS value is not used after its buffer is overwritten, grown or freed (Q1) | Systems (opus) and Concurrency (sonnet), independent | Consumer enumeration in both reports; probes A, B, D pass at head | 4 under the tested conditions |
| OOS collections, now disk-set references into `oos_buf` instead of materialised sets, are decoded before the buffer changes | Concurrency (O1), Systems | Probes B and D: INSERT…SELECT, UPDATE `s2 = s`, GROUP BY `s`, DISTINCT `s`, `LAG(s, 20)`, self-join on `s` | 4 under the tested conditions |
| Fast paths and fallbacks are equivalent at 8/9, 16/17, 32/33 (Q2) | Systems (opus) and Storage (sonnet), independent | Both reports (level 3); probe C plus the PR test | 4 |
| Every `pgbuf_fix` in `oos_read_many_impl` is paired with an unfix on all paths; one OOS page held at a time with a read latch | Storage | `scope_exit` placement in [`oos_read_many`](https://github.com/CUBRID/cubrid/blob/bc1f099e076676467451b132dd8246816e60c71c/src/storage/oos_file.cpp#L3723) and its template | 3; OOS ctest suite passes |
| `HEAP_CACHE_ATTRINFO` and its buffers are never shared between threads | Concurrency, Systems | Parallel workers clone the XASL and open and end their own scans (`px_scan_task.cpp:218`, `504–515`) | 3 (no SERVER_MODE parallel run) |
| Recovery and HA are not affected | Concurrency | Read path only: no log records, WAL order, vacuum or replication producer changed; CDC and replication consumers clone or pack before reuse | 3 |

Unproven at runtime, not judged material: SERVER_MODE parallel scan, and an OOM in the middle of a scan. Both are argued at source level 3 and have the same shape as the base.

## Checks run

All checks ran at head `bc1f099e07`, preset `debug_gcc_unit` (Debug, `UNIT_TEST_OOS=ON`). The OOS SQL tests run in SA mode and link the build-tree `libcubridsa` (RUNPATH), so they exercise the head code.

| Check | Result |
|---|---|
| Build, review worktree (`just build`) | Pass. The scratch install was not refreshed: three orphaned `cub_master` daemons from an earlier session hold it, and they were not killed. This does not affect the SA-mode tests. |
| `ctest -R '^test_oos_sql_(crud\|boundary\|update_delete\|bigone\|storage)$'`, review worktree | 7/7 pass (with fixtures) |
| Disposable worktree at head plus 4 coordinator probes in `test_oos_sql_crud.cpp` (`configure-build-and-install`, fresh scratch install) | `test_oos_sql_crud` 24/24 pass: 20 PR tests plus the probes `ProbeBorrowedOosValuesAcrossRowsAndRealloc`, `ProbeOosSequenceBorrowedAcrossRows`, `ProbeGroupedReadThresholdEdges` and `ProbeOosRetentionConsumersSetsAndStrings`. The first run failed in a probe's own query: `MIN/MAX` over a SEQUENCE gives `ER_PT_ERROR` (-492) from the parser. That query was removed and the rerun passed. |
| All OOS ctests (`ctest -R oos`), disposable worktree | 96/97 pass. The one failure is `test_oos_vacuum_server` (assertion at `test_oos_vacuum_server.cpp:365`, `HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute`: expected -1396, got -1; the process then ends with SIGTRAP). This is the pre-existing failure that [round 4](pr-9031-review-round4.md#pre-existing-failure-not-caused-by-this-pr) reproduced on this same merge base `bcd8e54448` and on the develop tip. This PR never touches `heap_recdes_get_oos_refs` (`git diff bcd8e54448 bc1f099e07 | grep heap_recdes_get_oos_refs` finds nothing), and the only commit since round 4 changes no code near it. It still needs its own issue. |
| `cubrid-static-check bcd8e54448 bc1f099e07` | cppcheck 0 new, clang-tidy 0 new, CPD 0 new. Lizard flags `heap_attrvalue_resolve_plan` (CCN 26→32) and the new `heap_oos_grouped_decoder::decode_attr` (CCN 19); complexity only, no defect. |
| CI (`gha-ci`) | In progress at review time (`build (release)` pending); `code-style`, `cppcheck` and `Check TC PRs` passed. Not part of this verdict. |

Not run: an ASAN build (no ASAN preset builds unit tests), SERVER_MODE parallel scan, OOM fault injection, and a repeat of the performance measurement.

Probe sources were adapted from the reviewers' reports. The payloads are random 64-symbol or hex strings, and each probe asserts OOS placement with `heap_recdes_contains_oos` before it checks data.

## Testcase PRs

Both linked TC PRs exist and change no files.

| Repository | PR | Head | Changed files | `cubrid-tc-rules-check --pr 9031 --base origin/develop --fetch` |
|---|---|---|---|---|
| `CUBRID/cubrid-testcases` | [#4831](https://github.com/CUBRID/cubrid-testcases/pull/4831) (draft) | `ad37678b1e` | 0 | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped`, exit 0 |
| `CUBRID/cubrid-testcases-private-ex` | [#5561](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5561) (draft) | `5251623751` | 0 | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped`, exit 0 |

Checker output (both repos):

```
cubrid-tc-rules-check origin/tc/pr-9031 (ad37678b1e) vs origin/develop (merge-base 778d1baef7)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
cubrid-tc-rules-check origin/tc/pr-9031 (5251623751) vs origin/develop (merge-base 59196bceee)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

The rulebooks (`sql/AGENTS.md` and `sql/rules/*.md`; `shell/AGENTS.md` and `shell/rules/*.md`) were read. With no TC file added or changed, there is no label, Coverage line, placement or known wrong result to judge, and no rulebook breach.

No TC change is required. The PR is a read-path performance refactor with unchanged SQL results, and it is covered by the engine's GoogleTest OOS tests. Each TC branch is 5–6 commits behind its develop and 3 ahead, all sync merges with no file changes. Keep both TC PRs open until the final merge handoff (`/cubrid-pr-merge`).

## Coverage

All 8 changed paths have a primary owner.

| Path / invariant | Reviewer (model) | Result |
|---|---|---|
| `heap_attrinfo.h`, `heap_file.h`, `heap_file.c` (buffer ownership, zero-copy decode, VARBIT kernel, dispatch) | Systems (opus); Concurrency (sonnet) for consumers | No defect; P3-1, P3-2, P3-4 |
| `heap_oos.cpp`, `heap_oos.hpp`, `heap_oos_value_ref.hpp` (grouped decoder, thresholds, slot preparation) | Storage (sonnet); Systems (opus) for Q2 | No defect; P3-3, P3-5 |
| `oos_file.cpp` (`oos_read_many_impl` small and large) | Storage (sonnet) | No defect |
| `test_oos_sql_crud.cpp` | Concurrency (sonnet); coordinator ran it | Pass; gaps P3-3, P3-4 |
| Q1, borrowed-value lifetime | Systems (opus) and Concurrency (sonnet), independent; coordinator probes | Cleared (level 4, tested conditions) |
| Q2, thresholds | Systems (opus) and Storage (sonnet), independent; coordinator probe C | Cleared (level 4) |
| Thread ownership, parallel scan | Concurrency (sonnet) | Not shared (level 3) |
| Recovery, HA | Concurrency (sonnet) | Not applicable: read path only |
| TC PRs | Coordinator | No TC change; checker PASS |

Coverage limits:
- The concurrency reviewer did not individually inspect a few consumers it believes read and then use at once: `locator_sr.c` near 12972 and 16329, `query_opfunc.c:8034`, `serial.c`, `catalog_class.c`, and dblink catalog reads. The systems reviewer covered `sp_code.cpp` and catalog/serial reads as integer or immediate reads.
- No ASAN run.

Dropped candidates by reviewer:
- **Storage:** 11 hypotheses rejected with evidence.
- **Systems:** 10 rejected.
- **Concurrency:** 11 rejected. O1 cleared by probes. O2 and O4 recorded as notes.
- Duplicates merged: S-1, SYS-1 and O3 into P3-1; S-2 into P3-3.

## Budget

- **Mode:** bounded. No absolute budget was given and no hard cap was enforced.
- **Agents:** 3 initial reviewers (opus, sonnet, sonnet), each with a target of about 45 minutes. No retries, no extra specialists.
- **Measured usage (subagent token totals the harness reported):** systems about 250k, storage about 296k, concurrency about 99k. Coordinator usage was not measured.
- **Duration:** about 14–18 minutes each. All three stayed within their targets.
- **Coordinator reservation:** used for two builds, the unit-test runs, the probe worktree, adjudication and publication.

## Approval

This is a self-review: the authenticated account is the PR author. No formal GitHub review was submitted; the Korean summary comment is the only GitHub write.
