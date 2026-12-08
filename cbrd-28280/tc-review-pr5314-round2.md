# CBRD-28280 TC PR #5314: second-round delta review

Last modified: 2026-12-08 (Asia/Seoul).

- PR: [CUBRID/cubrid-testcases-private-ex#5314](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5314). It adds `cbrd_28280`, a TC for the engine PR [CUBRID/cubrid#8864](https://github.com/CUBRID/cubrid/pull/8864). In that change, copydb refuses to copy a database whose stand-alone vacuum did not finish.
- Goal: a second-round review. It covers only the changes since the head reviewed in round 1, whether the round-1 comments were addressed, and a check of the TC against the shell rulebook.
- Result: **no confirmed findings.** Both round-1 comments were addressed, and the runs confirm the fixes: the TC passes on the engine head in debug (3/3) and release (1/1) builds. On the pre-fix engine, check 2 fails and the NOK message now shows the leaked count (40). The rulebook check found three non-blocking items (R1–R3). Round 1 missed them. R1 corrects a round-1 statement.

## Pinned scope

| Item | Value |
|---|---|
| Round-1 reviewed head (delta base) | `0027793fe955d26a82fa18a3278c7268e7bb3915` |
| Head reviewed now | `4b29c57bc2a0a7213b6dfa3e997835713bb789b8`, rechecked on GitHub before publication |
| Comparison | `git diff 0027793fe955d26a82fa18a3278c7268e7bb3915 4b29c57bc2a0a7213b6dfa3e997835713bb789b8 -- shell/_06_issues/_26_2h/cbrd_28280` |
| Commits in delta | `a22f9d3c26` (merge of `develop`, outside this TC) and `4b29c57bc2` (the TC change: +16/−7 in `cbrd_28280.sh`) |
| Delta patch SHA-256 | `34aff37260ddef4e0c49f03d8d47aa804d01a10b694a2d8a7546d558c4a214eb` |
| Engine head used for runs | CUBRID/cubrid#8864 head `beff799ef1083251189255b63db45897d95764f0` (context only; the engine PR is already approved) |
| Pre-fix engine | `198cf45073831ea0a308a0d1506a8fc609dc2300` (merge base of `beff799` with `develop`) |

The merge commit `a22f9d3c26` brings in other develop TCs (130 files). They are out of scope. The diff restricted to `cbrd_28280/` equals commit `4b29c57bc2`. The engine PR also has `develop` merged (`beff799`), so the shell rulebook's rule that a develop merge into `tc/pr-<N>` must also go into the engine PR is met.

## Round-1 comments

| Round-1 inline comment | Change in `4b29c57bc2` | Verified |
|---|---|---|
| [`cbrd_28280.sh:69`](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5314#discussion_r4769347584): the counts of 40 in checks 1 and 3 depended on server-mode vacuum not reaching the UPDATE's log block before the stop. Suggested `vacuum_disable=yes` only for the server phase. | [Lines 64–70](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/4b29c57bc2a0a7213b6dfa3e997835713bb789b8/shell/_06_issues/_26_2h/cbrd_28280/cases/cbrd_28280.sh#L64-L70): `change_db_parameter "vacuum_disable=yes"` before `cubrid server start`, and `restore_db_conf` right after `cubrid server stop`. The copydb runs of checks 2 and 4 run with vacuum on. | Yes. See [Safety facts](#safety-facts) for the engine path and [Runs](#runs) for the results. |
| [`cbrd_28280.sh:109`](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5314#discussion_r4769347610): on a pre-fix engine, check 4 failed because the copy that check 2 left already existed. Suggested deleting it first. | [Lines 110–112](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/4b29c57bc2a0a7213b6dfa3e997835713bb789b8/shell/_06_issues/_26_2h/cbrd_28280/cases/cbrd_28280.sh#L110-L112): `cubrid deletedb $copy` and `rm -rf $copy/*` before check 4. In addition, [lines 93–96](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/4b29c57bc2a0a7213b6dfa3e997835713bb789b8/shell/_06_issues/_26_2h/cbrd_28280/cases/cbrd_28280.sh#L93-L96) add the OOS count of the bad copy to the NOK message of check 2. The description block now says that only check 2 fails before the fix. | Yes. On the pre-fix engine: check 2 is NOK with "the copy holds 40 OOS records" and check 4 is OK. `deletedb` left a `lob/` directory, and `rm -rf $copy/*` removed it, so both lines are needed. |

## Safety facts

**S1. Vacuum finds the work after `vacuum_disable` is turned back off.** While `vacuum_disable=yes`, `vacuum_get_log_blockid` returns `VACUUM_NULL_LOG_BLOCKID` ([`vacuum.c:6145`](https://github.com/CUBRID/cubrid/blob/beff799ef1083251189255b63db45897d95764f0/src/query/vacuum.c#L6145)), and `vacuum_produce_log_block_data` returns at once ([`vacuum.c:5495`](https://github.com/CUBRID/cubrid/blob/beff799ef1083251189255b63db45897d95764f0/src/query/vacuum.c#L5495)). So the server records no block data. The log append path still sets `log_Gl.hdr.mvcc_op_log_lsa` ([`log_append.cpp:1393`](https://github.com/CUBRID/cubrid/blob/beff799ef1083251189255b63db45897d95764f0/src/transaction/log_append.cpp#L1393)) and links each MVCC record through `prev_mvcc_op_log_lsa` ([`log_append.cpp:1476`](https://github.com/CUBRID/cubrid/blob/beff799ef1083251189255b63db45897d95764f0/src/transaction/log_append.cpp#L1476)). At the next boot with vacuum on, `vacuum_recover_lost_block_data` ([`vacuum.c:5890`](https://github.com/CUBRID/cubrid/blob/beff799ef1083251189255b63db45897d95764f0/src/query/vacuum.c#L5890)) follows that chain back from the header and rebuilds every block after the last block in vacuum data. The SA boot of copydb therefore sees the UPDATE's blocks. Evidence: the source and runtime runs. Check 2 refuses on the head (vacuum saw the work and deferred), and check 4 reaches 20/20 (vacuum reclaimed the 20 dropped chains).

**S2. The refusal does not depend on `vacuum_disable` staying on.** The copydb guard skips the refusal when vacuum is disabled ([`boot_sr.c:4156`](https://github.com/CUBRID/cubrid/blob/beff799ef1083251189255b63db45897d95764f0/src/transaction/boot_sr.c#L4156)). The TC calls `restore_db_conf` at line 70, before any copydb. The fault-injection setting at line 84 is a separate `change_db_parameter` and `restore_db_conf` pair, so vacuum is on at both copydb calls. Evidence: source and the runs (check 2 OK on the head).

**S3. The new cleanup before check 4 is harmless on the fixed engine.** After the refusal in check 2, `databases.txt` has no `db28280cp` and the directory is empty (check 2 checks both). `cubrid deletedb` then fails silently, and `rm -rf db28280cp/*` gets a pattern that matches nothing, which is a no-op under `-f`. `$copy` is a literal set at line 41. `cubrid deletedb` asks for no confirmation (`deletedb` in `util_sa.c:866` reads no input), so the rulebook's `/dev/null` stdin rule (writing-rules.md:115) does not apply.

## Rulebook check (non-blocking)

`cubrid-tc-rules-check` does not check shell TCs yet ("skipped: rules not implemented for this suite", exit 0; [evidence](#checks-run)). I read `shell/AGENTS.md`, `shell/rules/writing-rules.md`, and `shell/rules/test-perspectives.md` at the head and checked the whole script against them. The relevant rules are the same at `0027793` and `4b29c57`, so round 1 missed these items. No TC behavior depends on them.

| ID | Rule | Location | Suggested change |
|---|---|---|---|
| R1 | writing-rules.md:52: "Write a new TC for Linux only, without a Windows branch, `WINDOWS_NOT_SUPPORTED`, …" | [`cbrd_28280.sh:38`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/4b29c57bc2a0a7213b6dfa3e997835713bb789b8/shell/_06_issues/_26_2h/cbrd_28280/cases/cbrd_28280.sh#L38) | Remove the line. Round 1 called this use consistent with existing TCs, which was wrong against the rulebook. |
| R2 | writing-rules.md:90: create the database at `--db-volume-size=20M --log-volume-size=20M` unless the TC tests a large or default size | [`cbrd_28280.sh:63`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/4b29c57bc2a0a7213b6dfa3e997835713bb789b8/shell/_06_issues/_26_2h/cbrd_28280/cases/cbrd_28280.sh#L63) uses 64M/64M | Use 20M/20M, or add a comment that says why 64M is needed. The data is 40 × 8 KB. A run at 20M was not done in this review. |
| R3 | shell/AGENTS.md "Before the PR": write the release and debug results, and the results without and with the fix, in the TC PR | PR body | Add a results line, for example: debug OK 4/4 and release OK 2/2 on engine `beff799`; on pre-fix `198cf45`, check 2 is NOK (copy holds 40). |

Not raised: the message of commit `4b29c57bc2` does not start with `Revise testcase for …`. The TC is new in this PR, the squash merge uses the PR title, and cubrid-common says not to rewrite pushed `tc/pr-<N>` history for it.

## Runs

The native cubrid-testkit shell runner (`cubrid-test-shell-run`), one TC, TC checkout at `4b29c57bc2a0`. Builds were made from fresh worktrees `~/gh/cb/CBRD-28280-pr-8864` (head) and `~/gh/cb/CBRD-28280-pr5314-prefix` (pre-fix).

| Attempt | Engine (`cubrid_rel`) | Build | 1 | 2 | 3 | 4 | testkit verify |
|---|---|---|---|---|---|---|---|
| head-1b, head-2, head-3 | `11.5.0.3208-beff799` | debug_gcc_nounit | OK | OK | OK | OK | success=1 fail=0 (each) |
| prefix-1 | `11.5.0.3200-198cf45` | debug_gcc_nounit | OK | **NOK** "copydb copied although vacuum did not finish (rc=0, the copy holds 40 OOS records):" | OK | OK | 1 failure (expected) |
| head-rel-1 | `11.5.0.3208-beff799` | release_gcc | OK | – | – | OK (reported as verdict 2) | success=1 fail=0 |

Coordinator replay: I read the CTP `test-shell.xml` of head-3, prefix-1, and head-rel-1 myself. They have 0, 1 (the check-2 NOK above), and 0 `<failure>` entries.

Two attempts failed preflight because `CUBRID_DATABASES` was not set. They were environment failures that ran no TC. They were fixed with `cub-workenv init` or `switch-preset` and are kept apart (`28280r2-head-1`, `28280r2-head-rel-1-preflightfail`).

### Checks run

| Check | Result |
|---|---|
| `git diff` delta and `gh api` for all three comment endpoints | 2 round-1 inline comments, both answered by the author with `4b29c57b` |
| `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases-private-ex/develop --branch 4b29c57bc2a0… --base origin/develop` | exit 0, shell TC skipped (not implemented) |
| Engine source reading at `beff799` (vacuum, log_append, boot_sr, util_sa) | S1–S3 above |
| The 5 testkit attempts above | as tabled |

## Coverage and limits

| Path | Invariant | Owner | Evidence | Result |
|---|---|---|---|---|
| `shell/_06_issues/_26_2h/cbrd_28280/cases/cbrd_28280.sh` (delta lines 14–17, 29–30, 64–70, 93–96, 110–112) | checks 1 and 3 count 40 regardless of log block position; check 2 is the only check that fails before the fix; check 4 judges its own copy | coordinator (combined TC, vacuum, and recovery review) plus one runtime agent | source S1–S3, 5 runs | no defect |
| Whole TC against the shell rulebook | rulebook conformance | coordinator | reading | R1–R3 (non-blocking) |
| `a22f9d3c26` develop merge (130 other files) | out of scope | – | – | not reviewed |

Not applicable: concurrency, HA, and storage performance (the change is a single-session TC script). Not done: a run with 20M volumes (R2), and a run on the VM-daily setup (a normal user on a shared host). The CI pod setup was not reproduced, but the TC changes nothing that depends on the user or host.

**Follow-up review required: no.** R1–R3 are optional and do not block merge.

## Budget

Bounded mode with no hard cap; overshoot was possible. One in-process runtime agent: about 143k subagent tokens, 39 tool uses, about 17 minutes, covering 3 builds and 5 runs (plus 2 preflight failures). The coordinator did the static review, the replay of the XML verdicts, and publication. Usage across the account could not be attributed to this run.
