# Code review: CUBRID/cubrid#9031 (CBRD-28064) at `c3441ea94d` (attempt 2)

- **PR:** [CUBRID/cubrid#9031](https://github.com/CUBRID/cubrid/pull/9031), "[CBRD-28064] Reuse OOS read buffers and reduce per-value read cost" (Draft, author `vimkim`, base `develop`)
- **JIRA:** [CBRD-28064](https://jira.cubrid.org/browse/CBRD-28064)
- **Review goal:** the `cubrid-pr-flow` self-review gate for the pinned head (attempt 2). Verify the round-1 items are addressed, check the incremental commit for regressions, and confirm the full PR still has no blocking defect.
- **Snapshot (2026-12-08 KST):**
  - base `aeca2712b364e972b336a076d73a25eb12293c04`
  - head `c3441ea94df31662345175c579220b9549e1f4d8`
  - merge-base `e228a2a9d0342c4c0c04950932300f467a1d3a5c`
  - previous reviewed head `576206120b9ae666ee7b486a01ca03c8ace06dcb` ([round-1 report](pr-9031-review.md))
  - Incremental: `git diff 576206120b9ae666ee7b486a01ca03c8ace06dcb c3441ea94df31662345175c579220b9549e1f4d8`. 3 files, +178/-51, sha256 `e372f8cd…f688e2`. One commit, `c3441ea94d` "[CBRD-28064] Address Greptile and self-review feedback".
  - Full: `git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c c3441ea94df31662345175c579220b9549e1f4d8`. 8 files, +1108/-265, sha256 `c4e5a4c9…a240e707`.
  - The base and head were rechecked just before publication and had not changed.
- **Reviewer:** `cubrid-code-review` (coordinator plus 2 specialist subagents)

## Verdict

**`no-confirmed-findings`.** **Follow-up review required: no.**

The review found no confirmed P0, P1 or P2 defect within the inspected scope. The incremental commit fixes or documents all five round-1 minor findings. The only new item is a P3 introduced by the new exact-size retry: when the retry succeeds, it leaves a stale `ER_OUT_OF_VIRTUAL_MEMORY` set (m-1). It was reproduced against the production function and only affects error bookkeeping under memory pressure. Neither reviewer found a valid value that the head now rejects or decodes differently, nor a new leak or dangling pointer.

Coordinator checks at the pinned head:

- A debug build.
- 7 OOS unit-test binaries (75 tests), including the rewritten `ReusedOosBufferCleansUpAfterError` and the new `TruncatedAndOverflowVarbitSetsError`.
- The two round-1 SQL probes, with output identical to round 1, plus two new VARBIT probes.
- Replays of both reviewers' probes.
- A static analysis run.

None showed wrong behavior on valid data.

A zero-finding result does not guarantee that the PR is safe to merge. CI and the TC Merge Gate are judged separately.

## Round-1 items

| Round-1 item | Change in `c3441ea94d` | Status |
|---|---|---|
| M-1: unbounded doubling, no exact-size retry, buffers kept at high-water mark | [`heap_attrvalue_ensure_oos_buf`](https://github.com/CUBRID/cubrid/blob/c3441ea94df31662345175c579220b9549e1f4d8/src/storage/heap_file.c#L12504-L12549) doubles only while `needed_size < 1 MiB` and caps the doubled size at 1 MiB. At 1 MiB and above it allocates exactly `needed_size`. If the doubled allocation fails, it retries once at `needed_size`. | Doubling and retry fixed. The new retry causes m-1. Retention is unchanged and carried as m-2. |
| M-2: `BITS_TO_BYTES` overflow on corrupt VARBIT length | [`heap_attr_readval_varbit`](https://github.com/CUBRID/cubrid/blob/c3441ea94df31662345175c579220b9549e1f4d8/src/storage/heap_file.c#L12744-L12800) rejects `bit_len > DB_MAX_VARBIT_PRECISION` before `BITS_TO_BYTES`, and every rejection now calls `er_set (ER_TF_BUFFER_UNDERFLOW)`. This also covers Greptile's P2 about returning `ER_FAILED` with no error set. | Fixed |
| M-3: `can_skip_clear` keyed on the attrepr type | [`heap_attrvalue_can_skip_clear`](https://github.com/CUBRID/cubrid/blob/c3441ea94df31662345175c579220b9549e1f4d8/src/query/heap_attrinfo.h#L128) also requires the stored `DB_VALUE` type to equal `expected_attrepr->type`. | Fixed |
| M-4: OOS collections borrow `oos_buf` | The `oos_buf` field comment now states the borrow contract for strings, bit strings and collection `disk_set` pointers. | Documented |
| M-5: stale comments, dead `!copy_raw` guard | The `copy_raw` parameter is removed and the comments in `transform_to_dbvalue`, `heap_attrinfo_set` and `heap_attrinfo_set_converted` are updated. | Fixed |

Greptile's second P2 asked for a test where the failure happens after `heap_attrvalue_ensure_oos_buf`. The rewritten test now corrupts only the identity stamp, so the read fails at the stamp check, after `ensure_oos_buf` (see the checks section).

## Confirmed findings

None at P0, P1 or P2.

## Minor findings (non-blocking)

- **m-1 (P3, introduced by `c3441ea94d`, reproduced): a successful exact-size retry leaves a stale error set.**
  - **What happens:** in [`heap_attrvalue_ensure_oos_buf`](https://github.com/CUBRID/cubrid/blob/c3441ea94df31662345175c579220b9549e1f4d8/src/storage/heap_file.c#L12531-L12541), when the doubled `db_private_alloc` fails, the allocator has already called `er_set (ER_OUT_OF_VIRTUAL_MEMORY)` ([`lea_heap.c:346`](https://github.com/CUBRID/cubrid/blob/c3441ea94df31662345175c579220b9549e1f4d8/src/heaplayers/lea_heap.c#L346), and [`memory_alloc.c:470`](https://github.com/CUBRID/cubrid/blob/c3441ea94df31662345175c579220b9549e1f4d8/src/base/memory_alloc.c#L470) for the malloc fallback). If the retry at `needed_size` then succeeds, the function returns `NO_ERROR` with that error still on the thread's error stack.
  - **When:** only when a doubled allocation of at most 1 MiB fails and the smaller one succeeds.
  - **Effect:** an extra server-log line, and possibly a wrong error code later. A later `er_errid () < 0` check could report an error for a statement that succeeded. Results and memory are not affected.
  - **Evidence:** both reviewers found it independently. The systems reviewer's probe calls the production function in `libcubridsa` built at the head (SA workspace allocator) and injects the allocation failure with `RLIMIT_AS`. The coordinator replayed it:
    ```
    RETRY-SUCCESS (slack=720896): rc=0 cap=700000 (exact needed=700000) state=2  er_errid AFTER SUCCESS = -3 (ER_OUT_OF_VIRTUAL_MEMORY=-3)
    ```
    The server-mode allocator path (`hl_lea_alloc`) has the same `er_set`; it was confirmed from source.
  - **Suggested fixes:**
    - Drop the retry. The 1 MiB cap already limits how much extra a doubled buffer can take.
    - Or wrap the first attempt in `er_stack_push ()` / `er_stack_pop ()`.
    - Or free the old buffer before allocating the new one. Its contents are dead, and this also lowers the growth peak in m-2.
- **m-2 (P3, design note, carried from M-1; source-only): buffer retention.**
  - Each OOS column slot keeps its largest buffer until `heap_attrinfo_end`. The base freed its copy every row.
  - When the buffer grows, the old buffer is freed only after the new one is allocated, so for a moment both are held.
  - The worst case is the largest OOS value per column, per live attr cache, and per parallel worker.
  - Not measured.
- **m-3 (P3, test strength): the new tests do not check some of what their comments claim.**
  - `ReusedOosBufferCleansUpAfterError` does not assert `oos_buf_cap`, so it infers rather than checks that the first failure grows the buffer and the second reuses it. The reviewer's capacity trace (4008, then 12008, then 24016) shows both happen.
  - It also does not check that the 4-column case takes the grouped path.
  - `TruncatedAndOverflowVarbitSetsError` does not check the slot state after the inline failure. The final valid re-read covers recovery.
- **m-4 (P3, comment wording):**
  - The `copy = false` comment at [`heap_file.c:12609`](https://github.com/CUBRID/cubrid/blob/c3441ea94df31662345175c579220b9549e1f4d8/src/storage/heap_file.c#L12609) leaves out catalog default values. Those borrow `last_attrepr->default_value`, which lives until `heap_attrinfo_end` or recache.
  - In the `heap_attrinfo_set_converted` header, "(including HEAP_ATTRVALUE::oos_buf) ... is copied first" reads as if code copies `oos_buf` values. It is a caller contract. No such copy is needed, because ODKU and MVCC re-evaluation clear the target cache before `set_converted`, and the force path re-reads only UNINIT slots.

## Safety facts checked in the incremental commit

- **`can_skip_clear` only gets stricter.** The new type condition adds one more way to return false, so it can only turn a skip into a `pr_clear_value` call. It is evaluated after the state is checked to be `HEAP_READ_ATTRVALUE`. Only four sites set that state, all after writing `dbvalue`, so the condition never reads an uninitialized value.
  - For every type that can skip, decoded values (kernels, `db_make_*` readers, and `db_value_domain_init` for NULL) carry `attrepr->type`, so the hot path still skips.
  - An extra clear frees only when `need_clear` is set. The slot is then overwritten or marked UNINIT.
- **Removing `copy_raw` changes no behavior.** At `576206120b`, `heap_attrvalue_transform_to_dbvalue` had two call sites, one passing the literal `false` and one passing a local that was only ever assigned `false` (`git grep` proof in the lifetime reviewer's report).
  - The VARBIT kernel is the only fast path that can see OOS data. It is called with `size = oos_len >= 1` and keeps its reads within that length.
- **No valid VARBIT value changes.**
  - The removed `size >= 0 && size < 1` check was dead code, because `size == 0` returns earlier.
  - The new `bit_len > DB_MAX_VARBIT_PRECISION` (`0x3fffffff`) check cannot reject a value that can be stored, because domain precision is capped at that value.
  - Probe results:
    - 308 valid cases plus the boundary cases `0x3ffffffe` and `0x3fffffff` match the production generic reader (`tp_VarBit.data_readval`), with 0 field differences.
    - In 46,320 fuzzed cases under ASAN, every case the old kernel accepted and the new one rejects has `bit_len` outside `[0, 0x3fffffff]`.
    - No case goes the other way, and there are no out-of-bounds reports.
  - The error code and argument count match message 313 (no arguments).
  - On error the kernel leaves its output untouched, and the caller marks the slot UNINIT.
- **The buffer arithmetic is sound.**
  - A 180-case sweep of the production function confirms `cap >= needed`, the expected capacity, the same buffer when no growth is needed, and an UNINIT slot with no error.
  - A separate 5,899-case arithmetic model found no overflow.
  - When the final allocation fails, the old buffer and its capacity are kept (owned by the slot and freed at `heap_attrinfo_end`), and the slot is UNINIT.
- **The lifetime analysis from round 1 still holds.** The incremental commit changes no consumer of borrowed OOS values. The updated comments match the actual free sites: growth inside the next OOS read on the slot, and `heap_attrinfo_end`.

## Shared challenge

Both reviewers answered the same question independently: does the incremental diff reject or decode differently any valid VARBIT or OOS value that `576206120b` accepted, or introduce a leak or dangling pointer?

- **Lifetime reviewer (opus): no.** Evidence was a source trace plus a 5,899-pair capacity model.
- **Systems reviewer (sonnet): no.** Evidence was the production-function sweep, VARBIT equivalence and fuzz probes, and failure injection.

Both independently flagged the stale error after a successful retry (m-1).

## Checks run

| Check | Result |
|---|---|
| Debug build (`debug_gcc`, `ninja -k 0`) | Every target the PR touches builds. `test_oos_vacuum_server` and `test_oos_real_vacuum_server` fail with a `heap_alloc_new_pages` argument-count mismatch that already exists on develop and is not caused by this PR (same as round 1). |
| OOS unit tests (7 binaries) | 75/75 pass: `test_oos_sql_crud` 19/19 (including `ReusedOosBufferCleansUpAfterError` and `TruncatedAndOverflowVarbitSetsError`), `update_delete` 7/7, `boundary` 12/12, `visible_version` 4/4, `bigone` 4/4, `test_oos` 21/21, `boundaries` 8/8 |
| SQL probes P1 and P3 from round 1 (multi-row ODKU sharing OOS values; OOS `SEQUENCE` nested-loop join) | Output identical to round 1 apart from timings |
| New SQL probe P4 (VARBIT inline and OOS, 0 bits to 2.4 Mbit, NULL, header boundary at 248 and 256 bits, OOS self-join) | All bit lengths, hex prefixes and the join match the inserted values. In one statement, `REPEAT(X'77', 600000)` stored NULL. |
| New SQL probe P5 | `REPEAT(X'77', 600000)` is NULL on its own, before any storage: it produces a hex string over the 1 MB string limit. So the NULL in P4 is not a storage defect. A 500 KB OOS update reads back 4,000,000 bits and matches in a WHERE comparison. |
| Coordinator replay of the reviewers' probes | `ensure_probe`: 180 cases, 0 mismatches, and stale-error injection reproduced. `varbit_probe`: `A: cases=308 rc_mismatch=0 field_diffs=0`, `C: ... old_err&&head_ok=0 both_ok_value_diff=0`. |
| `cubrid-static-check 576206120b c3441ea94d` | 0 new cppcheck, clang-tidy or clone findings, and no complexity flag |
| `cubrid-static-check aeca2712 c3441ea94d` (full PR) | 0 new cppcheck, clang-tidy or clone findings. The 3 complexity flags are the same as round 1: `heap_attrvalue_resolve_plan` +6, `heap_oos_read_grouped_payloads` +6, and the new `heap_oos_grouped_decoder::decode_attr` at CCN 18. |

## Testcase PRs

| TC PR | Head | Changed files | `cubrid-tc-rules-check` |
|---|---|---|---|
| [CUBRID/cubrid-testcases#4831](https://github.com/CUBRID/cubrid-testcases/pull/4831) (`tc/pr-9031` → `develop`) | `0da23c8ee9` | 0 | PASS: 0 errors, 0 warnings, 0 TC files (exit 0) |
| [CUBRID/cubrid-testcases-private-ex#5561](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5561) (`tc/pr-9031` → `develop`) | `0b6bb33819` | 0 | PASS: 0 errors, 1 warning, 0 TC files (exit 0). The warning is `rulebook-missing`, because this repo has a shell rulebook and no `sql/rules/writing-rules.md`. |

Checker output:

```
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 9031 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9031 (0da23c8ee9) vs origin/develop (merge-base bbf7e68f84)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/develop --pr 9031 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9031 (0b6bb33819) vs origin/develop (merge-base ec88118bf4)
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

- **Rulebooks read** (at `origin/develop`): `sql/AGENTS.md`, `sql/rules/test-perspectives.md` and `sql/rules/writing-rules.md` of `cubrid-testcases`, and `shell/AGENTS.md` and `shell/rules/{test-perspectives,writing-rules}.md` of `cubrid-testcases-private-ex`.
- **Nothing to judge beyond the checker.** Both TC PRs change no file, so there is no label, Coverage line, bug path, placement, file split, comment premise or known wrong result to check.
- **No TC change is needed.**
  - The engine change is a read-path refactor with no change in SQL-visible behavior.
  - Its unit tests are under `unit_tests/oos/`.
  - Existing OOS SQL and shell TCs cover the read path in CI.
- **TC PRs stay open.** Both rulebooks say to close an unchanged Draft TC PR. The maintainer's policy overrides that: both TC PRs stay open until the final merge handoff (`/cubrid-pr-merge`). The rulebook also requires replacing the Draft TC PR title before merge; that is outside this code review.

## Coverage

| Path or invariant | Owner | Result |
|---|---|---|
| `src/query/heap_attrinfo.h`: `oos_buf` comment and the `can_skip_clear` type condition | lifetime (opus), cross-checked by systems | Done. Stricter only, with no uninitialized read. |
| `src/storage/heap_file.c` `heap_attrvalue_ensure_oos_buf` (cap and retry) | systems (sonnet), cross-checked by lifetime | Done. m-1 and m-2. |
| `src/storage/heap_file.c` `heap_attr_readval_varbit` | systems, and both seats via the shared question | Done. Equivalent on valid data. |
| `src/storage/heap_file.c`: `copy_raw` removal in transform, `read_oos` and `read` | lifetime | Done. No behavior change. |
| `src/storage/heap_file.c` comment updates (`set`, `set_converted`) | lifetime | Done. m-4. |
| `unit_tests/oos/sql/test_oos_sql_crud.cpp` | systems (logic) and coordinator (run) | Done. 19/19 pass; m-3. |
| Rest of the full PR (unchanged since round 1) | round-1 reviewers | Carried from the [round-1 report](pr-9031-review.md). Rebuilt and retested at this head. |
| Recovery (WAL, undo/redo, vacuum) | Not applicable | Read path only, with no log record or on-disk format change |
| HA (replication, log stream) | Not applicable | No log production or record format change |
| TC PRs #4831 and #5561 | coordinator | 0 changed files, checker PASS on both |

**Not covered:**

- The two-session MVCC re-evaluation probe and a poison-fill run, both carried from round 1. The incremental commit does not touch those paths.
- The end-to-end effect of m-1 through a server-mode query.
- Whether the 4-column test case takes the grouped path. This is inferred from the outlining threshold.
- Performance numbers were not re-measured.

**Pre-existing, not attributed to this PR:** inline VARBIT is decoded with `size = -1` and no byte bound, the same as the generic reader.

## Budget

- **Mode:** bounded. The user set no absolute budget, so no hard cap was enforced, only targets.
- **Agents:** 2 reviewers (opus for lifetime, sonnet for systems and storage), effort xhigh, each with a target of about 25 minutes.
  - Lifetime: about 10 minutes, 61 tool uses.
  - Systems: about 13 minutes, 81 tool uses.
  - No retries and no nested agents.
- **Telemetry:** per-agent usage was not attributable. The harness reported subagent token totals of about 176k and 244k.
- **Coordinator:** build, tests, probes, replays, static check, TC check and publication.

## Approval

Not submitted. The authenticated account `vimkim` is the PR author.
