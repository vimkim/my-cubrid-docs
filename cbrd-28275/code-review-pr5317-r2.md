# Code review, round 2: CUBRID/cubrid-testcases-private-ex#5317

This is the second-round review of [CUBRID/cubrid-testcases-private-ex#5317](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5317), "[CBRD-28275] Add a TC for checkdb that checks the OOS values of a heap file". It is the TC PR (`tc/pr-8866`) of engine PR [CUBRID/cubrid#8866](https://github.com/CUBRID/cubrid/pull/8866). The first round is [code-review-pr5317.md](code-review-pr5317.md) (head `b1f372ddc6`, findings T-1 to T-6). The engine PR review is [code-review-pr8866.md](code-review-pr8866.md).

- Review goal: review only what changed since the round-1 head, and check whether the round-1 comments T-1 to T-6 were addressed.
- Snapshot (2026-12-08, Asia/Seoul): base and merge base [`45f876e85b`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/45f876e85b853893b1b3e57d2e114d43e8b0d134); round-1 head [`b1f372ddc6`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/b1f372ddc61f3e7d4b6c09570292a7ee0637df9c); new head [`1cd0bec5ad`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/1cd0bec5ad3573aa1db556d5d919cfabd5e1cdd0). The PR base and head were rechecked before publication and had not moved.
- Delta: `git diff -M b1f372ddc61f3e7d4b6c09570292a7ee0637df9c 1cd0bec5ad3573aa1db556d5d919cfabd5e1cdd0`. One commit, `1cd0bec5ad` "Revise testcase for cbrd_28275: reach the chain check, move the TC to _40_guava, and check the setup". It deletes `shell/_06_issues/_26_2h/cbrd_28275/cases/cbrd_28275.sh` (191 lines) and adds [`shell/_40_guava/cbrd_28275/cases/cbrd_28275.sh`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/1cd0bec5ad3573aa1db556d5d919cfabd5e1cdd0/shell/_40_guava/cbrd_28275/cases/cbrd_28275.sh) (226 lines). No answer file, binary, or other path. Patch SHA-256 (plain `git diff`): `bf1474a8010a808e0722437d0a84350d0b267aba0943d0e91a07aea5c7b43422`.
- Engine used as context and for the runs: PR #8866 head [`b84c608725`](https://github.com/CUBRID/cubrid/commit/b84c60872574a9046d3668d6101e37b076b08be3). It is unchanged since round 1.
- Method: `cubrid-code-review` with a coordinator and two agents. One agent (Opus) reviewed the delta from source against the shell rulebook and the engine source. The other agent (Sonnet) built the engine and ran the TC. Concurrency, recovery, storage and HA roles do not apply: the change is one shell script and adds no engine code.

## Verdict

**No confirmed findings (`no-confirmed-findings`). Follow-up review is not required.**

All six round-1 items are addressed. The new chain-check scenario works: on a release build of the engine PR, the TC gives 4/4 OK in two runs. On the same build with `oos_check_chain ()` changed to report every chain as OK, checks 3 and 4 turn NOK. So the TC now catches a regression in the chain check, which round 1 (T-1) said it could not.

Four minor items remain (N-1 to N-4). None of them can produce a false OK. They are optional.

## Round-1 items

| ID | Round-1 item | Status at `1cd0bec5ad` | Evidence |
|---|---|---|---|
| T-1 | The error scenarios never reached `oos_check_chain ()` | Addressed | Row 101 (`LENGTHSTUBMARKER`, 5500 characters) gets a stub length one less than its chain stores (lines [37-45](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/1cd0bec5ad3573aa1db556d5d919cfabd5e1cdd0/shell/_40_guava/cbrd_28275/cases/cbrd_28275.sh#L37-L45), [192-196](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/1cd0bec5ad3573aa1db556d5d919cfabd5e1cdd0/shell/_40_guava/cbrd_28275/cases/cbrd_28275.sh#L192-L196)). Checks 3 and 4 expect `the head chunk stores value length 5512 instead of 5511` once. The mutation run below confirms that checks 3 and 4 fail when the chain check is disabled. |
| T-2 | Wrong place (`_06_issues/_26_2h/`) | Addressed | The TC moved to `shell/_40_guava/cbrd_28275/cases/cbrd_28275.sh`, and nothing is left under `_26_2h/`. |
| T-3 | `WINDOWS_NOT_SUPPORTED` | Addressed | The line is gone. No Windows code remains. |
| T-4 | No abort path, and the setup is not checked | Addressed | `abort_tc ()` runs `write_nok`, the cleanup, `finish`, and `exit 1`, as the rulebook says. The TC aborts when `cubrid_createdb` or the server start fails, when the setup does not leave 22 rows, when a stub is not found, or when `dd` fails (lines 137-139, 163, 192-196). All call sites are at top level, so `exit` stops the script. See N-1 for one corner case. |
| T-5 | The TC PR body has no run results and no list of left-out scenarios | Addressed | The PR body has a table of results (debug and release on the engine PR, develop without the fix, and the mutated chain check). It also says why the gdb-only damage cases are not in the TC. |
| T-6 | Nits: 64M volumes, `[ $(...) ]` | Addressed | `--db-volume-size=20M --log-volume-size=20M`. The count is put into `n` and tested as `[ "${n:-0}" -eq 1 ]`. |

## Verification

### Runs on the engine PR (coordinator-checked evidence)

- Build: engine `b84c60872574a9046d3668d6101e37b076b08be3`, preset `release_gcc` (RelWithDebInfo, `-DNDEBUG`), `CUBRID 11.5.0 (11.5.0.3207-b84c608) (64bit release build for Linux)`. TC at `1cd0bec5ad3573aa1db556d5d919cfabd5e1cdd0`.
- Runner: native `cubrid-testkit` shell runner in containment (`TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1`), one case. The result was proved by `testkit-focused.py verify`.

| Run | Build | Verdict lines | verify |
|---|---|---|---|
| run1 | engine PR head | 1 OK, 2 OK, 3 OK, 4 OK | `success=1 fail=0` |
| run2 | engine PR head | 1 OK, 2 OK, 3 OK, 4 OK | `success=1 fail=0` |
| run3 | engine PR head with `oos_check_chain ()` reporting every chain as OK | 1 OK, 2 OK, 3 NOK, 4 NOK | fails, as expected |

The mutation, at the top of `oos_check_chain ()` in `src/storage/oos_file.cpp`:

```diff
+  /* MUTATION (reviewer replay only): report every chain as OK */
+  report_out.verdict = OOS_CHECK_CHAIN_OK;
+  return NO_ERROR;
```

The run3 NOK lines:

```
cbrd_28275-3 : NOK checkdb -S after the stub edits: rc=1, broken references 1 (malformed 1, length mismatch 0), unreferenced chains 1, skips 0
cbrd_28275-4 : NOK checkdb -C after the stub edits: rc=1, broken references 1 (malformed 1, length mismatch 0), unreferenced chains 0, skips 1
```

The server library `libcubrid.so.11.5` had SHA-256 `2bdb5fcd…` in run1 and run2 and `5b82350c…` in run3, so run3 used the mutated code. The coordinator read the verdict files, the `verify` output, and the binary hashes of each run.

The engine messages in run1, from a copy of the TC that dumps the logs before each verdict (its verdicts were the same as the official run):

```
... the OOS inline stub of entry 0 of the variable offset table is malformed.
... in the chain at head OOS OID 0|4821|1, the head chunk stores value length 5512 instead of 5511.
The ... chain at head OOS OID 0|4821|0 (value length 5012) in OOS file 0|4800 of class dba.t is not referenced by any record.
```

Each appears once in `checkdb -S`. In `checkdb -C`, the first two appear once and the skip notice appears once per run.

### Source checks (engine at `b84c608725`)

- **Message and argument order.** `oos_check_chain ()` stores the chain's length as `found` and the stub's length as `expected` (`oos_file.cpp:5123-5127`). `oos_check_describe ()` prints `the head chunk` for chunk 0 (`:5168`) and `%s stores value length %lld instead of %lld` (`:5205`). The line is message 1428 with the detail `in the chain at head OOS OID %d|%d|%d, %s` (`heap_file.c:19004`). The catalog text ends in `.`, so the anchor `\.$` in the TC's pattern holds. A suffix is added only for a relocated record, and row 101 is never updated.
- **Two broken references in checks 3 and 4.** Only message 1428 holds the `broken` text, so `n_broken -eq 2` means the malformed stub and the length mismatch, and nothing else.
- **Only row 100's chain is unreferenced in `-S`.** A reference is recorded only after the stub decodes (`heap_file.c:18860`, `:18873`). Length 0 fails the decode; 5511 passes. The search for unreferenced chains compares the OID and the identity stamp, not the length (`oos_file.cpp:5299`).
- **Stub length.** For `N ≥ 255` characters, uncompressed, a varchar takes `align4(N + 10)` bytes (`object_primitive.c:10778`, `:10793`), which is `N + 12` for 5000 and 5500. Compression is used only if it saves more than 8 bytes (`object_primitive.c:14774`); random letters and digits do not compress that much.
- **The stub search.** The length field lies about 31 bytes after `MALFORMEDSTUBMARKER` and about 27 bytes after `LENGTHSTUBMARKER`, inside the 64-byte window. The two rows store different lengths (`00 … 13 94` and `00 … 15 88`), and random letters and digits cannot hold those bytes, so neither search can find the other row's stub.
- **`write_stub_length`.** Under `bash --posix` (CTP runs the script with `sh`), `printf` writes the 8 expected big-endian bytes for 0, 5511, 5512 and 5012. A probe on a synthetic volume changed only those bytes and kept the file size. A failing `dd` returns non-zero, so `|| abort_tc` is reached.
- **Setup check.** Without `-e`, `csql -i` stops at the first failing statement (`csql.c:2370-2420`, `:2625-2661`). Autocommit is on by default, so the statements before a failure stay committed. The header line `'rows='||count(*)` does not match `rows=[0-9]`.
- **Volume edit.** `cubrid server stop` waits for the server to exit. At the next start the double-write buffer compares page LSAs, not a checksum (`file_io.c:6395`), so it does not undo the edit.
- `bash -n` passes. `shellcheck -S warning` reports SC2154 (`init_path`, set by CTP) and SC2046 (line 137, unquoted `` `pwd` ``).

### CI context

The last `gha-ci` run of engine PR #8866 ([47035131162](https://github.com/CUBRID/cubrid/actions/runs/47035131162), 2026-12-03) used the round-1 TC head `b1f372ddc6`. `cbrd_28275` passed there in the CI pod. No CI run has used `1cd0bec5ad` yet.

## Minor items (optional, not blocking)

### N-1: 22 rows do not prove every setup step in one case

[Line 160](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/1cd0bec5ad3573aa1db556d5d919cfabd5e1cdd0/shell/_40_guava/cbrd_28275/cases/cbrd_28275.sh#L160) says that 22 rows mean every UPDATE and the DELETE ran. With autocommit, a failure at the INSERT of id 23 also leaves 22 rows (ids 1 to 22). The setup check then passes, and the TC aborts later with "a stub was not found", which names the wrong cause. The run is still NOK, so this is not a false OK. A cheap fix is to check `sum(id)` too: the full setup gives 22 rows and a sum of 448, while that failure gives 22 and 253. Another fix is to abort when `setup.log` has an error line.

### N-2: verdict tests on unquoted variables

[Lines 173, 182, 207-208 and 217-218](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/1cd0bec5ad3573aa1db556d5d919cfabd5e1cdd0/shell/_40_guava/cbrd_28275/cases/cbrd_28275.sh#L173) test `$rc` and `$n_*` without quotes or defaults. The writing rule says to quote a variable set from a command substitution with a default inside `[ ]`. Here an empty value only makes the test fail and the verdict NOK, so it is harmless. If the author changes it, the default must be a value that fails. `${n_broken:-0}` would turn an empty count into OK in the checks that expect 0; `"${n_broken:--1}"` would not. Round 1 did not raise these lines, so this is optional.

### N-3: the length comment is wider than its use

[Line 37](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/1cd0bec5ad3573aa1db556d5d919cfabd5e1cdd0/shell/_40_guava/cbrd_28275/cases/cbrd_28275.sh#L37) says that a value of N characters takes N + 12 bytes. That holds for incompressible values whose length is a multiple of 4, such as 5000 and 5500. For other lengths it is N + 10, N + 11 or N + 13. The TC uses only 5000 and 5500, so the verdicts are correct. Only the comment could mislead someone who changes the lengths.

### N-4: backticks around `pwd`

Lines 137 and 190 use an unquoted `` `pwd` `` (shellcheck SC2046 on line 137). `"$(pwd)/$db"` is the usual form. Line 137 was already in round 1, so this is cosmetic.

## Unverified risks

- **U-1: a stale copy of a marker after page compaction (low).** `spage_compact ()` moves records with `memmove` and does not clear the old bytes. If vacuum compacts the heap page of `t`, an old copy of row 100 or 101 could stay in free space. `grep -obUa` would then find the marker twice, `find_stub_length` would print nothing, and the TC would abort with NOK. This can never give a false OK. It did not happen in the two runs above, in the author's six runs (three debug and three release), or in the CI pod run of the round-1 head (which had row 100 only). If it ever shows up, one fix is to put rows 100 and 101 in a table that gets no UPDATE or DELETE.
- **U-2: the new head has not run in the CI pod.** The runs above were on a host, not in the CI pod. The next CI run of the engine PR will cover it.

## Coverage

| Path | Owner | What was checked | Evidence | Result |
|---|---|---|---|---|
| `shell/_40_guava/cbrd_28275/cases/cbrd_28275.sh` (added) | coordinator, reviewer-tc | the rulebook (`AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, `shell/rules/writing-rules.md` at the head) | read; `bash -n`; `shellcheck` | N-1 to N-4 |
| same file, checks 1 to 4 | reviewer-tc (source), reviewer-replay (runs) | the verdicts tell a broken chain check from a working one | engine source at `b84c608725`; release runs at the engine PR head and with a mutated chain check | holds |
| same file, `find_stub_length`, `write_stub_length` | reviewer-tc, coordinator | correct offset and bytes; abort on failure | probes under `bash` and `sh` | holds |
| `shell/_06_issues/_26_2h/cbrd_28275/cases/cbrd_28275.sh` (deleted) | coordinator | nothing of the TC is left at the old place | `git ls-tree` at the head | holds |
| PR body | coordinator | T-5: run results and left-out scenarios | PR body at the snapshot | holds |

Shared question: "Do checks 3 and 4 reach `oos_check_chain ()`, and do they fail when it is broken?" reviewer-tc (Opus) answered from source, and reviewer-replay (Sonnet) answered by running the TC on a mutated build. Both answered yes.

Not covered: a debug-build run (the author reports three), and the CI pod for the new head (U-2).

## Budget accounting

- Mode: bounded. No absolute budget was given, and no hard cap was enforced.
- Agents: 2, with no retries. reviewer-tc (Opus, `xhigh` effort) targeted about 30 to 40 minutes and took about 13 minutes. reviewer-replay (Sonnet) targeted about 60 minutes and took about 16 minutes, including the release build. The coordinator ran the rulebook review, a `printf` probe, the CI lookup, adjudication and this report.
- Usage per agent is unknown. The account is shared, so usage cannot be attributed to single agents.
