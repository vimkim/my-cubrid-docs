# Code review: CUBRID/cubrid#9442 (CBRD-28864) at head `0b05b2fe30`

This review asks whether [CUBRID/cubrid#9442](https://github.com/CUBRID/cubrid/pull/9442) makes an HA server in `TO_BE_STANDBY` wait for its normal clients, and whether the linked testcase proves it. It is for the PR author and the engine reviewers. Date: 2026-12-23 (Asia/Seoul).

**Result: changes required.** The PR does what it says: an applier notification no longer pushes a server into `STANDBY` while a client is connected. But when two or more idle clients are closed together, the server can miss the end of the drain and stay in `TO_BE_STANDBY` until it is restarted. That race is older than this PR. On a server with no peer host, the removed code was the only thing that recovered from it. The new testcase also breaks two rules of the shell rulebook.

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `changes-required` |
| Confirmed findings | P0 0, P1 0, P2 1 (F1), P3 2 (TC-1, TC-2) |
| `blocking_count` | 3. TC-1 and TC-2 are low impact, but this review treats a confirmed rulebook breach as blocking |
| Follow-up review required | **Yes**: a delta review after the fixes. Nothing else is needed before then |
| Formal GitHub review | Not submitted. The PR author is the authenticated account, and GitHub does not allow a formal review of one's own PR |

## Pinned scope

| Item | Value |
|---|---|
| Head | `0b05b2fe30b1ffb4871cec4139e2273d6c65bad9` |
| Base and merge base | `683b9d6af7983b1ed502048872ed40e1436e825f` |
| Comparison | `git diff 683b9d6af7983b1ed502048872ed40e1436e825f 0b05b2fe30b1ffb4871cec4139e2273d6c65bad9`: 1 file, `src/connection/server_support.c`, +4/-60, patch SHA-256 `f1557dc671a15cb793e68e2d8aba5b0508ab603af56a434990839b0741b5352e` |
| Previous head | `0da94b89a066848b4f2bcaf6c88cdf232ef8d829`. Its review was replaced by this one before anything was published, so there are no earlier findings to verify |
| Incremental diff | A merge of `develop` with no conflict edits. The PR's own changes are identical at both heads. The merged changes to `transaction_sr.c`, `boot_sr.c` and `log_recovery.c` do not touch the drain |
| Testcase | [cubrid-testcases-private-ex#6106](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6106) at `4eeee47ae961c2338bdb2c5bafafedba675f4392`. [cubrid-testcases#5344](https://github.com/CUBRID/cubrid-testcases/pull/5344) has no change |

## Confirmed findings

### F1 (P2): a server can stay in `TO_BE_STANDBY` after its last client leaves, and with no peer host nothing recovers it any more

**What happens.** The drain ends when a leaving client sees that it is the last one. [`css_check_ha_server_state_for_client`](https://github.com/CUBRID/cubrid/blob/0b05b2fe30b1ffb4871cec4139e2273d6c65bad9/src/connection/server_support.c#L1588) tests `logtb_count_clients () == 1`, and [`xboot_unregister_client`](https://github.com/CUBRID/cubrid/blob/0b05b2fe30b1ffb4871cec4139e2273d6c65bad9/src/transaction/boot_sr.c#L3845-L3895) releases the transaction index later. No lock covers both steps; the critical section calls in the check are commented out.

1. Client A counts 2 and does nothing.
2. Client B counts 2 and does nothing.
3. Both release their index. No client is left, and nothing checks again.

This is easy to hit because the server closes the clients itself: in `TO_BE_STANDBY`, each connection worker closes its idle connections on a 2-second timer ([`ha_close_all_connections`](https://github.com/CUBRID/cubrid/blob/0b05b2fe30b1ffb4871cec4139e2273d6c65bad9/src/connection/connection_worker.cpp#L1326)).

**Effect.** New normal clients are rejected with `Connection rejected. The server is changing to standby mode.` `cubrid changemode -m standby`, with or without `-f`, returns without acting. The only way out we found is to restart the server.

**What this PR changes.** `ha_Server_num_of_hosts` is the number of peer hosts, that is, the nodes in `ha_node_list` minus one.

- **One or more peer hosts:** nothing. The removed function always returned false, so the race exists before and after the PR.
- **No peer host:** before the PR, the next `applylogdb` register, unregister or state change moved the stuck server to `STANDBY`. After the PR it does not.

**Reproduction.** On a one-node HA server: `changemode -m maintenance`, open N idle local `csql` sessions, `changemode -m standby`, wait until `cubrid tranlist` shows no `csql`, wait 2.5 more seconds, read the mode. The expected mode is `standby`.

| Build | Peer hosts | Idle clients | Result | After an `applylogdb` connects and leaves |
|---|---|---|---|---|
| Before the fix (`ef1c2b9b92`, debug) | 0 | 16 | Stuck on try 1 | **`standby`** |
| Before the fix (`ef1c2b9b92`, debug) | 0 | 16 | Not stuck in 2 usable tries | Not applicable |
| Before the fix (`ef1c2b9b92`, debug) | 1 | 4 | Stuck on try 1 | `to-be-standby` |
| Head (`0b05b2fe30`, debug) | 0 | 16 | Stuck on try 1 | **`to-be-standby`** |
| Head (`0b05b2fe30`, debug) | 0 | 16 | Stuck on try 2 | **`to-be-standby`** |
| Head (`0b05b2fe30`, debug) | 0 | 2 | Stuck on try 1 | **`to-be-standby`** |
| Same PR changes (`0da94b89a0`, release) | 0 | 4 | Stuck on try 1 | **`to-be-standby`** |

**Who is affected.** `TO_BE_STANDBY` is reached today only through `changemode` from maintenance to standby, and maintenance admits only local clients such as `csql`. A server with no peer host that also has an applier is, from the source, a replica of a single master. We reproduced it on a one-node `ha_mode=on` server, not on a real `ha_mode=replica` server.

**Suggested fix.** Check the count again after the index is released, or in the existing 2-second timer: if the state is `TO_BE_STANDBY` and no normal client is left, move to `STANDBY` and disable updates while holding `CSECT_HA_SERVER_STATE`. This also fixes servers with peer hosts. Because most of the race is older than the PR, the author may prefer a separate issue; in that case the PR should name it and say that the one-node recovery is lost until then.

### TC-1 (P3, rulebook breach, blocking): the testcase passes even if `applylogdb` never reaches the server

**Rule:** "Put evidence that the TC reached the *bug path* into a *verdict*" (`shell/rules/test-perspectives.md`).

Verdict 3 is the core check. It must show that `TO_BE_STANDBY` survives an applier notification, but lines 243-251 ignore the exit status and output of `applylogdb`.

**Probe.** On the fixed build we passed a log directory that does not exist, so `applylogdb` exited before connecting. The server logged 0 applier notifications, and all 6 verdicts were still OK. The unmodified testcase logs 2 notifications.

**Fix.** Require `The server was not configured for HA.` in `applier_1h.log` as part of verdict 3. `applylogdb` prints that line only after it has registered with the server. Add the log to the NOK message.

### TC-2 (P3, rulebook breach, blocking): the testcase leaves files behind

**Rules:** "Remove the files the TC created with `rm -f` after its last check" and "Keep each TC atomic" (`shell/rules/writing-rules.md`).

A directory listing taken right after `cleanup` still shows:

- `ping_2h.err` in `cases/`. Line 93 removes `*.log`, `*.out` and `*.port`, but not `*.err`.
- `$CUBRID_DATABASES/cbrd_28864_2h_fakehost28864a`, the copy-log directory that `cubrid heartbeat start` creates for the fake peer.

**Fix.** Remove both in `cleanup`.

## Minor, non-blocking

- **TC-3, timing.** On the one-node setup of Scenario 1, the master promotes the server to `active` about 10 seconds after it starts (measured three times). A 12-second delay before verdict 2 makes the testcase fail on the fixed build, so a slow machine can fail it for an unrelated reason. Raising `ha_changemode_interval_in_msecs` did not prevent it.
- **TC-4, hang.** The foreground `applylogdb` at line 243 has no time limit. With a database name that does not exist it retried until our 400-second limit, with no verdict and no cleanup. Use `timeout`.
- **TC-5, commit message.** The rulebook asks for `Add shell testcase for …` with a reason in the body. The PR title already follows it, so this matters only for the next commit.
- **TC-6, comments.** The script does not say that the second host is fake, or that `ping_once` exists to keep the node from being promoted.

### One unexplained testcase failure

In one probe run with an added 12-second delay in Scenario 1, Scenario 2 failed: `applylogdb` could not connect to the second server, so verdict 5 was NOK. The delay does not explain it, and we did not find the cause. The unmodified testcase then passed 6 of 6 runs in parallel on the same build. If verdict 5 fails in CI, start from this.

## Older defects on the same path

These come from source reading only. They are not caused by this PR and do not block it.

- **A promotion request during `TO_BE_STANDBY` may be lost.** The server has no `TO_BE_STANDBY -> ACTIVE` transition, and the master retries only servers it believes are in standby or to-be-active. If the master node fails at that moment, the new master may be left without an active server. This deserves its own issue.
- **Two `changemode -m standby` requests at the same time** can skip the client count, because the early return in `css_change_ha_server_state` runs outside the critical section.

## What was checked and is safe

| Fact | Evidence |
|---|---|
| `css_change_ha_server_state` behaves the same for every reachable input | State table over original state, `force`, `heartbeat` and host count; verdicts 1 and 2 pass on all builds |
| An applier notification no longer ends the drain early | Verdicts 3 and 4: NOK before the fix, OK after |
| Nothing depended on the removed `logtb_disable_update ()` call | Every path into `STANDBY` already disables updates |
| Log records, WAL order and page I/O are unchanged | No `log_append_ha_server_state` call site changed |
| No reference to the removed function is left | `git grep applier_working` finds nothing |

## Checks run

| Check | Result |
|---|---|
| `cbrd_28864`, before the fix (`ef1c2b9b92`, debug) | 4 of 6 OK; verdicts 3 and 4 NOK, as expected |
| `cbrd_28864`, head (`0b05b2fe30`, debug) | 6 of 6 OK, in 7 of 7 runs |
| `cbrd_28864`, same PR changes (`0da94b89a0`, debug and release) | 6 of 6 OK on both |
| CI run [51276451056](https://github.com/CUBRID/cubrid/actions/runs/51276451056) | Debug build, release build and `test_medium` passed. `test_shell`, `test_sql` and `test_sql_by_cci` were still running |

`cubrid-static-check 683b9d6af7983b1ed502048872ed40e1436e825f 0b05b2fe30b1ffb4871cec4139e2273d6c65bad9` exited 0:

| Check | New findings |
|---|---|
| cppcheck | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code | 0 |
| Function complexity | 0 flags; all three changed functions got simpler (49 to 48, 12 to 10, 8 to 7) |

`cubrid-tc-rules-check --pr 9442 --base origin/develop --fetch`:

```text
cubrid-testcases-private-ex
cubrid-tc-rules-check origin/tc/pr-9442 (4eeee47ae9) vs origin/develop (merge-base 9656dc6e3e)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped

cubrid-testcases
cubrid-tc-rules-check origin/tc/pr-9442 (3c746f9ff4) vs origin/develop (merge-base bebd9d6213)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

The checker covers format only. TC-1 and TC-2 come from reading and running the testcase. Placement, scenario split and the claims in the description block follow the rulebook and match the source.

## Coverage and limits

The per-path table is in [code-review-coverage.md](code-review-coverage.md).

- Two reviewers were used because the change is small: one for the engine (Opus) and one for the testcase (Sonnet). Both answered the drain question independently and found the race by reading. The coordinator then reproduced it.
- Not tested: a real replica deployment, the CI pod, and a release build of the exact head.
- Rejected candidates: a startup that stops in `TO_BE_STANDBY`; a client type that is counted but never checked; a new lock-order problem; an effect from the merged DBLink changes.
- Budget: bounded mode, with a target of about 40 tool calls per reviewer and no hard cap. The testcase reviewer went over, at about 69.

## Conditions to finish the review

1. F1 is fixed and the reproduction above no longer gets stuck, or the author moves it to a named issue.
2. Verdict 3 fails when `applylogdb` does not register, and a listing after `cleanup` is clean.
3. `cbrd_28864` is NOK without the fix and OK with it, on debug and release builds.
