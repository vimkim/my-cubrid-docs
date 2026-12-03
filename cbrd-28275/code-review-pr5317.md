# Code review: CUBRID/cubrid-testcases-private-ex#5317

This review covers [CUBRID/cubrid-testcases-private-ex#5317](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5317), "[CBRD-28275] Add a TC for checkdb that checks the OOS values of a heap file". It is the TC PR (`tc/pr-8866`) of engine PR [CUBRID/cubrid#8866](https://github.com/CUBRID/cubrid/pull/8866). The engine PR has its own review, [code-review-pr8866.md](code-review-pr8866.md).

- Reviewed snapshot (2026-12-03, Asia/Seoul): base and merge base [`45f876e85b`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/45f876e85b853893b1b3e57d2e114d43e8b0d134), head [`b1f372ddc6`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/b1f372ddc61f3e7d4b6c09570292a7ee0637df9c). Comparison: `git diff 45f876e85b853893b1b3e57d2e114d43e8b0d134 b1f372ddc61f3e7d4b6c09570292a7ee0637df9c`. The diff adds 1 file, +191/-0. The patch SHA-256 is `ee9dad5531099ba00a02ef76da9938b8c84d45c7f1dc2279010f2351ae6fb517`.
- Engine source that was read: engine PR head [`b84c608725`](https://github.com/CUBRID/cubrid/commit/b84c60872574a9046d3668d6101e37b076b08be3) (objects fetched only; no checkout).
- Method: `cubrid-code-review` as one coordinator. The change is one shell script, so the five engine roles were not separate agents. Concurrency, recovery and HA do not apply, because the TC adds no engine code. The review checked the script against the shell rulebook of this repo (`AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, `shell/rules/writing-rules.md` at the head). It also checked whether the four verdicts can tell a broken `checkdb` from a working one (engine source at `b84c608725`).
- Review goal: does the TC prove the new checkdb OOS checks, and does it follow the rulebook.

## Verdict

**Changes are suggested. No defect was found that makes the TC give a wrong verdict. Follow-up review is not required before merge. Review the new head when the author pushes changes.**

The TC is well designed. It has positive controls in both modes (`-S` and `-C`). It corrupts the database by editing the volume file, so release builds run every check too. It matches messages instead of error codes. It counts server-log lines before and after each run, so earlier runs do not affect it. The engine PR body says that the TC passed 4/4 in 3 debug runs and 3 release runs, and that develop without the fix gives check 1 OK and checks 2 to 4 NOK.

All items below are P3. They are rulebook deviations and one coverage gap:

| ID | Item | Kind |
|---|---|---|
| T-1 | The error scenarios never reach the chain check `oos_check_chain ()`. A regression in that function passes 4/4. | coverage (test perspectives) |
| T-2 | Wrong place: `_06_issues/_26_2h/`. The rulebook places this issue under `_40_guava/`. | rulebook (place) |
| T-3 | `WINDOWS_NOT_SUPPORTED` in a new TC | rulebook (script) |
| T-4 | The abort path and the setup steps are not checked | rulebook (verdicts, test perspectives) |
| T-5 | The TC PR body has no run results and no list of the scenarios it leaves out | rulebook (the PR) |
| T-6 | Nits: 64M volumes, and a command substitution inside `[ ]` | rulebook (environment, script) |

## Findings

### T-1 (P3): the error scenarios do not exercise the chain check

- Where: [`cbrd_28275.sh:139-188`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b1f372ddc61f3e7d4b6c09570292a7ee0637df9c/shell/_06_issues/_26_2h/cbrd_28275/cases/cbrd_28275.sh#L139-L188). The only corruption sets the value length of the stub of row 100 to 0.
- Why it misses the chain check: `heap_chkoos_record ()` in [`src/storage/heap_file.c`](https://github.com/CUBRID/cubrid/blob/b84c60872574a9046d3668d6101e37b076b08be3/src/storage/heap_file.c#L18860-L18883) at `b84c608725` calls `heap_oos_decode_inline_ref ()` first (line 18860). That function rejects `*oos_len <= 0` (`heap_oos.cpp`, line 735). When the decode fails, the record is reported as `HEAP_CHKOOS_BAD_STUB`, and `oos_check_chain ()` is not called for that stub. It is called only in the `else` branch (line 18883).
- Effect: every chain that the TC checks with `oos_check_chain ()` is healthy. Suppose a regression makes `oos_check_chain ()` return `OOS_CHECK_CHAIN_OK` for every chain, or drops one of its rules (a missing chunk, the identity stamp, the chunk index, the value length, the link bound). Checks 1 and 2 still find no problem. Checks 3 and 4 still report the malformed stub, and `-S` still reports its chain as unreferenced. The TC passes 4/4. The chain check is the main new logic of the engine PR (`oos_check_chain ()`, `oos_check_describe ()`). Of the seven damage cases in the engine PR body, the TC covers only `t_e`.
- Evidence level: control flow read in the engine source at the pinned head. No mutated build was run. The rulebook asks to describe a missing test as missing evidence, not as a defect.
- Suggestion: the TC can reach a chain verdict with the edit method it already uses. Add a second marker row, for example `101` with `MISMATCHSTUBMARKER` and a 5000-byte value. Write a nonzero value length that is different from the real one into its stub, for example 5011 (`00 00 00 00 00 00 13 93`). The stub is then well formed, so the decode passes. The head chunk stores 5012, so `oos_check_chain ()` reports `... the head chunk stores value length 5012 instead of 5011` (`oos_file.cpp`, line 5205). The OID and the stamp still match, so `-S` reports no unreferenced chain for that row. Checks 3 and 4 can then expect one more broken reference that is not malformed. This suggestion was not run.
- Rulebook basis: test-perspectives, "Cover every scenario and acceptance criterion of the issue, and write in the TC PR why you leave any of them out", and "Put evidence that the TC reached the bug path into a verdict".

### T-2 (P3): the TC is placed under the half-year directory

- Where: `shell/_06_issues/_26_2h/cbrd_28275/`.
- Fact: CBRD-28275 is a **Sub-task**, not a Correct Error issue. It has Planned Version `guava` and no Fix Version (`cubrid-jira search CBRD-28275`, 2026-12-03). Its parent, CBRD-26978, is a Task and has no TC directory.
- Rule: writing-rules, "Put the TC of any other issue under the code-name directory `_<no>_<codename>/` of the code-name version in its Fix Version, and look at its Planned Version only when its Fix Version holds no code-name version". The TC therefore belongs at `shell/_40_guava/cbrd_28275/cases/cbrd_28275.sh`. Other OOS TCs that are not Correct Error, such as `_40_guava/cbrd_27781` and `_40_guava/cbrd_28055`, are already there. Some OOS neighbors are under `_26_2h/`, but the rulebook says to follow the rule when it differs from neighboring TCs.
- Why it matters: a backport keeps the path, so a wrong place stays wrong.

### T-3 (P3): `WINDOWS_NOT_SUPPORTED`

- Where: [line 32](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b1f372ddc61f3e7d4b6c09570292a7ee0637df9c/shell/_06_issues/_26_2h/cbrd_28275/cases/cbrd_28275.sh#L32).
- Rule: writing-rules, "Write a new TC for Linux only, without a Windows branch, `WINDOWS_NOT_SUPPORTED`, `cygpath`, or a `_WIN` answer file". Remove the line.

### T-4 (P3): the abort path and the setup are not checked

- [Lines 159-164](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b1f372ddc61f3e7d4b6c09570292a7ee0637df9c/shell/_06_issues/_26_2h/cbrd_28275/cases/cbrd_28275.sh#L159-L164): when the stub is not found, the TC calls `write_nok` and goes on. Checks 3 and 4 then run on the undamaged database and add two more NOKs that show a different cause. The rulebook requires an abort path to call `write_nok`, run the cleanup, call `finish` and `exit 1`. The result of `dd` is not checked either.
- [Lines 92-114](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b1f372ddc61f3e7d4b6c09570292a7ee0637df9c/shell/_06_issues/_26_2h/cbrd_28275/cases/cbrd_28275.sh#L92-L114): nothing checks `cubrid_createdb`, `cubrid server start` or the `csql` setup. The stub search proves that row 100 is in OOS. Nothing proves that the UPDATE and the DELETE ran. Checks 1 and 2 depend on them: they are the false-positive controls for chains that vacuum reclaimed. If the setup fails after the INSERT of row 100, checks 1 and 2 still pass and test less. A cheap check is a query such as `select count(*) from t` = 21 after the setup, or a grep of `setup.log` for errors, with the abort path on failure.
- Rules: writing-rules "End an abort path ... with `write_nok`, the cleanup, `finish`, and `exit 1`", and test-perspectives "Check that each setup step succeeded before the main check".

### T-5 (P3): the TC PR body has no run results and no list of left-out scenarios

- The run results are only in the body of engine PR #8866 ("4/4 in each of 3 runs on debug and 3 on release. On develop without this PR (with #8864), checks 2 to 4 are NOK and check 1 is OK"). The TC PR body has no results.
- Rule: shell/AGENTS.md "Before the PR": run the TC on a release build and a debug build, and run it on develop without the fix and with the fix. Write both results in the TC PR. Copy the lines from the engine PR. Also say why the gdb-only damage cases (`t_a` to `t_d`, `t_r`) are not in the TC. The commit `cf01da9b0` (CBRD-27139) shows that gdb cannot call a function of csql in the CI pod. If T-1 is fixed, the length-mismatch case moves into the TC.

### T-6 (P3, nits)

- [Line 92](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b1f372ddc61f3e7d4b6c09570292a7ee0637df9c/shell/_06_issues/_26_2h/cbrd_28275/cases/cbrd_28275.sh#L92): `--db-volume-size=64M --log-volume-size=64M`. The rulebook asks for `20M` unless the TC tests a size. The data is about 0.3 MB.
- [Line 144](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b1f372ddc61f3e7d4b6c09570292a7ee0637df9c/shell/_06_issues/_26_2h/cbrd_28275/cases/cbrd_28275.sh#L144): `[ $(echo "$offsets" | grep -c .) -eq 1 ]`. The rulebook says to put the result in a variable first and quote it with a default value. `shellcheck` reports SC2046 here and on line 92. `grep -c` always prints a number, so this cannot give a wrong verdict.

## What was checked and holds

- Messages: the four patterns (lines 39-42) match the texts of the engine PR. These are `msg/en_US.utf8/cubrid.msg` entries 1428, 1429 and 1430, and the `HEAP_CHKOOS_BAD_STUB` detail `the OOS inline stub of entry %d of the variable offset table is malformed` (`heap_file.c`, line 18998). The malformed line also matches `broken`, so `n_broken -eq 1` in checks 3 and 4 means "only the malformed report".
- Stub search: the stub layout is head OID (8 bytes), length (8-byte bigint), identity stamp (8 bytes) (`heap_oos_decode_inline_ref ()`). The TC zeroes the length field. The random values have only letters and digits, so they hold no `0x00` byte and cannot match the 8-byte pattern. The TC also requires exactly one match.
- Mode coverage: the reference check runs in both modes and the unreferenced-chain check runs only with `-S`. The TC tests both of these, and the once-per-run skip notice of `-C`.
- Counting: `checkdb_online` counts lines of all `${db}_*.err` server logs before and after `checkdb -C`. Log files from earlier runs and the overwritten end mark do not change the result.
- Cleanup order (server stop, deletedb, file removal, `finish`), the description block, the quoted heredoc delimiter and `init test` follow the rulebook.
- `bash -n`: passes.

## Coverage and verification

| Path | Owner | Invariant | Evidence | Result |
|---|---|---|---|---|
| `shell/_06_issues/_26_2h/cbrd_28275/cases/cbrd_28275.sh` (whole file) | coordinator | rulebook conformance | the file read against the four rulebook files at the head | T-2 to T-6 |
| same file, checks 1 to 4 | coordinator | the verdicts tell a broken checkdb from a working one | engine source at `b84c608725`: `heap_chkoos_record ()`, `heap_oos_decode_inline_ref ()`, `oos_check_describe ()`, cubrid.msg | T-1 |

Checks run:

- `bash -n shell/_06_issues/_26_2h/cbrd_28275/cases/cbrd_28275.sh`: exit 0.
- `shellcheck -S warning` on the same file: SC2154 (`init_path`, which CTP sets), and SC2046 on lines 92 and 144.
- `cubrid-jira search CBRD-28275`: Type Sub-task, Planned Version guava, no Fix Version. Parent CBRD-26978 is a Task.
- The added lines in the staged `diff.patch` are the same as in the pinned `git diff`.

Not run: the TC itself, a mutation build, and the T-1 suggestion. Running them needs a separate build of the engine PR head, and the shared review slot was asked to avoid full builds. The run results come from the engine PR body and were not replayed here.

Not applicable: concurrency, recovery and HA (no engine code), and storage performance (the TC is small: 24 rows, 4 checkdb runs).

## Budget

Bounded mode with no explicit limit. One coordinator and no subagents, because the change is one file. No hard cap was enforced, and token usage was not measured. Other review Spaces share the slot, so usage per review cannot be attributed.

## Follow-up

Not required before merge. When the author changes the TC for T-1 to T-5, review the new head. Check that the moved path is `shell/_40_guava/cbrd_28275/`, and that the new case expects `stores value length 5012 instead of 5011` (or a similar well-formed mismatch) in both modes.
