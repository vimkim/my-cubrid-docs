# Delta code review: CUBRID/cubrid#8901 (CBRD-28107) at `b89f039094` and TC CUBRID/cubrid-testcases-private-ex#5372 at `65ed62610a`

Review goal: re-review the two PRs after the author answered the first review ([pr-8901-review.md](pr-8901-review.md), engine head `e6af3b90b2`, TC head `927a1ffbb9`, both APPROVED). Check that the new commits change no reviewed behavior, that the review notes they answer are answered correctly, and that the revised TC still passes on the engine head.

## Snapshot

| Item | Engine PR #8901 | TC PR #5372 |
|---|---|---|
| Base | `667c37be36d3d61d160cec9e38f12e0e205438b2` (`develop`) | `027be7b4408765537646ad5260353c2644c28a4a` (`develop`) |
| Head | `b89f0390947a1508eaac35fac9f7d4e2b9ca0e75` | `65ed62610a3e6ed71d077d603e1ea83a87241207` |
| Merge base | `667c37be36` (= base) | `027be7b440` (= base) |
| Comparison | `git diff 667c37be36d3d61d160cec9e38f12e0e205438b2 b89f0390947a1508eaac35fac9f7d4e2b9ca0e75` (2 files, +35/-7) | `git diff 027be7b4408765537646ad5260353c2644c28a4a 65ed62610a3e6ed71d077d603e1ea83a87241207` (1 new file, +246) |
| Previously reviewed head | `e6af3b90b20cabb69eef89e0c225b0cde579bb1a` | `927a1ffbb93e202d869075b5e571b1ebc9b1f343` |
| New commits | [`3a90443c77`](https://github.com/CUBRID/cubrid/commit/3a90443c77ed89b68248414514211ac1b1c82667) (comments only, `locator_sr.c` +7/-2) and merge `b89f039094` of `develop` `667c37be36` | `675dab0b0` (TC revision, `cbrd_28107.sh` +24/-11) and merge `65ed62610` of `develop` `027be7b44` (the TC file is identical to `675dab0b0`) |
| Snapshot time | 2026-12-10 KST | 2026-12-10 KST |

## Verdict and follow-up

- **Verdict: no confirmed findings** (blocking P0-P2: 0). Both PRs: **APPROVE**.
- **Follow-up review required: no.**
- The engine PR's code is byte-for-byte the code reviewed at `e6af3b90b2`. Only two comments changed, and both are now accurate. The develop merge is clean and does not touch the changed functions.
- The TC revision answers review notes 1-3 and most of 5 correctly. TC `65ed62610a` passes 44/44 on a debug build of engine head `b89f039094` (focused native cubrid-testkit run, verified).

## What changed and how it was checked

### Engine: the code is unchanged

- `git diff 3a90443c77 b89f039094 -- src/storage/heap_file.c src/transaction/locator_sr.c` has the same `+`/`-` lines as `git diff 7ccb5bc867 667c37be36` on those files (the develop side). `git show --cc b89f039094` is empty, so the merge resolved no conflict.
- The PR diff against the new base differs from the PR diff reviewed at `e6af3b90b2` only in the two comment blocks of `3a90443c77`.
- `cubrid-static-check 667c37be36..b89f039094`: 0 new cppcheck, clang-tidy, and clone findings; the complexity of the three changed functions is unchanged from the first review (`redistribute_partition_data` CCN 38 -> 39).

### Engine: the two new comments

| Comment | Answers | Check |
|---|---|---|
| `locator_insert_force` header: `has_index` false "skips the whole `locator_add_or_remove_index` call (the index insert, the unique statistics and the replication of the keys) and the foreign key check" | SYS-1 | Accurate. At `b89f039094`, `locator_sr.c:7190-7191` guards the single `locator_add_or_remove_index` call with `has_index`; its internal function updates `unique_stat_info` through `btree_insert` and writes `repl_log_insert` when `need_replication` (`locator_sr.c:10445-10730`). The FK check at `locator_sr.c:7204` is guarded by `has_index && !skip_checking_fk`. |
| `redistribute_partition_data`: "One snapshot still sees such a row: a REPEATABLE READ snapshot of the redistributing transaction taken before the delete committed. Until that transaction ends, its heap scans return the row and its index scans do not. Other snapshots, and every snapshot after it commits, agree." | C1 | Accurate and matches the first review's replay. See note N1 for SERIALIZABLE. |

The PR body was also revised. "키를 빼도 어느 스냅숏의 결과도 달라지지 않아" became "키를 빼도 결과가 달라지는 스냅숏이 하나뿐이라", and a new bullet describes the redistributing transaction's own RR snapshot. This resolves the C1 action.

### Engine: the develop merge

The develop range `7ccb5bc867..667c37be36` changes `heap_file.c` and `locator_sr.c` through six commits. None touches `heap_mvcc_log_redistribute`, `heap_rv_mvcc_redo_redistribute`, `redistribute_partition_data`, or the `has_index` paths of `locator_insert_force`. Two of them touch code that the first review relied on, so they were read:

- **CBRD-28586 (#8922), checkdb counts.** `locator_check_btree_entries` and `locator_check_unique_btree_entries` now skip the count comparison when a scan stopped early. The heap pass still reads through a snapshot, so a committed-deleted record without a key is still never visited. The first review's safety fact S12 holds.
- **CBRD-28240 (#8677), unloaddb heap fetch.** Adds `heap_next_1page_internal` and a file-order scan with read-ahead for unloaddb. Visibility and the redistribution scan are unchanged.

The others (CBRD-28628 LOB dir names, CBRD-28399 allocator errors, CBRD-28669 FK load-check partition locks, CBRD-28665 replication key init) do not reach the redistribution path.

### TC: revision `675dab0b0`

| Earlier TC note | Change | Check |
|---|---|---|
| 1. `exec 7>&- 2> /dev/null` discarded stderr for the rest of the script | Now `exec 7>&-` | Correct. Closing an already closed fd prints nothing in bash, so cleanup stays quiet. |
| 2. No evidence that the restart ran the redo | After the restart, the newest `$CUBRID/log/server/db28107_*.err` must be modified at or after `restart_mark` (taken before `xkill_pid`) and contain `Log recovery is started` | Correct. The message is `ER_LOG_RECOVERY_STARTED` (`msg/en_US.utf8/cubrid.msg:1201`), set at `log_recovery.c:860` only when `log_recovery` runs, which a clean start does not do. The check fails closed: a missing file or a failed `stat` gives NOK. The baseline is taken before the kill, as rule 119 of `shell/rules/writing-rules.md` asks. |
| 3. `paramdump` output compared as literal text | `interval` is parsed as the integer part after `checkpoint_interval=` (not preceded by `[a-z_]`), and compared with `-eq 3600` under `${interval:-0}` | Correct. An empty match gives 0 and NOK. |
| 5. `grep -ci error` success checks; `rm -f *.sql *.out` | `if grep -qi error FILE; then write_nok; else write_ok; fi`; `rm -f` now lists the eleven files the TC writes | Correct. Each checked file is created by a `>` redirect just before the check, so a missing file cannot turn into OK. The `rm` list matches every file the script writes. |
| 4 (unforced index plan) and 6 (OOS-free backport) | Not changed | Optional notes. Note 4's X1 coverage is still held by the forced covering scan. |

## Notes for the authors (optional, non-blocking)

- **N1 (engine comment and PR body).** SERIALIZABLE keeps its snapshot the same way as REPEATABLE READ: `logtb_invalidate_snapshot_data` returns early for `isolation >= TRAN_REPEATABLE_READ` (`log_tran_table.c:4485`), and `TRAN_SERIALIZABLE` is `0x06` (`dbtran_def.h:49`). The C1 case therefore applies to a SERIALIZABLE redistributing transaction too. "REPEATABLE READ (or SERIALIZABLE)" would be exact. Not executed.
- **N2 (TC, rule 119).** Rule 119 of `shell/rules/writing-rules.md` says the TC "reads every new server `.err` file, not only the latest one". The new recovery check reads only the newest file by mtime (`ls -t ... | head -1`). It is safe here: the killed server writes nothing after `restart_mark`, and the restarted server writes one file. In the verified run both server starts fell in the same minute (19:35), so the restart appended to the first start's `db28107_20261210_1935.err`; the check stays correct because the first start follows `createdb` and runs no recovery. Reading every file newer than `restart_mark` would follow the rule's wording.
- **N3 (TC, rule 60).** Three `[ "$(...)" ... ]` tests remain at lines 211, 213, and 227. Each produces one token or is guarded by `-n`, so none can send the TC down an OK branch. They differ from the rule's form only.

## Verification

| Check | Identity | Result | Evidence |
|---|---|---|---|
| Debug build and install | `debug_gcc` preset, engine `b89f039094` (`cubrid_rel`: `11.5.0.3328-b89f039`) | Built and installed, exit 0 | `evidence/build.log` |
| Focused shell TC `shell/_06_issues/_26_2h/cbrd_28107` (native cubrid-testkit, contained, one slot, read-only corpus) | engine `b89f039094` debug, TC `65ed62610a` | **OK 44/44.** Runner exit 0; `testkit-focused.py verify` printed `total=1 success=1 fail=0`. Assertion 25 (the new recovery check) passed: the trace shows `stat` time `1796898937 >= restart_mark 1796898934` and `Log recovery is started` found. | `evidence/tc-run/` |
| `cubrid-static-check` | `667c37be36..b89f039094` | 0 new findings | `evidence/static-check.md` |
| `cubrid-tc-rules-check` | TC `027be7b440..65ed62610a` | Exit 0; shell rules not implemented, so rules were checked by hand | `evidence/tc-rules-check.txt` |
| CI (`gha-ci`) at `b89f039094` | run 48333476671 | Builds and `test_medium` pass. `test_shell`, `test_sql`, and `test_sql_by_cci` fail on three testcases outside this PR: `cbrd_27239_roundtrip` and `cbrd_28643` (repeated failures across 75-80 PRs in 14 days, not yet triaged), and `bug_bts_14565` (known flaky). `cbrd_28107` is not among them. | `evidence/ci-tc-health-pr.txt` |

## Coverage limits

- No specialist reviewer agents were launched. The engine code under review is identical to the code that the first review's four specialists (recovery, concurrency/MVCC, systems, HA+TC) covered at `e6af3b90b2`. The delta is comments, a clean develop merge, and a 35-line TC revision, which the coordinator read in full.
- Release, ASAN, and two-node HA runs were not repeated. The first review's limits still apply.
- PRE-1 (pre-existing, filed as [CBRD-28788](https://jira.cubrid.org/browse/CBRD-28788)) is unchanged and remains outside this PR.

## Budget

Bounded default. The coordinator handled the delta alone; the build (~10 min) and one focused TC run were the main costs. One TC attempt (`pr8901-b89-1`) ended at setup because the restricted `PATH` lacked `/usr/sbin` (`ip: command not found`); it is retained and was not counted as a verdict.

## Artifacts

Run directory (local): `~/.local/state/cubrid-code-review/pr-8901-b89f039094/` (`manifest.md`, `report.md`, `verdict.json`, `evidence/`).
