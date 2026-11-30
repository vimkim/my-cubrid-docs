# Code review: CUBRID PR #8839 at `e1c96bc90f` (CBRD-28259), attempt 4

**Goal.** Round 4 of the cubrid-pr-flow self-review gate for [CUBRID/cubrid#8839](https://github.com/CUBRID/cubrid/pull/8839), "Load partitions with batch inserts in server-side loaddb". The round has three parts:
- Verify that the previous fixes still hold at the new head.
- Check for regressions.
- Decide whether any remaining disagreement is a design trade-off that needs a developer decision.

**Most consequential result.** The new head is a **pure rebase**.
- The PR moved onto develop `26c69b7c69`, and `git range-diff` shows its four commits unchanged.
- The PR patch against the new merge base is byte-identical to attempt 3. The requested incremental diff `e6692c2d05..e1c96bc90f` is exactly develop's four commits.
- No develop change interacts with the PR's loader paths:
  - The reviewer traced each develop commit from the source.
  - On the rebuilt head, the F2 replay, the `-670` statistics probe and two OOS partition loads all passed. One OOS load used develop's new `oos_trigger_threshold`.
- **Ping-pong check:** no unresolved design trade-off. Every earlier finding is fixed, the routing rule only moved in one direction, and the remaining items are non-blocking ownership notes.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no. Further self-review rounds are not needed unless the PR content changes.
- **Findings:** P0 0, P1 0, P2 0, P3 0 confirmed. The carried non-blocking items are M1, M5, N1, N2 and the testcase note.
- **Ping-pong assessment:** not `needs-decision`. See the dedicated section below.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #8839 (draft, open), `CBRD-28259` → `develop` |
| Base = merge base | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` (develop tip) |
| Head | `e1c96bc90fbc367be4f68ee37a2fa3d89fc97c21` |
| Previous reviewed head | `e6692c2d0542d0594a584a7bc6568d4d794bb0d4` on base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` ([report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28259/code-review-pr8839-e6692c2-a3/report.md)) |
| PR comparison | `git diff 26c69b7c69… e1c96bc90f…`: the same 4 files, +19/−47. Patch sha256 `e8b54d0a…24f8`, the same as attempt 3. |
| Rebase check | `git range-diff 7bfcaf7c8c..e6692c2d05 26c69b7c69..e1c96bc90f`: `1200a78d99 = 2962a67981`, `ca127dd6ed = 941289e9eb`, `3480a79914 = 3cdac25d67`, `e6692c2d05 = e1c96bc90f` |
| Requested incremental diff | `e6692c2d05..e1c96bc90f` = develop `7bfcaf7c8c..26c69b7c69`, byte-identical (sha256 `ddb5d28b…723a`) |
| Develop commits under the PR | `18607263cc` (conditional latch fix, CBRD-28379), `a09a504592` (configurable `oos_trigger_threshold`, CBRD-28062), `c0eea28d87` (log writer slot for copylogdb, CBRD-28404), `26c69b7c69` (deferred OOS notification reclaim, CBRD-28377) |
| Snapshot time | 2026-12-01T00:50+09:00. Base and head were rechecked before publication. |

## Develop interaction

The reviewer (develop-interaction, sonnet) and the coordinator checked each develop commit against the PR's behavior. In that behavior, partitions take the batch path when no error control file is given, and every class takes the per-row `SINGLE_ROW_INSERT` path when one is given.

- **`a09a504592` (configurable OOS threshold).** This is the only develop change on a loaddb path.
  - `heap_oos_inline_target_size ()` now takes a class OID. Its single loaddb consumer is the record layout in `finish_line ()`, which uses the attrinfo class (`heap_file.c:14486`).
  - The attrinfo class, the scan-cache class and the OOS finalize class are the same partition OID on both paths (`load_server_loader.cpp:660, 679-680, 1021-1024, 1053-1056`).
  - The insert path does not re-check the target, because loaddb passes neither `from_copyarea` nor workspace flags (`locator_sr.c:6767-6793`).
  - The parameter is fixed for the server's lifetime.
  - Runtime check: an OOS partition load ran on head twice, with the default threshold and with `oos_trigger_threshold=12000`. Each run loaded 400 rows of 6,000 random characters, with no error control file, so the batch path was used.

    | Threshold | Rows | Value MD5s | `SHOW HEAP OOS` | `checkdb -S` |
    |---|---|---|---|---|
    | default | 400 | all 400 match the source | Only `tx__p__p0` has an OOS file, with 400 records. The root and `tx__p__p1` have none. | exit 0 |
    | 12000 | 400 | all 400 match | No OOS file anywhere: the values stayed inline under the raised target | exit 0 |
- **`26c69b7c69` (OOS reclaim deferral).** It changes only reclaim consumers: vacuum and the `RVOOS_RECLAIM_POSTPONE` recovery. Loaddb's insert path logs no reclaim intent. Its per-row system-operation abort rolls OOS inserts back through their own undo records.
- **`18607263cc` and `c0eea28d87`.** These are general page-buffer latch bookkeeping and the copylogdb log-writer connection. Loaddb workers neither read `waiter_exists` nor run with `THREAD_STOP_LOGWR`.
- **`ER_LAST_ERROR` moved from −1425 to −1426.** The loaddb filter arrays use the macro on both client and server, so the change is consistent.

## Replay of earlier fixes on the rebuilt head (`11.5.0.3147-e1c96bc`)

| Probe | Result |
|---|---|
| F2: function-index partition and ordinary table, 100 rows with 1 bad, `-784` filtered | 99 / 99 rows. The unfiltered run fails on line 101. |
| F1 and the attempt-2 set: `-670`-filtered loads, partial-row failures, NULL keys, two rollbacks, restart | All unique headers equal the actual rows: 1000/0/1000 for the loaded tables and 0 for the rolled-back tables. The values are the same after restart. `checkdb -S` and `-C` exit 0. |

## Ping-pong assessment (round 4)

| Round | Head | Finding | Resolution |
|---|---|---|---|
| 1 | `1200a78d99` | F1 [P2]: unique statistics inflated by `-670`-filtered rows | `SINGLE_ROW_INSERT` on the filtered per-row path (`ca127dd6ed`) |
| 2 | `ca127dd6ed` | No confirmed findings. Minors M2 (`-886` not matched) and M3 (comment) | Both fixed (`3480a79914`) |
| minor | `3480a79914` | F2 [P2]: a filtered non-unique insert error drops a whole partition batch | Per-row path whenever an error control file is given (`e6692c2d05`) |
| 3 | `e6692c2d05` | No confirmed findings. M5: ordinary-table loads with an error control file take the per-row path (about 1.24× in debug) | Recorded as an accepted trade-off |
| 4 | `e1c96bc90f` | Rebase only. No findings. | — |

Assessment:
- Each round found a distinct, reproduced defect class or a minor item, and the fix closed it. No round reverted a prior decision.
- The routing rule changed in one direction only, toward more per-row loads, and its final form covers the whole class of insert-time filtered errors.
- No reviewer disagreement remains. Two seats agreed in attempt 3 and one seat agreed here, each with coordinator execution.
- The only trade-off is M5: speed for ordinary-table loads given an error control file, against fixing silent row loss that already existed on develop. Attempt 3 accepted it, and nothing in this round changes it.
- Reverting it, for example by not counting the default notification codes, would loosen the rule and risk reintroducing F2-class loss. Recording it in the PR description (M1) is an author action, not a pending decision. **No `needs-decision` escalation is warranted.**

## Minor and non-blocking items (carried, unchanged by the rebase)

- **M1 (PR description).** The description still says the per-row path uses `MULTI_ROW_INSERT` and that ordinary tables are unchanged. It should say:
  - Any `--error-control-file` sends every class through the per-row `SINGLE_ROW_INSERT` path.
  - This fixes pre-existing ordinary-table row loss and unique-statistics inflation, and handles `-886`.
  - The cost is M5.
- **M5 (accepted trade-off).** Ordinary-table loads given an error control file that lists neither `-670` nor `-886` take the per-row path: about 1.24× in a debug timing on a loaded host.
- **N1 (P3, older than the PR, source only).** Code 0 is among the default filtered codes. A release-build failure that does not call `er_set` would skip a row silently.
- **N2 (note, older than the PR, unverified).** The per-row path writes CDC supplemental INSERT records and the batch path does not. A row rolled back by a filtered error may surface as a phantom CDC INSERT. Consider a separate issue.
- **R-1 (P3, older than the PR, source only, new note).** When a single record nearly fills a page, the batch path allocates an empty page per such record (`locator_sr.c:16811-16876`). The row itself is inserted correctly. A high `oos_trigger_threshold` makes this reachable for ordinary rows. Ordinary tables already behaved this way on develop.
- **Testcase.** Add an F2 regression in the TC PR: a partition with a function index, one bad row, and the error filtered.

## Coverage and verification

See [coverage.md](coverage.md).

Checks run:
- Rebase check (`range-diff`, patch hash): identical.
- Head `just build-and-install` (debug_gcc, full rebuild after the base move): passed.
- F2 replay: passed.
- `-670` probe with `checkdb -S` and `-C`: passed.
- Two OOS partition loads: passed.

Not run: HA, a release build, concurrent workers loading OOS rows into one partition, and the CDC question (N2).

No second reviewer seat or shared question was used this round. The PR content is identical to attempt 3, which had two independent seats. The new question, develop interaction, was cross-checked by the coordinator's runtime probes.

## Unverified risks and dropped candidates

- **Develop-interaction reviewer:** 0 candidates. One new source-only note (R-1, older than the PR). N1 and N2 were carried. Eight hypotheses were rejected with evidence (H1–H8).
- **Material unverified risk attributable to the PR:** none.

## Budget accounting

- **Mode:** bounded default. No explicit limit was given, and no hard cap was enforced.
- **Agents:** one, develop-interaction (sonnet): about 52 tool calls, 196k tokens, about 5.5 minutes. This was slightly over the target of about 40 calls. There were no retries.
- **Coordinator:** one full rebuild, four probe databases, adjudication and publication. Coordinator usage was not measured separately.

## Artifacts

- **Local run directory:** `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8839-e1c96bc90f-a4/`. It contains the manifest, `patch.diff`, `incremental.diff`, `develop-delta.diff`, `range-diff.txt`, `build.log`, the reviewer report, and the raw outputs of `coordinator/probe-fidx`, `probe-670` and `probe-oos`.
- **Published with this report:** `manifest.md`, `coverage.md` and `reviewers/develop-interaction.md`.
