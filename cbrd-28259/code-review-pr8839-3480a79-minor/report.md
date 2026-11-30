# Code review: CUBRID PR #8839 at `3480a79914` (CBRD-28259), minor-verification round

**Goal.** This round of the cubrid-pr-flow self-review gate for [CUBRID/cubrid#8839](https://github.com/CUBRID/cubrid/pull/8839) verifies the Option-A cleanup commit `3480a79914`. It confirms that the commit adds no new P0, P1 or P2 regression and that it resolves the attempt-2 minor items it targets.

**Most consequential result.**
- The cleanup commit itself is correct:
  - It resolves M2: `-886` is now a filtered insert error. On head, each `-886`-filtered load keeps exactly the unique rows with exact statistics, where base silently lost rows.
  - It resolves M3, the BU-lock comment.
- Verifying the same mechanism exposed **F2 [P2]**, a defect in the PR itself, introduced by `1200a78d99`:
  - Setup: a user filters an insert-time error other than a unique violation, and a row raises it while a partition is loaded in the batch path. For example, a function-index expression fails on a row's data.
  - Result: head drops the whole batch silently and reports `0 object(s) failed`.
  - Reproduced: base loads 99 of 100 rows into the partition; head loads 0.
- Earlier rounds missed F2. It is the general form of the `-886` case the cleanup commit fixed only for unique violations.

## Verdict and follow-up

- **Verdict:** `changes-required`.
- **Findings:** P0 0, P1 0, **P2 1 (F2)**, P3 0. Blocking count 1.
- **Follow-up review required:** no further investigation is needed. F2 has a retained reproduction, and the cleanup commit is verified. The F2 fix needs a normal delta review in the next gate round.
- **Cleanup commit `3480a79914`:** no regression. M2 and M3 are resolved.
- **Carried minor items:**
  - M1, the PR description: not yet updated at this head; it does not depend on code.
  - M4, the CDC note: unchanged.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #8839 (draft, open), `CBRD-28259` → `develop` |
| Base = merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Previous reviewed head | `ca127dd6ed8299fe5844b3c47ffc44c6d8f1cfc1` ([attempt-2 report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28259/code-review-pr8839-ca127dd-a2/report.md)) |
| Head | `3480a79914409749eaa9c6e1e9f022042d638fa3` (child of `ca127dd6ed`) |
| Full comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 3480a79914409749eaa9c6e1e9f022042d638fa3`: `load_server_loader.cpp`, `load_server_loader.hpp` and `locator_sr.c`, 21 lines added and 37 removed. Patch sha256 `57a9a8b6…2d6f`. |
| Incremental comparison | `git diff ca127dd6ed8299fe5844b3c47ffc44c6d8f1cfc1 3480a79914409749eaa9c6e1e9f022042d638fa3`: `load_server_loader.cpp` (comment, `:405-407`) and `locator_sr.c` (`has_errors_filtered_for_insert ()`). Patch sha256 `4f2c2115…4d57`. |
| Snapshot time | 2026-12-01T00:00+09:00; base and head rechecked before publication |

## Cleanup commit verification

**`has_errors_filtered_for_insert ()`** ([`locator_sr.c:16925-16938`](https://github.com/CUBRID/cubrid/blob/3480a79914409749eaa9c6e1e9f022042d638fa3/src/transaction/locator_sr.c#L16925-L16938)) now returns true when either `-670` or `-886` (`ER_UNIQUE_VIOLATION_WITHKEY`) is filtered.

Source check by the reviewer:
- `-886` has only two producers, `btree.c:34586-34595` and `34656-34668`. Both are unique-violation branches guarded by `print_key_value_on_unique_error`.
- The error filter looks up the actual `er_errid ()` (`load_error_handler.cpp:174-190`).
- A filtered `-886` therefore takes the same per-row `SINGLE_ROW_INSERT` path as `-670`, whose statistics were verified in attempt 2.
- The function compiles as C++17. The reviewer compiled a standalone copy with no warnings, and the coordinator's debug build passed. The function has one caller, `load_server_loader.cpp:1004`.

Execution by the coordinator:
- Builds: head debug `11.5.0.3142-3480a79` and base debug `11.5.0.3139-7bfcaf7`.
- Config: a private copy of the workenv `cubrid.conf` with `print_key_value_on_unique_error=yes`, passed through `CUBRID_CONF_FILE`.
- Each load: `cubrid loaddb -C -u dba -d <obj> --error-control-file=<file containing -886> <db>`.

| Table (input: 1000 unique rows + duplicates) | Base: rows / loaddb report / index header | Head: rows / loaddb report / index header |
|---|---|---|
| Ordinary `tn` (PK), 10 duplicate PKs | **910** / "1000 inserted… 0 failed" / **1001** | 1000 / 1000 inserted / 1000 |
| Ordinary `tu` (PK + UNIQUE), 10 new-id duplicate-u + 10 duplicate-id | **0** / "0 inserted, 0 failed" / **1001** (both indexes) | 1000 / 1000 / 1000 (both) |
| Partition `to__p__p1` (PK), 10 duplicate PKs | 1000 / 1000 | 1000 / 1000 |
| Partition `tpu__p__p0` (PK (id,u) + UNIQUE (u)) | 1000 / 1000 | 1000 / 1000 |
| Control: ordinary `trb`, only `-670` filtered | Session fails with the `-886` message, so the parameter was active | Same |
| `cubrid checkdb -S` | exit 1 | **exit 0** |

At `ca127dd6ed` the partitions would have shown the base ordinary-table result, as the commit message records (910 rows). This commit therefore removes a regression for partitions and fixes the same pre-existing loss for ordinary tables.

**BU-lock comment** ([`load_server_loader.cpp:405-407`](https://github.com/CUBRID/cubrid/blob/3480a79914409749eaa9c6e1e9f022042d638fa3/src/loaddb/load_server_loader.cpp#L405-L407)): accurate.
- For a partition, `heap_get_class_partitions ()` returns count 0 because a partition has no subclasses (`heap_file.c:13539-13544`). So nothing is locked when a partition is loaded.
- Root rows are rejected with `-1395` (`:905-911`).
- The re-lock of the root itself (`partitions[0]`) is redundant and harmless.

## Confirmed findings

### F2 [P2]: a filtered non-unique insert error drops a whole partition batch silently

- **Location:** [`load_server_loader.cpp:1004-1066`](https://github.com/CUBRID/cubrid/blob/3480a79914409749eaa9c6e1e9f022042d638fa3/src/loaddb/load_server_loader.cpp#L1004-L1066), `server_object_loader::flush_records ()`, batch branch. The decision is made at `:1004`, `:1006`.
- **Introduced by** `1200a78d99`, the PR's first commit, which removed `|| pruning_type != DB_NOT_PARTITIONED_CLASS` from the per-row branch condition. **Not** introduced by `3480a79914`.
- **Preconditions:**
  - `loaddb -C` into a partition, HA off (the default).
  - An `--error-control-file` lists an error code other than `-670`/`-886`.
  - That error is raised inside `locator_multi_insert_force ()` for one row of a batch.
  - Example: a function index whose expression fails on a row's value. `TO_DATE (s, 'YYYY-MM-DD')` on `'bad-date'` raises `-784` from `heap_eval_function_index ()` during the index insert (`heap_file.c:21376-21405`).
- **Mechanism:**
  - `has_errors_filtered_for_insert ()` matches only unique violations, so the batch branch runs.
  - On the failure, `m_error_handler.on_failure ()` sees a filtered error and keeps the session alive.
  - `log_sysop_abort ()` then rolls back every row in the batch, and `flush_records ()` returns.
  - The skipped rows are counted neither as inserted nor as failed.
  - On base, partitions always used the per-row branch, so only the bad row was skipped.
- **Violated intent:** the error control file skips the rows that raise the listed error. It does not discard other valid rows. The PR claims "결과 데이터는 바뀌지 않고" (result data unchanged).
- **Reproduction:** retained in `coordinator/probe-fidx/`, with `run.sh`, inputs, and per-build outputs.
  - Schema: `CREATE TABLE tf (a INT, s VARCHAR(20)) PARTITION BY RANGE (a) (PARTITION p0 VALUES LESS THAN (1000), PARTITION p1 VALUES LESS THAN MAXVALUE); CREATE INDEX i_tf ON tf (TO_DATE (s, 'YYYY-MM-DD'));`
  - Ordinary control: the same table `tfo` with the same index.
  - Input: 100 rows, row 50 with `s = 'bad-date'`.
  - Unfiltered run: `Line 101:Two arguments are mismatched.` (message 784), exit 3, on both builds.
  - Filtered run: `cubrid loaddb -C -u dba -d tf_p0.obj --error-control-file=<file containing -784> <db>`.

  | Build | `tf__p__p0` rows | loaddb report | Ordinary `tfo` rows |
  |---|---|---|---|
  | base `7bfcaf7c8c` | **99** | "Total 99 object(s) inserted, 0 object(s) failed", exit 0 | 0 (pre-existing) |
  | head `3480a79914` | **0** | "Total 0 object(s) inserted, 0 object(s) failed", exit 0 | 0 |

- **Coordinator replay:** this run is the coordinator's own execution of the reviewer's proposed probe (SR-1), against the pinned head and the base, with identical inputs.
- **Impact:**
  - Up to one full batch of valid rows (10,240 rows per batch with default settings, as the attempt-2 crash probe showed) is silently missing after a load that reports success.
  - Every batch with at least one such row is lost.
  - It is reachable whenever an insert-time data-dependent error is filtered. Function-index evaluation is the reproduced case.
  - For ordinary classes the same loss exists on base. F2's regression is the extension to partitions.
- **Fix direction**, either of:
  1. Take the per-row branch whenever any error is filtered, for example `insert_errors_filtered = !m_session.get_args ().m_ignored_errors.empty ()`. This makes the `-670`/`-886` allow-list unnecessary. It also fixes ordinary classes, with the per-row cost of attempt 2 (about 20% in debug) only for loads that filter errors.
  2. In the batch branch, when the failure is a filtered error, abort the batch's system operation and retry that batch through the per-row loop. This keeps batch speed for clean batches.
- **Regression check to add:** a partition load with a function index, one bad row, and the error filtered. Expect `COUNT(*)` = valid rows.

## Safety facts and effects outside the diff

| ID | Fact | Evidence | Status |
|---|---|---|---|
| SF-A | `-886` is raised only for unique violations | `btree.c:34586-34595, 34656-34668`, level 2 | Holds |
| SF-B | A filtered `-886` is skipped per row exactly like `-670` | `load_error_handler.cpp:174-190`, level 3; level 5 (table above) | Holds |
| SF-C | The broader filter only moves loads to the existing per-row path | Level 3; level 5 | Holds |
| SF-D | Errors checked in `finish_line ()` (`-1109`, `-631`, `-1395`) never reach the batch path | `load_server_loader.cpp:905-921, 1237`, level 3; `-1109` level 5 in attempt 1 | Holds. These are not F2 triggers. |
| SF-E | Statistics and HA analysis from attempt 2 (SF1-SF7) apply unchanged to the `-886` case | Level 3 | Holds |

## Minor and non-blocking items

- **M1 (carried, PR description):** still describes the per-row path as `MULTI_ROW_INSERT` and ordinary tables as unchanged. It should also mention `-886` and the F2 fix once that is made.
- **M4 (carried, note):** partition batch loads emit no CDC supplemental INSERT records, the same as ordinary tables.
- M2 and M3 are resolved by `3480a79914`.

## Coverage and verification

See [coverage.md](coverage.md).

**Reviewers.** One combined reviewer, loader-locator (opus), covered the 10-line delta. No second seat or shared challenge question: the delta is one filter function and one comment, and the coordinator's runtime probes on head and base served as the independent check.

**Checks run:**
- Head `just build-and-install` (debug_gcc): passed.
- `-886` probe on head and base: table above.
- Function-index probe on head and base: F2.
- `checkdb -S`: head exit 0, base exit 1 (base inflation).
- Reviewer: standalone C++17 compile of the function, exit 0, with expected outputs.

**Not run:**
- HA (source only; `op_type` does not affect replication, per attempt 2 SF6).
- Release build.
- Other F2 triggers beyond function indexes (source only).

## Unverified risks and dropped candidates

- **Reviewer:** 0 candidates against the cleanup commit. One source-only risk, SR-1, which the coordinator reproduced and promoted to **F2**; the reviewer had proposed P3. The coordinator raised it to P2 because valid rows are silently lost and the load reports success. Five hypotheses were rejected with evidence.
- No material unverified risk remains.

## Budget accounting

- **Mode:** bounded default. No explicit limit and no hard cap were enforced.
- **Agents:** 1, loader-locator (opus): about 29 tool calls, 86k tokens, about 3 minutes, within its target of about 40 calls and 15 minutes. No retries.
- **Coordinator:** one incremental build, three probe sets on head and base, adjudication, and publication. Usage was not measured separately.

## Artifacts

- **Local run directory:** `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8839-3480a79914-a2/`. It holds the manifest, patches, `build.log`, the reviewer report and evidence, and `coordinator/probe`, `probe-base` and `probe-fidx` with their raw outputs.
- **Published with this report:** `manifest.md`, `coverage.md` and `reviewers/loader-locator.md`.
