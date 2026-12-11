# Code review — CUBRID/cubrid#8982 and CUBRID/cubrid-testcases-private-ex#5492 (CBRD-28496)

Goal: a full first review of the engine fix that makes `cubrid diagdb -d 8` print the class name and key of each `LOG_REPLICATION_DATA` record, and of its shell TC.

**Result: no confirmed defects in either PR.** The engine change parses the record through the shared `repl_key_unpack_log` helper, the same parser the applier and the RV dump use. The new TC passed 7/7 on a local debug build of the engine head. Every finding below is P3 and non-blocking.

## Snapshot

| | Engine | TC |
|---|---|---|
| PR | [CUBRID/cubrid#8982](https://github.com/CUBRID/cubrid/pull/8982) (author hornetmj) | [CUBRID/cubrid-testcases-private-ex#5492](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5492) (tc-sync bot, branch `tc/pr-8982`) |
| Base = merge-base | `7ccb5bc867707a637f8bd82ea8dbf30522b3466f` (develop) | `3b7d9d2075b008e37e34a3e0684921d0307afdeb` (develop) |
| Head | `5897202a99cb747c0396562c57eb3431c3aa41f0` | `b3035a7040468529e338498b22819596c76827cd` |
| Changed paths | `src/transaction/log_manager.c` (+11/−4) | `shell/_06_issues/_26_2h/cbrd_28496/cases/cbrd_28496.sh` (new, +114) |
| Comparison | `git diff 7ccb5bc8… 5897202a…` | `git diff 3b7d9d20… b3035a70…` |

## Verdict and follow-up

| PR | Verdict | Blocking | Follow-up review required |
|---|---|---|---|
| #8982 engine | `no-confirmed-findings` | 0 | **no**: every applicable invariant was covered, and no material risk remains unverified |
| #5492 TC | `no-confirmed-findings` | 0 | **no**: the P3 items below are optional hardening |

## What changed

Before the fix, `log_repl_data_dump` ([log_manager.c](https://github.com/CUBRID/cubrid/blob/5897202a99cb747c0396562c57eb3431c3aa41f0/src/transaction/log_manager.c#L6468-L6491)) read the class name from byte 0 of the payload. Since CBRD-20774, though, the writer `repl_log_insert_internal` ([replication.c](https://github.com/CUBRID/cubrid/blob/5897202a99cb747c0396562c57eb3431c3aa41f0/src/transaction/replication.c#L479-L570)) has packed the payload as follows:

`[packed key length][class name (or_pack_string_with_length)][pad to 8][key (or_pack_mem_value)][metadata length][RK digest]`, plus a magic value and the prior value for `_db_serial`.

So the dump printed `C[]` and decoded the key from the class-name bytes. For some names this ended in an assert or rc 254. The fix calls `repl_key_unpack_log` ([replication_key.c](https://github.com/CUBRID/cubrid/blob/5897202a99cb747c0396562c57eb3431c3aa41f0/src/base/replication_key.c#L301-L384)) and unpacks the key at the returned pointer. When parsing fails, it prints `Invalid replication data log`. The output format is unchanged.

## Safety facts and effects outside the diff

1. **The dumper accepts every payload routed to it.** Level 3 from source, level 5 for the exercised types.
   - All `LOG_REPLICATION_DATA` payloads come from `repl_log_insert_internal`. Its callers are the locator row and OOS items (locator_sr.c:10649/10663/11484/11502) and the serial issue and write-back (serial.c:1758/1762).
   - `RVREPL_DATA_UPDATE_START`/`END` and the three OOS markers only rename the rcvindex. They share the layout.
   - The reader does not require the digest to be last, so the `_db_serial` tails parse.
   - Execution: the coordinator's TC run at the head printed the correct class and key for INSERT (short name, long name, and hash partition), UPDATE, DELETE, and `_db_serial`.
2. **The key pointer is correctly aligned on every dump path.** This was the shared challenge. Both seats reached level 3 independently, and execution confirms it at level 5.
   - `repl_key_unpack_log` pads to MAX_ALIGNMENT relative to the start of `data`, but `or_unpack_mem_value` → `or_get_align64` aligns the absolute address. The two agree only when `data` is 8-aligned.
   - On the in-page path, `xlog_dump` uses an aligned page buffer (log_manager.c:7490). `LOG_HDRPAGE` is 16 bytes, and `LOG_READ_ADD_ALIGN` keeps offsets DOUBLE_ALIGNMENT-aligned.
   - A record that spans pages is copied into a `malloc` buffer.
   - Replication records are never zipped (`prior_lsa_gen_record`), and TDE decrypts in place.
   - Execution: `dba.tbl_with_a_longer_name` needs a 4-byte pad before the key, and it printed `K[22]`.
3. **There is no HA or server effect.** Level 2.
   - `log_repl_data_dump` is static and reached only through `xlog_dump` ← diagdb (util_sa.c:1971, SA mode).
   - The writer, log shipping, applylogdb, and the log format are unchanged.
   - `replication_key.c` is linked into every library that contains `log_manager.c` (cubrid/ and sa/ CMakeLists). The head debug build succeeded.
4. **Zero-length records are handled better.** `locator_sr.c:10664` can write a `LOG_REPLICATION_STATEMENT` record with rcvindex `RVREPL_DATA_INSERT`/`DELETE` and length 0, and that record is routed to this dumper. The base code read past it. The new code rejects `length <= 0` and prints `Invalid replication data log`.

## Confirmed findings

None.

## Non-blocking notes (P3)

### Engine #8982

- **SH-1 (P3, pre-existing, not introduced):** most records written before the RK digest are rejected, not parsed as "no digest". The PR description says old logs without the RK digest are also accepted ("RK digest 없는 옛 로그도 받음"). That is only partly true.
  - The writer before #7374 (`git show fcf619e9b6^:src/transaction/replication.c`) never trimmed `repl_rec->length` to the bytes it wrote. Unused bytes from the `OR_VALUE_ALIGNED_SIZE` estimate therefore follow the key.
  - `repl_key_unpack_log` reads those bytes as a metadata length, finds that it is not 8, and returns false.
  - Probe against the production `libcubridsa.so` at the head: a layout with no tail is accepted (`metadata=NULL`). The same layout with 4 zero tail bytes is rejected for `dba.t` and `dba.cp__p__p1` ([probe output](evidence/probe-sh1-output.txt)).
  - Evidence levels: the parser behavior is level 4. That old records carry the tail is level 3 (source).
  - Impact: diagnostic only. The base printed garbage for every record. #7374 landed on 2026-12-04, so only logs from develop builds before that date are affected.
  - Suggested action: soften the wording in the PR description or in the helper comment. No code change is needed in this PR.
- **Pre-existing, out of scope:** `or_unpack_mem_value` unpacks with no end bound (`or_init (buf, ptr, 0)`), so corrupted key bytes can over-read. The applier and the RV dump behave the same way, and the PR description already records this. `repl_debug_info` (replication.c, `#if CUBRID_DEBUG`, with no callers and no build that defines the macro) still uses the old wrong layout. It is dead code.

### TC #5492

- **F-1:** scenario 3 does not reject the new fallback line `Invalid replication data log`. That line starts with `T[RVREPL_…] ` and lands in `repl.log`, and after the fix the `C[]` test can never fail. Suggested fix: add `! grep -aqF "Invalid replication data log" repl.log`.
- **F-2:** the result of `wait_until 60 …` after `heartbeat stop` is not checked (line 86). A slow stop would show up as seven unexplained NOKs. Suggested fix: `|| abort_tc "the server did not stop: …"`.
- **F-3:** `log.dump` is removed before the verdicts (line 92). On a nonzero rc, the NOK message has no diagdb error text.
- **F-4:** setup is checked only through the last `NEXT` row. An earlier DDL failure appears only as "no record".
- **F-5:** the piped interactive answers (`printf '1\n-1\n-1\n-1\ny\n' | cubrid diagdb -d 8`) can spin until timeout if the prompts change. cbrd_28328 already uses the non-interactive form `cubrid diagdb -d 8 -- $db 1 -1 -1 -1 < /dev/null`. The piped form also has precedent (`_02_dump_type`).
- **F-6 / F-7 (metadata):** the first line of the PR body has no JIRA link (shell/AGENTS.md:34), and the "Revise" commit has no body. Both are cosmetic under squash merge.
- **Not covered by the TC; the shared layout makes this acceptable:** multi-row UPDATE (`UPDATE_START`/`END`), the OOS markers, composite keys, and the serial write-back with a prior value.

## Checks run

| Check | Revision / configuration | Result | Artifact |
|---|---|---|---|
| Build and install, `debug_gcc` (`just configure-build-and-install`) | engine 5897202a99cb | exit 0 | run dir `evidence/build-head.log` |
| `cubrid-static-check 7ccb5bc8… 5897202a…` | after the build | cppcheck 0, clang-tidy bugprone 0, CPD 0, lizard 0 (`log_repl_data_dump` CCN 1→2), exit 0 | [static-check](evidence/static-check.md) |
| Focused native shell run (testkit, contained, `scenario_disk=on`) of `shell/_06_issues/_26_2h/cbrd_28496` | engine 5897202a99cb debug; TC b3035a704046; CTP 3c2e991 | 7/7 assertions OK; `testkit-focused.py verify`: total=1 success=1 fail=0; runner exit 0 | [tc-head-verify](evidence/tc-head-verify.txt) |
| `repl_key_unpack_log` layout probe (SH-1) | head `libcubridsa.so` | as described above, exit 0 | [probe](evidence/probe-sh1-output.txt) |
| `cubrid-tc-rules-check --branch b3035a70… --base 3b7d9d20…` | TC head | PASS, 0 errors (shell suite not implemented, so the rulebook was applied manually) | TC reviewer report |
| Existing CI (author-reported, at head) | gha-ci at 5897202a99cb | build, test_medium, and test_shell pass. test_sql and test_sql_by_cci fail only on `cbrd_28239.sql`, which also fails at merge-base develop. The TC Merge Gate is blocked by the draft or open TC PRs by design. | PR body; outside the code verdict |

Not run: the TC against a base build. The fail-before evidence is the author's NOK 7/7 (debug and release) plus the source argument in the TC reviewer report. Also not run: two-node HA, a release build, and `RVREPL_OOS_REUSE`. None of these changes the verdict, because the dump reads only the log, and its parse is shared and layout-identical.

## Coverage

See [coverage.md](coverage.md). Every changed path has an owner. Concurrency, recovery, storage, and performance are not applicable: diagdb runs in SA mode against a stopped database, and the change only formats log records it reads, with no log production or page writes. Reviewer reports: [engine](reviewers/engine-systems-ha.md), [TC](reviewers/tc.md).

Dropped candidates: the engine reviewer rejected three hypotheses (the serial tail breaking the parse, a metadata over-read, and applier memcpy alignment). The TC reviewer cleared the hostname, port, cleanup, and conf-restore concerns because they match neighbor cbrd_28322, which has 1299 PASS and 0 FAIL. Q-1, which `cp` partition receives id 33, is documentation only, since the check accepts `p[01]`.

## Budget

- Mode: bounded. No absolute budget was given, and no hard cap was enforced.
- Agents: 2 subagents with no retries. The engine reviewer (opus) used about 118k tokens and took 6.4 min. The TC reviewer (sonnet) used about 193k tokens and took 8.9 min.
- Coordinator usage is not measured. It covered the build (about 20 min of wall time), the static check, one contained TC run, one probe, and adjudication.
- Both targets were met (engine about 25 min, TC about 20 min).
