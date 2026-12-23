# Code review: CUBRID/cubrid#9442 (CBRD-28864) at head `b8d08a3045`

This is the third review round of [CUBRID/cubrid#9442](https://github.com/CUBRID/cubrid/pull/9442). It checks whether the new commit fixes the findings of the [previous report](code-review.md), and whether it breaks anything else. It is for the PR author and the engine reviewers. Date: 2026-12-23 (Asia/Seoul).

**Result: changes required.** The new commit fixes F1: the server no longer gets stuck in `TO_BE_STANDBY`. But every normal client that disconnects now waits for `CSECT_HA_SERVER_STATE`, in every HA state, on the connection worker thread. That causes two new defects, both reproduced:

- **F2:** `changemode -m maintenance` can take 15 seconds instead of 5.
- **F3:** on an active master with synchronous log copy, commits can stop for up to `ha_copy_log_timeout` (5 seconds by default).

A small change should fix both: take the lock only when the server is in `TO_BE_STANDBY`. The previous report suggested checking again under this lock and did not warn about this cost, so the new defects come partly from our advice.

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `changes-required` |
| Confirmed findings | P0 0, P1 0, P2 2 (F2, F3), P3 1 (TC-7) |
| `blocking_count` | 3. TC-7 is trivial, but this review treats a confirmed rulebook breach as blocking |
| Follow-up review required | **Yes**: a delta review after the fix |
| Formal GitHub review | Not submitted. The PR author is the authenticated account, and GitHub does not allow a formal review of one's own PR |

## Status of the previous findings

| ID | Status | Evidence |
|---|---|---|
| F1, server stuck in `TO_BE_STANDBY` | **Fixed** | 40 one-node drain rounds with 2 or 16 clients, debug and release: 0 stuck. The previous head got stuck by round 2 at the latest. Both reviewers also found every ordinary release path covered |
| TC-1, verdict 3 without proof of registration | **Fixed** | With a missing log directory, verdict 3 is now NOK. The access-log line it checks is written after the server handled the notification |
| TC-2, leftover files | **Fixed** | `ping_2h.err` and the fake-peer directory are gone. Only `csql.access` is left in `cases/` |
| TC-3, promotion to `active` after about 10 seconds | **Fixed** | 7 of 7 OK with two added 12-second delays |
| TC-4, `applylogdb` without a time limit | **Fixed** | `timeout 30` |
| TC-5, commit message form | Not fixed, non-blocking | See the minor items |
| TC-6, missing comments | Fixed | The fake host and `ping_once` are explained |
| Verdict 5 failure seen once last round | Not seen again | 5 unmodified runs and 1 delayed run at this head, all OK |

## Pinned scope

| Item | Value |
|---|---|
| Head | `b8d08a3045ca4be61b8c47b83975c84310ba48da` |
| Base and merge base | `683b9d6af7983b1ed502048872ed40e1436e825f` |
| Comparison | `git diff 683b9d6af7983b1ed502048872ed40e1436e825f b8d08a3045ca4be61b8c47b83975c84310ba48da`: `src/connection/server_support.c` and `src/transaction/boot_sr.c`, +70/-78, patch SHA-256 `72067156a3508e42dd9df2abb3597552c883c538d23562976fd679977a7db963` |
| Previous head | `0b05b2fe30b1ffb4871cec4139e2273d6c65bad9` |
| Incremental diff | One commit, +66/-18, in the same two files |
| Testcase | [cubrid-testcases-private-ex#6106](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6106) at `8d9ebb38cef2980414f6ec49d621ff5e52d491f1`. [cubrid-testcases#5344](https://github.com/CUBRID/cubrid-testcases/pull/5344) has no change |

## Confirmed findings

### Shared cause of F2 and F3

When a normal client disconnects, [`xboot_unregister_client`](https://github.com/CUBRID/cubrid/blob/b8d08a3045ca4be61b8c47b83975c84310ba48da/src/transaction/boot_sr.c#L3938) now calls `css_check_ha_server_state_for_client`, which first [enters `CSECT_HA_SERVER_STATE` as a reader](https://github.com/CUBRID/cubrid/blob/b8d08a3045ca4be61b8c47b83975c84310ba48da/src/connection/server_support.c#L1563). Before this commit the state was read without the lock.

This code runs on a connection worker. One worker serves many connections, so while it waits it cannot close or read any of the others. Two holders of the lock wait for exactly that work.

### F2 (P2): `changemode -m maintenance` waits 10 seconds longer

**What happens.**

1. `css_change_ha_server_state` [takes the lock](https://github.com/CUBRID/cubrid/blob/b8d08a3045ca4be61b8c47b83975c84310ba48da/src/connection/server_support.c#L1674), asks the clients that maintenance does not allow to close, and [waits up to 10 seconds](https://github.com/CUBRID/cubrid/blob/b8d08a3045ca4be61b8c47b83975c84310ba48da/src/connection/server_support.c#L1798) for them, still holding the lock.
2. A worker closes its first client and then waits for the lock.
3. The worker's other clients are never closed, so the switch waits out the full 10 seconds.

This needs more such clients than connection workers. The default number of workers is half the cores, so 4 on an 8-core server. CBRD-27649 recently removed the same kind of wait for another lock.

**Reproduction.** A one-node standby, N broker sessions with `ACCESS_MODE=RO` in open transactions, then `cubrid changemode -m maintenance`:

| Sessions | Workers | Previous head, debug | This head, debug | This head, release |
|---|---|---|---|---|
| 3 | 1 | 5.2 s | **15.1 s** | Not run |
| 16 | 4 | 5.2 s | **15.1 s** | **15.1 s** |
| 16 | 40 (default on the test host) | Not run | 5.1 s | Not run |

With 16 sessions and 4 workers the server log reports `12 client(s) not allowed in maintenance mode are still connected 10 sec after they were requested to close`: 16 sessions minus one per worker.

**Effect on other clients** (1 worker):

| Client | Previous head | This head |
|---|---|---|
| Local `csql` that sends a query every 1.2 seconds: longest gap | 1.2 s | **10.3 s** |
| New local `csql` started 7 seconds into the switch | 0.03 s | **8.1 s** |

The existing testcase `cbrd_27649` cannot catch this. It uses `ACCESS_MODE=SO`, and those sessions do not count as normal clients.

### F3 (P2): commits on an active master stall for up to `ha_copy_log_timeout`

**What happens.** This needs an active server and a `copylogdb` in sync mode, which is the default for a non-replica node.

1. Once a second, `log_check_ha_delay_info_execute` [takes the lock](https://github.com/CUBRID/cubrid/blob/b8d08a3045ca4be61b8c47b83975c84310ba48da/src/transaction/log_manager.c#L11480) and flushes a log record while holding it.
2. That flush waits for the log writer, which [waits for the reply of `copylogdb`](https://github.com/CUBRID/cubrid/blob/b8d08a3045ca4be61b8c47b83975c84310ba48da/src/transaction/log_writer.c#L2868).
3. The reply arrives on a connection worker. If that worker is closing a normal client, it is waiting for the lock from step 1.

Nothing moves until the log writer times out. Every commit that needs a log flush waits too.

**Reproduction.** An active one-node server with `copylogdb -m sync`, one session committing inserts in a loop, and six loops that connect and disconnect `csql`, for 45 seconds. "Stall" means more than 2 seconds between two commits.

| Build | Workers | `ha_copy_log_timeout` | Runs | Stalls per run | Longest |
|---|---|---|---|---|---|
| Previous head, debug | 1 | 5 s (default) | 2 | 0 | 0.35 s |
| **This head, debug** | 1 | 5 s | 2 | 3 to 4 | **4.0 s** |
| **This head, release** | 1 | 5 s | 1 | 4 | **5.0 s** |
| Previous head, debug | 4 | 5 s | 1 | 0 | 0.29 s |
| **This head, debug** | 4 | 5 s | 2 | 1 to 2 | **3.7 s** |
| **This head, release** | 4 | 5 s | 1 | 2 | **5.0 s** |
| Previous head, debug | 1 | 12 s | 1 | 0 | 0.42 s |
| **This head, debug** | 1 | 12 s | 1 | 2 | **12.0 s** |
| **This head, release** | 1 | 12 s | 1 | 2 | **10.8 s** |
| This head, debug, **no `copylogdb`** | 1 | 5 s | 1 | 0 | 0.16 s |

The stall follows the timeout and disappears without `copylogdb`, which supports the sequence above.

**Why P2 and not P1.** The test disconnected about 100 clients per second and saw 1 to 4 stalls in several thousand disconnects. Brokers normally keep their connections, so it should be rare in production, and with the default setting it ends by itself. From the source, `ha_copy_log_timeout = -1` removes that limit, and the server could then hang for good. We did not test that value.

### Suggested fix for F2 and F3

Read `ha_Server_state` without the lock, as before, and return at once unless it is `TO_BE_STANDBY`. Take the lock only for the second check and the transition. Do the same for the registration path.

This should not bring F1 back. `css_change_ha_server_state` sets the state before it counts clients, and both the count and the index release go through `TR_TABLE_CS`. So either the count no longer includes the leaving client, or that client already sees `TO_BE_STANDBY`. We checked this by reading only; it was not built or tested.

A small F3 window would remain while the server is in `TO_BE_STANDBY`. Moving the drain check into the once-a-second `log_check_ha_delay_info_execute` would remove that too, because connection workers would then never need the lock.

Test it with `RO` broker sessions, for example by running `cbrd_27649` with `ACCESS_MODE=RO` and more sessions than `max_connection_worker`.

### TC-7 (P3, rulebook breach, blocking): the description block starts on line 3

**Rule:** "start a *description block* on line 2" (`shell/rules/writing-rules.md`). Line 2 of `cbrd_28864.sh` is blank. Delete it. The previous report should have listed this.

## Minor, non-blocking

- **TC-8, lost trace.** `exec 7>&- 2> /dev/null` at line 338 of `cbrd_28864.sh` has no command, so it silences stderr for the rest of the script. The `set -x` trace of Scenario 2 is then missing from the log: our run has no line that mentions `copylog_2h`. Use `exec 7>&-`, and the same for `exec 3>&-` in `cleanup`.
- **TC-9, verdict numbers.** The block named "Verdict 7" runs fifth, so the result file reports it as `cbrd_28864-5`, and "Verdict 5" and "Verdict 6" as 6 and 7. Renumber them in run order.
- **TC-10, overlap.** The rulebook asks a concurrency testcase to prove that the operations overlapped. Verdict 7 cannot prove this from a shell script, so we do not count it as a breach. Say in the description that it is a probabilistic check.
- **TC-5, commit message.** Both testcase commits start with `Add testcase for`, not `Add shell testcase for`. Only rewriting pushed history could fix that. The PR title, which becomes the squash title, is correct.
- **E-1, PR description.** The engine PR's title and body still describe only the removal. They do not mention the new check in `boot_sr.c`, and they cite 6 verdicts instead of 7.
- **E-2, magic numbers.** `boot_sr.c` passes `1` and `2` for `whence`, while the names are defined inside a function in `server_support.c`. Greptile raised the same point. Moving the names to the header would help.

## Not covered by the fix

Two rare cases can still miss the end of the drain: a prepared XA transaction left by its client, and a session that takes over such a transaction. Both are older than this PR, come from source reading only, and we found no way to reach them, because maintenance does not admit broker clients.

The two older defects in the [previous report](code-review.md#older-defects-on-the-same-path) are unchanged.

## What was checked and is safe

| Fact | Evidence |
|---|---|
| No lock-order inversion | The order is always `CSECT_HA_SERVER_STATE`, then `TR_TABLE_CS`; the index release leaves `TR_TABLE_CS` before the new check |
| Running the check with the system transaction index | `log_append_ha_server_state` allows it, and the existing daemon does the same |
| A rejected client still gets the same error | The error stack is saved and restored around the check; the testcase matches the exact message |
| `client_credential` and the client type after the release | Both are read from memory that outlives the release |

## Checks run

| Check | Result |
|---|---|
| `cbrd_28864` at this head | 7 of 7 OK: debug 4 runs, release 1 run |
| `cbrd_28864`, new version on the previous head, debug | NOK on the concurrent drain, as expected |
| `cbrd_27649`, unmodified | **Inconclusive.** The server did not reach standby in our test environment on either build, before the part under test |
| CI run [51285315619](https://github.com/CUBRID/cubrid/actions/runs/51285315619) | Debug build, release build and `test_medium` passed. `test_shell`, `test_sql` and `test_sql_by_cci` were still running |

`cubrid-static-check 683b9d6af7983b1ed502048872ed40e1436e825f b8d08a3045ca4be61b8c47b83975c84310ba48da` exited 0:

| Check | New findings |
|---|---|
| cppcheck | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code | 0 |
| Function complexity | 0 flags. `xboot_register_client` grew from 34 to 37 and `css_check_ha_server_state_for_client` from 7 to 8, both from the new check; no action needed |

`cubrid-tc-rules-check --pr 9442 --base origin/develop --fetch`:

```text
cubrid-testcases-private-ex
cubrid-tc-rules-check origin/tc/pr-9442 (8d9ebb38ce) vs origin/develop (merge-base 9656dc6e3e)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped

cubrid-testcases
cubrid-tc-rules-check origin/tc/pr-9442 (3c746f9ff4) vs origin/develop (merge-base bebd9d6213)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

The checker covers format only and does not report TC-7.

## Coverage and limits

The per-path table is in [code-review-coverage-attempt3.md](code-review-coverage-attempt3.md).

- The two reviewers of the previous round reviewed the delta: one for the engine (Opus), one for the testcase (Sonnet). The engine reviewer and the coordinator found F2 independently; the engine reviewer found F3. The coordinator reproduced both.
- Not tested: a real multi-node cluster, a real replica, the CI pod, and `ha_copy_log_timeout = -1`.
- The two-node drain probe gave only 2 usable rounds, both correct, before the server was promoted. The two-node scenario of the testcase passed in every run.
- Budget: bounded mode, with a target of about 30 tool calls per reviewer and no hard cap. Both used about 20 for this round.

## Conditions to finish the review

1. The maintenance switch takes about 5 seconds with 16 `RO` sessions and 4 workers.
2. The commit loop shows no stall with a sync `copylogdb` and clients that connect and disconnect.
3. The drain still never gets stuck: `cbrd_28864` passes on debug and release builds.
4. TC-7 is fixed.
