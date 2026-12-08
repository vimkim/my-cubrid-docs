# Code review: CUBRID/cubrid#8972 (CBRD-28571) and TC PR cubrid-testcases-private-ex#5479

**Goal:** first review of [CUBRID/cubrid#8972](https://github.com/CUBRID/cubrid/pull/8972), "[CBRD-28571] Report a failed BCB mutex trylock by the search result, not by the last error of the thread", together with its paired shell TC PR [CUBRID/cubrid-testcases-private-ex#5479](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5479).

**Result:** no confirmed defect in the reviewed scope. Two independent reviewers checked the concurrency invariant that matters most. On every path where `pgbuf_search_hash_chain ()` returns NULL, the caller holds exactly `hash_anchor->hash_mutex` and no BCB mutex, and releases it exactly once. Each caller's error state matches the PR's design: it propagates -803 or preserves the earlier error. The regression TC passes on a debug build of the PR head (3/3 OK, coordinator re-verified). Five P3 polish items remain, none blocking.

## Snapshot

| Item | Value |
|---|---|
| Engine PR | CUBRID/cubrid#8972, author `hornetmj`, base `develop` ← `CBRD-28571-trylock-search-result` |
| Base (develop tip at snapshot) | `ce346033393437f62ad6550c5ad7a3dff64c8203` |
| Merge base | `03d0e4e6f7893c1220d8ccaaacffce7407a90522` |
| Head | `eace3b777d9dfd91b2ffefdfc121841878eb6740` (rechecked on GitHub before finalizing: unchanged) |
| Comparison | `git diff 03d0e4e6f7893c1220d8ccaaacffce7407a90522 eace3b777d9dfd91b2ffefdfc121841878eb6740` (patch sha256 `b536e08d1c2ae4f7779433e32809a523d35329b522f903efeb21d55b968a69eb`) |
| Changed paths | `src/base/fault_injection.h` (+6/-0), `src/storage/page_buffer.c` (+111/-23) |
| TC PR | cubrid-testcases-private-ex#5479 head `66b578f952935c5d3f48f9a183c6dee53dec86f5`: adds `shell/_06_issues/_26_2h/cbrd_28571/cases/cbrd_28571.sh` |
| Other TC PRs | cubrid-testcases#4750 (head `aa5f6621`, 0 files, draft): the paired bot PR, correctly empty, not reviewed. cubrid-testcases#4755: an unrelated answer fix for `cbrd_28239`, cited in the PR body only to explain a CI failure; out of scope. |

## Verdict

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. All planned coverage is complete. The remaining unexecuted paths are covered by complete source arguments from two independent reviewers; see "Unverified items", which are optional evidence, not merge preconditions. |
| Blocking count | 0 |
| Minor (P3, non-blocking) | 5 (M-1 to M-5 below) |

## What the change does

- `pgbuf_search_hash_chain ()` used to set `ER_CSS_PTHREAD_MUTEX_TRYLOCK` (-803, FATAL) on a non-EBUSY trylock failure and return NULL. Callers told "trylock failed" from "page not in buffer" by `er_errid ()`.
- Four "skip" callers treat NULL as "not in buffer": `pgbuf_simple_fix`, the flush-neighbor search, and two ordered-fix release loops. They left -803 on the thread. A later, unrelated `pgbuf_fix ()` of an unbuffered page then read the stale -803 in `pgbuf_claim_bcb_for_fix ()` and failed with `pthread_mutex_trylock() failed.`
- The PR adds a `bool *trylock_failed` out-parameter, reset at function entry (`page_buffer.c:8343-8344`).
  - Propagating callers (`pgbuf_fix`, `pgbuf_copy_to_area`, `pgbuf_copy_temp_page_to_area_and_discard`, and the unbuilt `pgbuf_copy_from_area`) set the same error through `pgbuf_set_bcb_trylock_error ()` after releasing `hash_mutex`.
  - Skip callers log it through `pgbuf_log_bcb_trylock_error ()` (`er_stack_push (); er_set (...); er_stack_pop ();`).
- It also adds a debug-only fault injection, `FI_TEST_PAGE_BUFFER_SIMPLE_FIX_TRYLOCK_FAIL` (1100000), used by the TC.

## Confirmed findings

None.

## Minor items (P3, non-blocking)

| ID | Where | Item | Evidence |
|---|---|---|---|
| M-1 | `src/storage/page_buffer.c:14025`, `:14366` | The comment "keep er_status of this function as the error of the thread" is loose. `er_status` is the function's local return value, and in `pgbuf_ordered_callback_release` it can be `NO_ERROR` (`er_status = callback_status`, `:14350`). The behavior is right. The intent is to keep the thread error consistent with the return value, which `pgbuf_ordered_fix_release` relies on (it re-derives `ER_PB_BAD_PAGEID` from the last error). Suggested wording: "leave the thread error as it was, so that it agrees with the returned er_status." | Level 2 (storage/TC reviewer E-1) |
| M-2 | TC `cbrd_28571.sh:98` | `[ "$(tr -d ' ' < count.out \| grep -E '^[0-9]+$')" = "${rows}" ]` puts a command substitution straight into `[ ]`. `shell/rules/writing-rules.md:60` asks for a variable first. It cannot misfire here because the operand is quoted and the comparison is a string compare. Fix for rulebook consistency: `count=$(tr -d ' ' < count.out \| grep -E '^[0-9]+$')`, then `[ "${count:-0}" = "${rows}" ]`. | Level 2, rule text verified at TC head |
| M-3 | TC `cbrd_28571.sh:80` | `fault_injection_ids` is reset in the same `csql -c` call as the INSERT. csql stops at the first error by default, so on an INSERT failure the server-global parameter stays on until `do_cleanup` stops the server. It is harmless today, because the server stops and the later `select count(*)` does not reset a temp file. Optional: reset it in a separate `csql -c` call. | Level 2 (`system_parameter.c:4034-4046`; csql continue-on-error off) |
| M-4 | PR body | The body lists `file_destroy` and bestspace as `er_errid ()` readers after `pgbuf_fix (OLD_PAGE_IF_IN_BUFFER)` returns NULL. `btree.c:37246` (right-neighbor merge fetch) is a third. Documentation only; it also benefits from the fix. | Level 2 (systems reviewer C1) |
| M-5 | PR body | The body says the flag is reset on "the first line" of the search. It is the first statement after `assert (trylock_failed != NULL)`, and the callers' own `= false` initializers are redundant. The claim that every return path is covered, SA_MODE included, is correct. | Level 3 (systems reviewer C2, concurrency reviewer S1) |

## Safety facts and effects outside the diff

| # | Safety fact | Owner(s) | Evidence | Level |
|---|---|---|---|---|
| S1 | Every NULL return of the search holds only `hash_mutex`. Every non-NULL return holds only the BCB mutex. `*trylock_failed` becomes true only right before `return NULL`, and every call resets it, so `goto one_phase`/`try_again`, the `pgbuf_fix` retry, and the flush-loop iterations cannot carry a stale true. | concurrency, systems (shared question) | `page_buffer.c:8343-8344, 8390, 8405, 8430-8433, 8458` | 3 |
| S2 | Each of the 8 call sites releases `hash_mutex` exactly once on NULL: directly at 2402, 2431, 2777, 5262, 5373, 5481 (unbuilt), 12843, 14022, 14363, or inside `pgbuf_lock_page` on the claim path (2436), which runs only when `!trylock_failed`. | concurrency, systems | `reviewer-concurrency/evidence/callsites_head.txt` | 3 (+5 for `pgbuf_simple_fix` via the TC) |
| S3 | The new `pgbuf_fix` early return (2398-2405) matches base for every fetch mode: the same unlock, `PGBUF_BCB_CHECK_MUTEX_LEAKS`, error, and NULL. `OLD_PAGE_IF_IN_BUFFER` still propagates -803, as the PR says. Removing the `er_errid ()` check in `pgbuf_claim_bcb_for_fix` is safe because it has one caller, reached only when `!trylock_failed`. | concurrency, systems, storage | base 9116-9122 vs head 2398-2445 | 3 |
| S4 | The FI hook (2763-2772) reproduces the real failure state. It unlocks the BCB mutex, then blocks on `hash_mutex` while holding neither, so it adds no lock-order edge. The established blocking order is BCB then hash (`pgbuf_delete_from_hash_chain`). Under `NDEBUG`, `FI_INSERTED` is `0` (`fault_injection.h:40`), so release builds drop it. | concurrency, systems, storage | source; debug TC run under always-on bcbmon | 3 + 5 (debug) |
| S5 | The error context is thread-local (`error_context.cpp:49`). `er_stack_push`/`er_stack_pop` are balanced, and pop restores the previous error unchanged. A FATAL error set inside the pushed level is still logged (`er_log` → `er_all` reads the top level) and still dumps the call stack. The page flush daemon has a registered context (`thread_entry_task.cpp:55`). The same idiom already exists at `page_buffer.c:4789` and `:5688`. | systems, concurrency | source; TC assertion 1 shows the FATAL lines in the server log | 3 + 5 |
| S6 | No skip-site consumer needs -803. Both `pgbuf_simple_fix` callers (`file_manager.c:4023`, `:4253`) `continue` on NULL. The flush path uses return codes, and its daemon ignores the result. The ordered loops return the local `er_status`. Propagate-site consumers (`btree_sort.c:4946`, `external_sort.c:5891`) still find an error set through `ASSERT_ERROR_AND_SET`. | systems, storage, concurrency | source | 3 |
| S7 | Logging no longer runs under any page-buffer mutex. Base set the FATAL error, with its call-stack dump and `er_Log_file_mutex`, inside the search while holding `hash_mutex`. Head logs after the unlock at all 8 sites, not only the two the PR body names. | concurrency | `page_buffer.c` 2402→2404, 2777→2781, 5262→5266, 5373→5377, 12843→12847, 14022→14026, 14363→14367 | 3 |
| S8 | The hit path is unchanged in cost class. `pgbuf_search_hash_chain` stays `ALWAYS_INLINE`. The new `bufptr == NULL && trylock_failed` test short-circuits on a hit. The new helpers are cold. No shared write, allocation, or lock was added. The PR body's perf numbers are framed as direction-only and are consistent with the code. | storage/perf | source | 2 (no A/B measured by this review) |
| S9 | The `#include "fault_injection.h"` is safe for SA and client builds. `fault_injection.c` is linked into `cs` and `sa`, and other SA-compiled storage files already include the header. ID 1100000 is unique. `FI_INSERTED`-only use needs no `fi_Test_array` registration (`fault_injection.c:403-406`). | storage, systems | source; debug build compiled `page_buffer.c` for SA and server | 3 |

**Side effect noted by the concurrency reviewer (C-3, level 3, not replayed):** in base, if the thread's current error was `ER_INTERRUPTED`, `er_set_internal` stacked the -803 away (`error_manager.c:1480-1484`). `pgbuf_claim_bcb_for_fix` then missed the trylock failure and could call `pgbuf_lock_page` for a VPID still in the chain, which could allocate a duplicate BCB. Head decides by `trylock_failed`, so this base-only latent path is closed. It needs a corrupt mutex (non-EBUSY trylock) plus a stale `ER_INTERRUPTED`, so it is rare. The PR body does not mention this benefit.

## Pre-existing items (not attributed to this PR)

- **P-1 (informational):** in both ordered-fix release loops, a trylock failure `continue`s without `pgbuf_bcb_unregister_avoid_deallocation`. Base is identical. It is reachable only in release builds (after `assert (false)`) and only on a corrupt mutex. The PR's rejected alternative A explains why it does not block on that mutex. (concurrency CF-1, level 2)
- **P-2 (informational, debug only):** `FI_INSERTED` reads the `fault_injection_ids` list without synchronization against a concurrent `SET SYSTEM PARAMETERS`. This is common to every FI reader, and the hook adds one more. (concurrency CF-2)
- **P-3 (environment, develop-wide):** a full `debug_gcc` build fails on `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp`. They call `heap_alloc_new_pages` with 5 arguments, but `heap_file.h:886` declares 6. This is present at the merge base and at develop tip `ce346033`. The PR touches neither file. All non-unit-test targets, including `page_buffer.c` (SA and server), compiled. Evidence: `reviewer-systems/evidence/build.txt`.

## Coverage and verification

Full table: [coverage](pr-8972-review-coverage.md).

| Check | Revision / config | Result | Artifact |
|---|---|---|---|
| `cubrid-static-check 03d0e4e6f7… eace3b777d…` with the `debug_gcc` compile DB | head | 0 new cppcheck, 0 new clang-tidy bugprone, 0 new clones, no complexity flag (largest: `pgbuf_simple_fix` CCN 3→7) | `evidence/static-check.md` |
| Debug build: `just configure-build-and-install`, then `cmake --build --preset debug_gcc -- -k 0` | head, `debug_gcc` | All objects except two pre-existing `unit_tests/oos` files (P-3) built. `just install` exited 0 with commit `eace3b7`. | `reviewer-systems/evidence/build.txt` |
| Focused shell TC `cbrd_28571` with the native cubrid-testkit (`cubrid-test-shell-run`, contained, 1 case) | engine `eace3b777d` debug_gcc; TC `66b578f9` | **PASS**. Runner exit 0. 3/3 OK: injected trylock failures logged; INSERT after the temp-file reset adds 3000 rows; t3 has 3000 rows. Preflight `commit_match=yes`, `source_dirty=no`. | `reviewer-systems/evidence/tc-*.txt` |
| Coordinator replay: `testkit-focused.py verify --suite shell …` on the retained result directory | same | `total=1 success=1 fail=0`, exit 0 | `evidence/coordinator-tc-verify-replay.txt` |
| `cubrid-tc-rules-check` on the TC head | `66b578f9` | PASS (exit 0). Shell-suite rules are not implemented in the checker, so the rulebook was checked by hand (see M-2). | `reviewer-storage-tc/evidence/tc_rules_check.json` |
| `bash -n`, `shellcheck -s bash` on the TC | `66b578f9` | no errors; style warnings only (SC2154, SC2011, SC2181, SC2035) | `reviewer-storage-tc/evidence/` |
| Residual `er_errid () … ER_CSS_PTHREAD_MUTEX_TRYLOCK` checks in `src/` | head | 0 (base had 4 built plus 1 unbuilt) | coordinator grep; `reviewer-concurrency/evidence/head_er_errid_trylock.txt` |

**Shared challenge question.** Concurrency (opus) and systems (sonnet) investigated independently: "On every path where `pgbuf_search_hash_chain` returns NULL, including the FI hook, does each caller hold exactly `hash_anchor->hash_mutex`, release it exactly once, and leave the thread error state as claimed?" Both answered **yes** for all 8 sites with independent line-level traces. The only nuance (concurrency): if the thread's current error is `ER_INTERRUPTED`, a propagate site's `er_set` stacks it, so the thread keeps `ER_INTERRUPTED` and -803 is only logged. That is unchanged base `er_set` semantics, and the caller still sees a failure with an error set.

**Not applicable:** Recovery (no log record, WAL, undo/redo, or restart path changes; the failure affects only an in-memory search result). HA (no log, replication, or protocol change).

## Unverified items (optional evidence, not merge preconditions)

| ID | Item | Why not material | Cheapest check |
|---|---|---|---|
| U-1 | The propagate branch, the `pgbuf_fix` early return, was not executed by this review. The PR body reports a gdb injection. | Two independent level-3 traces show the same lock and error behavior as base's claim path. | Debug server, break after `PGBUF_BCB_TRYLOCK` (`page_buffer.c:8422`), set `rv=EINVAL`, then confirm `hash_mutex` is unowned and `er_errid () == -803` after `pgbuf_fix` returns. |
| U-2 | The "base + FI hook → NOK 2" row of the PR body was not reproduced here. It establishes the TC's sensitivity, not the fix's safety. | The storage/TC reviewer traced each link of the base failure (temp list destroy → `file_temp_retire` → `pgbuf_simple_fix` → stale -803 → `pgbuf_claim_bcb_for_fix`) at level 3. | Build the merge base plus the 10-line hook and run the same TC. |
| U-3 | The skip branches in flush neighbors and the ordered loops are not exercised. The ordered loops are unreachable in debug (`assert (false)`). | The control flow is unchanged from base; only a log call was added after the unlock. | gdb injection inside `pgbuf_flush_page_and_neighbors_fb`. |
| U-4 | The release build was not run here. | CI `gha-ci: build (release)` passed at this head (PR body). The hook folds to `&& 0`. | — |

## Dropped candidates

- Concurrency: 6 hypotheses rejected with evidence (stale flag carry-over, FI deadlock, FI taking a lock under the BCB mutex, consumers needing -803, `pgbuf_fix_with_retry` loop (no callers), spurious leak-check abort). CF-1 and CF-2 were reclassified as pre-existing (P-1, P-2).
- Systems: 11 risks cleared (SA_MODE init gap, push/pop corruption, FATAL logging under push, daemon context, `pgbuf_simple_fix` consumers, claim-check move, FI registration/collision, mutex leak/double unlock, FI lock order, errno clobber). The unit-test build failure was reclassified as pre-existing (P-3).
- Storage/TC: 9 hypotheses rejected (flush behavior change, inlining regression, `pgbuf_fix` return change, stale flag, FI lock order, SA include, log miscount, FI poisoning later TCs, vacuous TC). E-1, T-1, and T-2 were kept as M-1, M-2, and M-3. T-3 ("put in the temporary file cache" is narrower than the real condition, which also covers `file_destroy`) was dropped as harmless description wording.

## TC PR assessment (cubrid-testcases-private-ex#5479)

- Rulebook: the entry path, `_26_2h` half-year directory (Correct Error), DESCRIPTION block with "Why a shell TC", `init test` then `SKIP_CHECK_FATAL_ERROR=TRUE` (justified, because the injected failure is a FATAL log; 17 precedents including `cbrd_28328`), own 20M DB, abort paths, cleanup order, no `sleep`, `pkill`, or `/tmp`, and verdicts on every path all conform. The only deviation is M-2.
- Logic: the delta count over `${db}_[0-9]*.err` excludes the `_latest` link and isolates this run. `pthread_mutex_trylock` is in both the en_US and ko_KR message catalogs (`cubrid.msg:876`). The 3000-row list file (~50 pages) spills past the 4-page temp membuf, so `pgbuf_simple_fix` is reached through either the cached or the destroyed temp-file branch.
- Release builds get a vacuous `write_ok "debug builds only"`, by design and with precedent (`cbrd_27198`).
- Executed: PASS 3/3 on the PR head (debug_gcc).
- cubrid-testcases#4750 is correctly empty. No SQL or medium answer mentions `pthread_mutex_trylock` or -803, and the bug needs fault injection to reach.
- Approval state at snapshot: `lht1199` APPROVED; `vimkim` requested.

## Budget accounting

- Mode: bounded (no absolute budget supplied). **No hard cap was enforced.** Targets were prompt-level only.
- Agents: 3 in-process reviewers, no retries.

| Seat | Model / effort | Target | Actual |
|---|---|---|---|
| Concurrency | opus / xhigh | ~60 tool calls | 62 tool uses, ~154k tokens, 8.2 min |
| Systems | sonnet / xhigh | ~70 tool calls | 72 tool uses, ~200k tokens, 9.2 min (incl. build + TC) |
| Storage/TC | sonnet / xhigh | ~60 tool calls | 72 tool uses, ~234k tokens, 8.5 min (target exceeded by ~20%) |

- Coordinator: usage unmeasured. Account-wide telemetry was not attributable per agent.

## Artifacts

Evidence paths in this report (`evidence/…`, `reviewer-*/…`) are relative to the local review run directory below; the decisive results are quoted inline above.


- Run directory (local): `~/.local/state/cubrid-code-review/pr-8972-eace3b777d/`. It holds `manifest.md`, `patch.diff`, `report.md`, `coverage.md`, `verdict.json`, `reviewer-*/report.md`, and evidence.
- Retained runtime: TC attempt directory `/home/vimkim/tk/s8972`, disposable TC worktree `/home/vimkim/gh/cubrid-testcases-private-ex/review-pr-5479-systems`, debug build and install of the review worktree, and its `.cub-workenv`. None was cleaned up, per instruction.
