# Code review: CUBRID/cubrid#9442 (CBRD-28864) at head `205ee22842`

This is the fifth review of [CUBRID/cubrid#9442](https://github.com/CUBRID/cubrid/pull/9442). It checks whether the new commit fixes the findings of the [previous report](code-review-attempt4.md), and whether it breaks anything else. It is for the PR author and the engine reviewers. Date: 2026-12-23 (Asia/Seoul).

**Result: no blocking defect.** The new commit fixes F4, and the testcase change fixes TC-11. F1, F2 and F3 stay fixed. One small text error in the testcase description remains (TC-13, P3, non-blocking).

CI had not finished when this report was written. This result does not replace it, and it does not guarantee that the PR is safe to merge.

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings`: nothing blocks the PR; the one P3 is listed as a minor finding |
| Confirmed findings | P0 0, P1 0, P2 0, P3 1 (TC-13) |
| `blocking_count` | 0 |
| Follow-up review required | No |
| Developer decision required | No. No disagreement is left after five rounds |
| Formal GitHub review | Not submitted. The PR author is the authenticated account, and GitHub does not allow a formal review of one's own PR |

## Status of the previous findings

| ID | Status | Evidence |
|---|---|---|
| F4, prepared transaction keeps the server in `TO_BE_STANDBY` | **Fixed** | `standby` within 1 s on debug and release; the previous head stayed in `to-be-standby` |
| TC-11, testcase fails with a correct engine | **Fixed** | See [TC-11](#tc-11-the-two-causes-are-handled) |
| F1, stuck when clients leave together | **Still fixed** | 38 one-node rounds with 2 or 16 clients, debug and release: 0 stuck |
| F2, slow `changemode -m maintenance` | **Still fixed** | 5.2 s with 16 `RO` sessions and 4 workers, debug |
| F3, commit stalls on an active master | **Still fixed** | 0 stalls over 2 s with 1 worker; longest gap 0.61 s debug, 0.67 s release |
| TC-6, TC-12, texts | **Fixed** | Read |
| TC-5, commit message form | Fixed for new commits | Two older commits would need a force-push; not blocking |

## Pinned scope

| Item | Value |
|---|---|
| Head | `205ee22842575d9da8709179bf232a43e7d24ddc` |
| Base and merge base | `683b9d6af7983b1ed502048872ed40e1436e825f` |
| Comparison | `git diff 683b9d6af7983b1ed502048872ed40e1436e825f 205ee22842575d9da8709179bf232a43e7d24ddc`: 4 files, +93/-94, patch SHA-256 `934749688b3b7418c55ef021426e9667cee6cd434b0def333a96d78a71eeca8d` |
| Previous head | `0c73a2bab57211b898a0cf4f331afa9b67c4e656` |
| Incremental diff | One commit, +4/-1, in `src/transaction/log_tran_table.c` |
| Testcase | [cubrid-testcases-private-ex#6106](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6106) at `5aa06d59f1a0fe4abeff5b2a0dfa558325614e1f`. [cubrid-testcases#5344](https://github.com/CUBRID/cubrid-testcases/pull/5344) has no change |

## What changed in the engine

[`logtb_count_clients`](https://github.com/CUBRID/cubrid/blob/205ee22842575d9da8709179bf232a43e7d24ddc/src/transaction/log_tran_table.c#L2288) now skips a *loose end*: a prepared 2PC transaction whose client is gone. This is the fix suggested in the previous report.

**Can it hide a client that is still connected?** We found no such case. The engine reviewer read every place that sets or clears `isloose_end`. It is set when the client's index is released or during restart recovery, and it is cleared when a client attaches to the transaction or the index is reused. The drain in `server_support.c` is the only user of the function.

**What happens to the prepared transaction in `standby`?** The same as on the base build:

| Steps | Base, debug | This head, debug |
|---|---|---|
| Prepare, `changemode -m standby`, client exits | `standby` within 1 s | `standby` within 1 s (release too) |
| Then `killtran --commit-prepared` | Committed, the row is there, server stays `standby` | Same (release too) |
| Then `killtran --rollback-prepared` | Not run | Rolled back, the row is gone, server stays `standby` |
| Prepare, client exits, then `changemode -m standby` | **Stuck in `to-be-standby`** until `killtran --commit-prepared` | `standby` at once |

No assert or fatal error appeared in the server log. The last row is an older problem that this change also fixes.

As on the base build, a `standby` server can hold an undecided transaction and its locks until someone decides it. From the source, a commit made in `standby` is not replicated. That is existing behaviour, not a finding against this PR.

## TC-11: the two causes are handled

- **Incomplete log copy.** The testcase now waits for `HA file status : SYNCHRONIZED`. We tested this wait last round: 50 of 50 copies were complete.
- **Lost applier.** The testcase now starts `applylogdb` up to 3 times. We killed the first applier right after it connected, and waited 0 to 2 seconds before the retry. The second attempt reached `working` in all 8 runs, debug and release. In a ninth run the applier was already `working` before we killed it, so that run does not count.
- **Repeated runs.** Scenario 2 started 10 times without our interference, on this head and the previous one. All passed on the first attempt. The connection loss is rare, so 10 starts cannot show that it is gone; the forced runs above cover it.

## Findings

### TC-13 (P3, non-blocking): the description says Verdict 6 fails without the fix

The "Expected" section of `cbrd_28864.sh` says that without the fix, a prepared transaction left by the last client keeps the server stuck (Verdict 6). That is true for the previous commits of this PR, but not for the base build: there the same steps reach `standby`, as the table above shows.

Verdict 6 is still useful. It fails on `0c73a2bab5` with the expected message. If the whole testcase runs on the base build, Verdict 6 is NOK too, but only because Verdict 5 has already left the server stuck.

**Suggested text:** say that Verdict 6 guards against counting loose ends after the client's index is released, and that the base build is not affected.

We found no rulebook rule that this breaks, so it does not block.

### Suggestions

- **Evidence after the disconnect.** Verdict 6 checks in `tranlist` that the transaction is prepared, then ends the client. That meets the rulebook's evidence rule. One more `tranlist` check for `(2PC` after the client exits would also prove that the transaction outlived the client.
- **Keep the log of a failed applier attempt.** The retry deletes it, so a passing run does not show why it retried.
- **PR text of #6106.** The base-build result is from before Verdict 6 existed. The current script on the base build gives NOK for Verdicts 3, 4 and 5, then stops at Verdict 6.

## Addition to the previous report

For F4 it said that `changemode -f` and one `killtran -f` did not end the stuck state. The option that ends a prepared transaction is `killtran --commit-prepared` or `--rollback-prepared`. We did not try it on the previous head. It did release the server on the base build in the last row of the table above.

## Older behaviour, not caused by this PR

- **A `TO_BE_STANDBY` server can drop `applylogdb`.** See the [previous report](code-review-attempt4.md#older-behaviour-not-caused-by-this-pr). The testcase now tolerates it. We still suggest a separate issue.
- **A client that attaches to a prepared transaction rebuilt after a restart is not counted as a normal client.** This comes from source reading only, and the base build has it too.

## Checks run

| Check | Result |
|---|---|
| `cbrd_28864` at this head | 8 of 8 OK in 3 runs: debug 2, release 1 |
| `cbrd_28864` on the previous head `0c73a2bab5`, debug | Only Verdict 6 is NOK, as expected |
| `cbrd_28864` on the base build, debug | NOK, as expected (Verdicts 3, 4, 5; stops at 6) |
| CI run [51303160239](https://github.com/CUBRID/cubrid/actions/runs/51303160239) | **Not finished.** Builds and tests were pending; `cppcheck`, `code-style`, `license`, `pr-style` and `Check TC PRs` passed |

`cubrid-static-check 683b9d6af7983b1ed502048872ed40e1436e825f 205ee22842575d9da8709179bf232a43e7d24ddc` exited 0:

| Check | New findings |
|---|---|
| cppcheck | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code | 0 |
| Function complexity | 0 flags. `xboot_register_client` grew from 34 to 37, `css_check_ha_server_state_for_client` from 7 to 9 and `logtb_count_clients` from 5 to 6; no action needed |

The changed header was analyzed only through the `.c` files that include it.

`cubrid-tc-rules-check --pr 9442 --base origin/develop --fetch`:

```text
cubrid-testcases-private-ex
cubrid-tc-rules-check origin/tc/pr-9442 (5aa06d59f1) vs origin/develop (merge-base 9656dc6e3e)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped

cubrid-testcases
cubrid-tc-rules-check origin/tc/pr-9442 (3c746f9ff4) vs origin/develop (merge-base bebd9d6213)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

## Coverage and limits

The per-path table is in [code-review-coverage-attempt5.md](code-review-coverage-attempt5.md).

- The same two reviewers checked the delta by reading: one for the engine (Opus), one for the testcase (Sonnet). The coordinator ran all the tests.
- Not tested: a real multi-node cluster, a real replica, the CI pod, and a real XA transaction manager. F4 was tested with `csql`.
- Budget: bounded mode, a target of 12 tool calls per reviewer for this round, no hard cap.

## Before merging

1. CI passes on this head.
2. The PR gets the approvals it needs. It is still a draft.
