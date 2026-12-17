# Code review: CUBRID/cubrid#9236 (CBRD-28387) and CUBRID/cubrid-testcases-private-ex#5829

Goal: a full first review of the engine PR "Clear the bytes of an XASL stream that serialization does not write, in every build" and of its shell testcase. vimkim is the assigned reviewer; the author is YeunjunLee.

**Result: no confirmed defect in either PR.** For the streams the catalog stores (partition expression, function index, filtered index), every byte the serializer does not write is now zero in a release build. A release build without the fix fails the new TC at checks 2 and 4, and a release build with the fix passes it. The added clearing costs +0.17% user instructions on a prepare-heavy workload with large IN lists, and nothing measurable elsewhere. None of the CI failures at this head come from these PRs.

| | Engine #9236 | TC #5829 |
|---|---|---|
| Reviewed head | `61758f91f4eccc86f2f3a1cdc723f94f0b9140cf` | `5ab65d4590cc0ddb7d3a5877acc1c7ebd62cbeb5` |
| Base | develop `acb33166b325e23b8fbfaec92b6f6282c7fafa2f`, merge-base `89c0e7a6e231a33a5b7469ef7a01f58ef52d5ead` | develop `6ba22ad522b599780c479fb3febfc070571871c4` |
| Verdict | `no-confirmed-findings` | `no-confirmed-findings` |
| Findings | P0 0, P1 0, P2 0, P3 0; 2 minor notes (non-blocking) | P0 0, P1 0, P2 0, P3 0; 3 minor notes (non-blocking) |
| Follow-up review required | no | no |

Comparison: `git diff 89c0e7a6e231a33a5b7469ef7a01f58ef52d5ead 61758f91f4eccc86f2f3a1cdc723f94f0b9140cf` changes only `src/query/xasl_to_stream.c` (+83/-59). The TC PR adds only `shell/_06_issues/_26_2h/cbrd_28387/cases/cbrd_28387.sh` (+186).

Artifact paths such as `evidence/...`, `reviewer-*/...` and `/home/vimkim/tk/...` refer to the local review run directory (`~/.local/state/pr-review-batch/2026-12-17/r-9236/`) and testkit attempts. The numbers this report relies on are quoted inline.

## What changed

- [`xts_reserve_location_in_stream ()`](https://github.com/CUBRID/cubrid/blob/61758f91f4eccc86f2f3a1cdc723f94f0b9140cf/src/query/xasl_to_stream.c#L9351-L9353) zeroes every byte it reserves, in every build. Before the fix, only a debug build zeroed them, and only the alignment padding.
- The 26 `xts_save_*` functions that pack an item into a temporary buffer (stack `OR_ALIGNED_BUF`, or `malloc`) zero that buffer before packing. They then copy the whole `size` into the stream.
- The debug-only clears in `xts_map_xasl_to_stream ()`, `xts_save_regu_variable ()` and `xts_save_xasl_node ()` are removed, as is the tail clear in `xts_save_arith_type ()`. The new clears cover them.
- [`xts_process_indx_info ()`](https://github.com/CUBRID/cubrid/blob/61758f91f4eccc86f2f3a1cdc723f94f0b9140cf/src/query/xasl_to_stream.c#L5380-L5384) now writes the two dummy ints for an index without index skip scan in every build.

## Answers to the review questions

### Q1. Does the change reach every byte serialization leaves unwritten? Is any clear wrong?

For the streams stored in the catalog: **yes, and no clear is wrong.** Two reviewers (opus and sonnet) answered this independently and reached the same result.

- **The reserve clear covers every stream byte before any writer touches it.**
  - `xts_Free_offset_in_stream` changes in only one place, right after the new `memset` with the same aligned size (`xasl_to_stream.c:9353-9355`).
  - The clear runs after the `malloc`/`realloc` NULL check. It indexes the current `xts_Stream_buffer`, so a moved buffer is handled.
  - Reserved regions never overlap, and parents write only into regions they already reserved. So a clear never lands on packed data.
  - The spare capacity that `realloc` adds beyond the free offset is never returned. All three map functions return `xts_Free_offset_in_stream` as the stream size (lines 403, 473, 541).
- **The 26 temp-buffer savers clear the buffer they copy.** A scripted audit found that all 26 call `memset (buf_p, 0, size)` after the stack-or-`malloc` choice and before `xts_process_*`, with the same `size` as the `memcpy` (`reviewer-systems/audit_save.out`, `reviewer-storage/coverage-check.txt`). The stack path holds only when `size <= OR_ALIGNED_BUF_SIZE (a_buf)`, so the `memset` stays in bounds.
- **What the catalog stores is exactly the serialized length.**
  - Function index and partition expression go through `xts_map_func_pred_to_stream ()` (`execute_schema.c:16957`, stored at `:17757` and `class_object.c:8492`).
  - Filtered index goes through `xts_map_filter_pred_to_stream ()` (`execute_schema.c:3656`, `:17357`, stored at `class_object.c:903`).
- **The temporary buffers outside the 26 functions write their full size.** These are `xts_save_upddel_class_info_array`, `xts_save_update_assignment_array` and `xts_save_odku_info`. Each one's size counts `PTR_SIZE` per offset, and [`PTR_SIZE` is `OR_INT_SIZE`](https://github.com/CUBRID/cubrid/blob/61758f91f4eccc86f2f3a1cdc723f94f0b9140cf/src/query/xasl_to_stream.c#L52), which is the 4 bytes that `or_pack_int` writes. The storage reviewer claimed 8–24 unwritten bytes per call, but that rested on `PTR_SIZE` being 8; the coordinator rejected it.
- **Probe (level 4).** The systems reviewer compiled the production reserve function with release flags and ran 560 reservations through `malloc`/`realloc` under `MALLOC_PERTURB_=90`. Head: 0 nonzero bytes in the stream. Base: 18743 (`reviewer-systems/probe_reserve_run_head.txt`, `probe_reserve_run_base.txt`).
- **End to end (level 5).** See [Q4](#q4-does-the-testcase-fail-without-the-fix-and-pass-with-it): no catalog record holds the fill after the DDLs on a release build with the fix.

What the change does **not** reach (minor note E-1): bytes inside the CBRD-27361 program images (`xts_save_scan_pred_image`, `xts_save_valptr_prog_image`, `xts_save_agg_prog_image`) and inside the packer block of `xts_save_packable_object`.
- Each copies a `malloc` buffer that its own packer filled with `PTR_ALIGN` skips, which write nothing in a release build.
- These appear only in query XASL streams. The image savers return early for index streams (`xts_Index_stream`, lines 2454, 2499, 2540).
- Query streams go to the server's in-memory XASL cache and never reach a data volume or the log. The TDE leak the issue describes does not apply to them.
- Only the PR title's "every byte … in every build" overstates the reach.

### Q2. Is the reader unaffected?

**Yes.**
- The stream layout and every size are unchanged. The two dummy index-info ints were already counted by `xts_sizeof_indx_info ()` (lines 7811-7812), and a debug build already wrote them.
- `stx_build_indx_info ()` reads them only when `use_iss` is set ([stream_to_xasl.c:6469](https://github.com/CUBRID/cubrid/blob/61758f91f4eccc86f2f3a1cdc723f94f0b9140cf/src/query/stream_to_xasl.c#L6469)). The index info is a standalone item restored by offset (one save/restore pair), so nothing follows it inline.
- No code hashes or compares stream bytes. The XASL cache key is the SHA1 of the SQL text, and constraints compare `pred_string`.

### Q3. What does the clearing cost in a release build when a query is prepared?

**Negligible. Measured with release builds of base and head** on the same host, in SA mode, with a fresh database each, alternating base and head, three runs each. `perf stat -e instructions:u,task-clock` gave these medians (`evidence/bench/stat.txt`, `stat-summary.txt`):

| Workload (distinct SQL texts, so every statement is prepared) | instructions:u base | head | delta | task-clock delta |
|---|---|---|---|---|
| 200 SELECTs, each with an IN list of 2000 ints | 15.041 G | 15.066 G | **+0.17%** | -4.5% (noise) |
| 3000 small SELECTs | 3.008 G | 2.995 G | -0.42% | +2.5% (noise) |
| 100 INSERTs of 200 rows each, then DELETE | 4.125 G | 4.116 G | -0.21% | +2.1% (noise) |

- On the IN-list workload, a `perf record` of the head attributes 2.31% of samples to `xts_map_xasl_to_stream ()`. Of those, `memset` is the leaf in 9 of 9332 samples (0.10% of the whole run), 6 of them called from `xts_reserve_location_in_stream ()` (`evidence/bench/perf_head_big_in.summary.txt`).
- Parsing, `pt_compile` and the server-side unpack `stx_map_stream_to_xasl ()` (4.25%) each cost more than all of serialization.
- The wall-clock ABBA timings were bimodal for both builds on this loaded host (load average 21-60). They are kept in `evidence/bench/abba.txt` but are not used as evidence.
- The storage reviewer's model (0.3-1% of a prepare, about 0.1-0.2 ms per MB of stream) is consistent with the measurement.

### Q4. Does the testcase fail without the fix and pass with it?

**Yes on a release build.** It does not depend on the build type of the host, but CI cannot catch a regression with it.

Runs used the native cubrid-testkit focused runner, with containment and a copied CTP. CTP is `3c2e9919`, 22 commits behind develop; the `init.sh` helpers the TC uses are present.

| Build | Attempts | Result | Evidence |
|---|---|---|---|
| head `61758f91` release | 3 | 3/3 pass; checks 1-6 OK | `/home/vimkim/tk/r9236-head-{1,2,3}/verify.txt` |
| merge-base `89c0e7a6` release (no fix) | 2 | NOK at check 2 (`_db_partition=4 heap_192=4`) and check 4 (`heap_192=1`); checks 1, 3, 5, 6 OK | `/home/vimkim/tk/r9236-base-1/`, `r9236-base-2/` |

- This confirms the author's release results.
- **gha-ci runs `test_shell` on an optdebug build** (`.github/workflows/gha-ci.yml:150`, `"build_mode": "debug"`). There `PTR_ALIGN` and the old `#if !defined(NDEBUG)` blocks already zeroed these bytes. So the TC passes in CI with or without the fix (minor note T-1).
  - This is inherent to the bug: a debug build has no unwritten bytes to find.
  - Only a release-build run, such as a QA regression on release, guards against a regression.
- **Host dependence.**
  - The TC relies on glibc `MALLOC_PERTURB_` and the `glibc.malloc.tcache_count` tunable. On the CI pod (Rocky 8.10, glibc 2.28) and on glibc 2.34 the tunable works: 0 of 20000 blocks stay unfilled, against 15993 without the tunable (`reviewer-tc-ci/probe/probe-malloc-results.txt`).
  - On a glibc without tcache (2.17), `MALLOC_PERTURB_` alone suffices.
  - A misspelled tunable would be silently ignored and only weaken the TC. It cannot cause a false NOK.
- **Parser.** The awk parser matches the `diagdb -d 9 --dump-records` formats at the pinned head (`heap_file.c:20140`, `file_print_name_of_class`, `spage_dump_record`). It worked on the CI pod: `cbrd_28387` passed in shard 36 of run [49478127709](https://github.com/CUBRID/cubrid/actions/runs/49478127709). That pass also proves the `_db_class` precheck parsed a real dump.

### Q5. Are any of the CI failures at this head caused by these PRs?

**No.** Evidence is gha-ci run [49478127709](https://github.com/CUBRID/cubrid/actions/runs/49478127709) at `61758f91`, with no develop merge. The coordinator replayed `cubrid-tc-health pr 9236 --head 61758f91…` (`evidence/tc-health-replay.txt`): 10 failed TCs, 0 suspected new, 3 `fix_available_rebase`, 7 `lax_flaky`.

| Job | Failed | Attribution |
|---|---|---|
| test_shell | `cbrd_28272`, `cbrd_28783`, `cbrd_28812` | Engine/TC skew. Their engine fixes merged into develop on 2026-12-15 (#8979, #9082, #9187), after this head forked. They fail the same way on other PRs. |
| test_shell | `bug_xdbms913` | lax flaky (7F / 1327P over 7 PRs) |
| test_sql | `cbrd_27731_subquery`, `cbrd_27896`, `cbrd_28116`, `cbrd_28684`, `cbrd_26707`, `cbrd_28076` | Skew with develop answers that came with #8941 and #9084. The diffs are rewritten-query, plan and NEXT_VALUE text. |
| test_sql_by_cci | 63 = the 57 shared failures plus the same 6 | known job rule `sql-by-cci-every-branch-20270108` |
| Check TC PRs | now **pass** | It failed on 2026-12-15 while the TC PRs were open. A re-run on 2026-12-17T01:19Z passed (bot comment "TC Merge Gate — Merge Allowed") (`evidence/pr-checks-now.txt`). |

Merging develop into the PR branch would remove the skew failures. No CI was triggered in this review.

## Minor notes (non-blocking)

Engine #9236:
- **E-1. The PR title and description overstate the reach.** "In every build" and "every byte" should be narrowed to "the streams stored in the catalog", or the remaining query-stream sources should be cleared: the `expr_image_write` buffer in `expr_compile.c` and the packer block of `xts_save_packable_object`. Those bytes reach only the in-memory XASL cache, not disk. A separate issue fits if they are to be cleared.
- **E-2. The description counts 26 functions, but only 21 are live.** Five of them (`xts_save_merge_list_info`, `xts_save_ls_merge_info`, `xts_save_update_info`, `xts_save_delete_info`, `xts_save_insert_info`) sit in the `#if 0` block at lines 2062-2412.

TC #5829:
- **T-1. CI cannot detect a regression with this TC.** gha-ci runs shell TCs on optdebug, where the TC passes without the fix. A sentence in the TC description already says this. The engine PR text could add that only a release-build regression run guards the fix.
- **T-2. The byte match is not byte-aligned.** `rec ~ /A5A5A5A5/` matches a concatenated hex string, so hex such as `6A 5A 5A 5A 50` also matches. A false NOK is unlikely with real catalog data. `/^(..)*A5A5A5A5/` would align the match.
- **T-3. The TC PR body has no run table.** shell/AGENTS.md asks for the with-fix and without-fix results in the TC PR. They are in the engine PR body only.

## Pre-existing issues seen during the review (not caused by this PR)

Each of these is source-level (evidence level 3), not replayed, and in code that this PR does not change. A separate issue is suggested; they do not affect the verdict.

- **X-1. Stale pointer across `realloc` in `xts_save_upddel_class_info ()`** ([xasl_to_stream.c:4106-4114](https://github.com/CUBRID/cubrid/blob/61758f91f4eccc86f2f3a1cdc723f94f0b9140cf/src/query/xasl_to_stream.c#L4106-L4114)).
  - `p = &xts_Stream_buffer[offset]` is held while each loop pass calls `xts_save_int_array ()`, whose reserve can `realloc` the stream.
  - If the buffer moves, `or_pack_int (p, …)` writes into freed memory, and the stream keeps 0 offsets. Before this PR the stream kept leftover bytes instead.
  - It is reachable by UPDATE or DELETE on a class with LOB attributes when the stream grows inside that loop. Both reviewers found it independently.
- **X-2. Unchecked dereference on the failure path.** `xts_map_func_pred_to_stream ()` calls `or_unpack_int (*xasl_stream, &test)` on its failure path, where `*xasl_stream` can be NULL (line 550).
- **X-3. A malloc failure becomes a packed offset.** `xts_save_upddel_class_info_array ()` and `xts_save_update_assignment_array ()` return `ER_OUT_OF_VIRTUAL_MEMORY` (-3) on `malloc` failure, but their callers check only `ER_FAILED` (-1).

## Safety facts and effects outside the diff

| Effect | Fact that makes it safe | Owner | Evidence | Level |
|---|---|---|---|---|
| Catalog records now hold zeros where they held leftover memory | The stored length equals `xts_Free_offset_in_stream`, and the reader never reads unwritten bytes | systems, storage | source, plus TC on release | 5 |
| Stream layout seen by `stx_*` | Sizes are unchanged; the dummy ints were already counted and were already written by debug builds | systems | source | 3 |
| Streams already in existing catalogs | They are unchanged and still read the same way, because the reader never reads those bytes. The PR does not rewrite them, as its description says. | coordinator | source | 3 |
| Prepare latency | Two `memset`s per item, linear in stream size | coordinator | perf stat and perf record | 4 |
| HA, recovery, concurrency | No log record, lock, latch, thread or format change. The serializer runs in the client and is single-threaded. | coordinator | source | 3 |

No material unproven safety fact remains.

## Coverage and verification

Per-path coverage is in [code-review-pr9236-coverage.md](code-review-pr9236-coverage.md). Checks the coordinator ran:

| Check | Command or identity | Result | Artifact |
|---|---|---|---|
| Release build, head | `just preset-release-gcc; just configure-build-and-install` (12 jobs), worktree `CBRD-28387` | pass | `evidence/build-head-release.log` |
| Release build, merge-base | detached worktree at `89c0e7a6`, same preset | pass. The first try failed while linking `cub_manager` against the host's libevent (`sysctl`) after the cubridmanager submodule was initialized; this is an environment issue, so the submodule was deinitialized, as in the head worktree. | `evidence/build-base-release.log` |
| TC cbrd_28387 @ `5ab65d45` | native cubrid-testkit, contained | head 3/3 pass; base 2 runs NOK at 2 and 4 | `/home/vimkim/tk/r9236-*` |
| Prepare cost | `perf stat -e instructions:u,task-clock` (3 runs each), `perf record` | +0.17% on large IN lists, otherwise noise | `evidence/bench/` |
| CI attribution | `cubrid-tc-health pr 9236 --head 61758f91…`, `gh pr checks` | all PR-unrelated | `evidence/tc-health-replay.txt`, `evidence/pr-checks-now.txt` |
| Reviewer probes | reserve probe, awk audit, `-fsyntax-only` release and debug, malloc probe on glibc 2.28/2.34, awk parser probe | as reported | `reviewer-*/` |

Not run:
- a debug-build TC run; CI already ran it on optdebug and it passed at shard 36;
- client-server mode;
- ASAN or valgrind;
- a replay of the pre-existing issues X-1 to X-3.

## Budget accounting

- Mode: bounded. No hard cap was enforced.
- Agents: three in-process reviewers with no retries: systems (opus, about 9 minutes), storage (sonnet, about 12 minutes), tc-ci (sonnet, about 20 minutes).
- The coordinator ran the builds, TC runs, benchmarks and adjudication.
- Per-agent token use is in the harness (about 175k, 229k and 372k subagent tokens). Account-wide usage cannot be attributed, because other sessions were active.
- Targets: each reviewer finished within its 35-45 minute target.
