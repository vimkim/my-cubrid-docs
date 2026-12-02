# Code review — CUBRID/cubrid#8832 [CBRD-28266] Check on the server a request to change system parameters before applying it

- Goal: review engine PR #8832 (author hornetmj) and its TC PRs, draft only (no GitHub post, no my-cubrid-docs push).
- Snapshot: base `743afa76c3e96dbb4c1f7c08b47f0f82d495ec50` / head `39b0e012260cef64b3e1503d1bee940c648edc26` (merge base = base). Patch sha256 `3aaf2861a9d314ea25ae003ac862d293d18965d105afb58fd5e7cdbe1d522b70`, 11 files +545/-18. Rechecked 2026-12-02: PR head and base unchanged.

## Verdict

- **Verdict: `no-confirmed-findings`** — no P0/P1/P2 defect. One confirmed P3 behavior change not documented by the PR (F1) and two documentation/test-infra notes (F2, F3), all non-blocking.
- **Follow-up review required: no.** Optional: the author decides whether F1 is intended and documents it (or clamps).
- Most consequential result: the server-side re-check is sound — unpack failure paths, range parity with the client, DBA rule parity, catalog-read snapshot pairing and the caller's transaction are all safe in the inspected scope. A legitimate request from csql/CAS/HA applier/utilities is not newly refused, except DBA requests whose value is outside the **server's own** limits for `max_request_worker` / `max_request_concurrency` (F1).

## Confirmed findings

### F1 [P3] `max_request_worker` / `max_request_concurrency`: values accepted by the client and applied before are now refused (not in the PR's compatibility list)

- Location: `src/base/system_parameter.c:5358-5392` (table, limits differ by `SERVER_MODE`), enforced by the new `sysprm_check_server_assignments` → `prm_check_stored_range` at `src/base/system_parameter.c:9282`.
- Cause: both parameters are `PRM_FOR_SERVER | PRM_USER_CHANGE`. The CS client table has lower limit 1 / no upper limit / default 1; the server table has `[system_core_count, CSS_MAX_CLIENT_COUNT]`. The client accepts, the server now refuses. `=default` and `=min` resolve to the client's 1, so they are always refused on any host with more than one core.
- Before the PR the server applied the value and `concurrency_slot_daemon_task::tune_parameters` (`src/thread/concurrency_slot.cpp:862-870`) clamped it to `[cores, 4000]` (reviewer source evidence, not replayed).
- Reproduction (level 4, coordinator replay, 80-core host, DBA, debug builds, scratch DBs):
  - head 39b0e012: `SET SYSTEM PARAMETERS 'max_request_concurrency=default'` → `ERROR: ... Unknown system parameter or bad value.`; `'max_request_concurrency=2'` → same; `'max_request_worker=5000'` → same; `'max_request_concurrency=200'` → OK; control `'data_buffer_neighbor_flush_pages=16'` → OK. Evidence: `evidence/rt-compat1.txt`.
  - base proxy 7bfcaf7 (6 commits before the merge base; none touch system_parameter/db_admin/authorization except an unrelated OOS parameter): all three → `Execute OK`. Evidence: `evidence/rtb-compat1.txt`.
- Impact: low. The new refusal is consistent with the server's limits, but the PR's Remarks list every other behavior change for standard clients (NaN/inf, int lists, unit overflow, definer-rights SP, `min`/`max`, test_mode) and not this one; `=default` for these two parameters now always fails.
- Suggested action: add to the Remarks compatibility list (or make the client table share the server's limits / have the server clamp). Independently found by Systems (SYS-1) and Compat (COMPAT-1).

### F2 [P3, docs] `unit_tests/AGENTS.md` module table not updated

`unit_tests/AGENTS.md` "Adding a Catch2 Module" step 4 says to add the module to the table; `system_parameter/` is not added. (The table is already stale for `worker_pool_elastic/`, `system_catalog/`.) Source-only, level 2.

### F3 [info, environment] The Catch2 module does not compile on glibc ≥ 2.34 hosts

On this host (Rocky 9.6, glibc 2.34) `unit_tests/system_parameter/test_main.cpp` fails: Catch2 v2.11.3 `catch.hpp:10763: call to non-constexpr function sysconf` (`MINSIGSTKSZ`). Evidence: `evidence/ut-compile-error.txt`. The PR follows the documented template (`test_main.cpp` holds only `CATCH_CONFIG_MAIN` + include), so this is a repository template limitation, not a PR defect. Modules `json_builder`, `stream_session`, `double_write_buffer` add `#define CATCH_CONFIG_NO_POSIX_SIGNALS`; doing the same here would let the test build on Rocky 9. With that define added by hand, the test passes: **8 test cases, 44 assertions** (`evidence/ut-run.txt`, `evidence/ut-list.txt`).

## Safety facts and effects outside the diff

| Effect | Safety fact | Owner | Evidence |
|---|---|---|---|
| Unpack failures (bad prm_id, int-list count) | Partial list freed once; failing entry never linked; `*assign_values_ptr` NULL; handlers free NULL safely; GET handler replies count 0 + `PRM_ERR_BAD_VALUE`; client skips unpack on rc≠0 | Systems | L3 source |
| Server range check vs client | Same stored-unit value compared with same limits for int/keyword/bigint/time/-1/DIFFER_UNIT float (`bt_oid_buffer_size` ceilf rounding identical); only table-divergent params differ (F1) | Systems + Compat (shared challenge, sonnet + opus, both independently found F1) | L3 source, L4 for F1 |
| DBA rule | `need_dba = !FOR_CLIENT \|\| !FOR_SESSION` equals the client's classification; DBA user takes `logtb_am_i_dba_client` fast path | Concurrency + Compat | L3 |
| Internal producers | csql/SQL SET, SET NAMES/TIME ZONE/TRACE, CAS default/restore (client-only or client+session), HA applier (server user "DBA"), force params (GET only), reconnect (session params via SES_CHECK_SESSION, not PRM_SET) — none newly refused | Compat | L2-3 |
| `cdc_find_user_info` catalog read snapshot | Builds only a local snapshot (transaction snapshot not fixed under RR); vacuum hold released on every exit and before the borrowed tran's commit; caller's transaction never committed/aborted (borrow only when `tran_index == NULL_TRAN_INDEX`) | Concurrency | L3 source |
| `db_user` locks on SET path (candidate CONC-1) | Same lock set on base and head: u1 DBA-group member, autocommit off, server param SET holds S locks on 3 `_db_user` rows + IS on class at both revisions; concurrent `ALTER USER u1` times out on **both** base and head. Head only raises re-entry counts (2 vs 1). → pre-existing (client-side check), not introduced | Coordinator replay | L4 (`evidence/rt-conc1-*.txt`, `evidence/rtb-conc1-*.txt`) |
| util_common.c overflow guards | No accepted value is UB on cast; only literals rounding to 2^64/2^63 refused; createdb/addvoldb callers already handle ER_FAILED | Systems | L4 (standalone probe of verbatim production functions) |
| prm_check_range time-unit INT64 read | Only callers pass INT64 for time-unit ints (`sysprm_generate_new_value`); `sysprm_check_range` external callers pass UINT64 size params | Systems | L3 |
| Mixed versions | Same major.minor required; rc handling unchanged on clients; older clients have ≤ prm ids | Compat | L2 |

Unproven but non-material: the RR snapshot fix (S2) is shown by source only (no isolation test run); MULTI_CONN sub-client user-name not traced; `cubrid paramdump` not traced (calls none of the touched functions).

## Already acknowledged by the PR (not counted as findings)

test_mode server-side judgment; definer-rights SP refused (`ER_PRM_CANNOT_CHANGE`); `min`/`max` wrong-unit (`log_checkpoint_interval_secs=min`); no `reqlen` bound in request unpack (SYS-3, pre-existing); session parameters at login unchecked (CBRD-28264); DBA-group judgment trusts client-sent user name (CBRD-28136); refusal error code is `ER_PRM_CANNOT_CHANGE`/`BAD_VALUE` instead of `ER_AU_DBA_ONLY` (COMPAT-3).

## Coverage and verification

See [coverage.md](coverage.md) and [manifest.md](manifest.md); TC PR reviews are in [tc-reviews.md](tc-reviews.md). Paths written `evidence/...` name files in the reviewer's local run directory (not published); the decisive output of each is quoted in [Appendix A](#appendix-a-evidence-excerpts). Checks run (coordinator):

| Check | Revision / config | Result | Artifact |
|---|---|---|---|
| Build `cubrid`, `cubridsa`, `cubridcs` (debug_gcc preset, scratch dir) | head | pass, no warnings in touched files | `evidence/build-libs.log` |
| Full build + install (JDK17 for PL engine; JDK27 default fails Gradle — host issue) | head | pass | `evidence/build-full.log`, `evidence/install.log` |
| Unit test `test_system_parameter` | head, + `-DCATCH_CONFIG_NO_POSIX_SIGNALS` workaround | 8/8 cases, 44 assertions pass; as-is fails to compile on glibc 2.34 (F3) | `evidence/ut-run.txt`, `evidence/ut-compile-error.txt` |
| F1 runtime | head vs base proxy 7bfcaf7 | refused at head, accepted at base | `evidence/rt-compat1.txt`, `evidence/rtb-compat1.txt` |
| CONC-1 runtime (lockdb + concurrent ALTER USER) | head vs base proxy | identical blocking on both → rejected as introduced | `evidence/rt-conc1-*.txt`, `evidence/rtb-conc1-*.txt` |
| TC #4568 `cbrd_28266.sql` via csql | head | expected refusal/accept sequence for all 7 cases | `evidence/tc4568-csql.log`, `evidence/tc4568-sequence.txt` |
| TC #5270 `lock_timeout.txt` via csql vs answer | head | identical after removing timing lines (format_csql_output strips them) | `evidence/tc5270-diff-filtered.txt` |
| gha-ci | head 39b0e012 | **not run** at head; previous head 3e4149d all suites SUCCESS; `Check TC PRs` FAILURE (TC Merge Gate, expected until TC PRs merge) | `evidence/cubrid-ci-status.txt` |

Not run: base-side run of TC #4568 (author's table reports NOK at base); isolation test of the RR snapshot fix; HA runtime.

## Dropped / rejected candidates

- Concurrency: CONC-1 (P3 lock exposure) — rejected by replay as pre-existing (identical behavior at base). 0 others.
- Compat: COMPAT-1 merged into F1; COMPAT-2 (`min`/`max` unit) and COMPAT-3 (error code) already in PR Remarks; session-param unpack gap → CBRD-28264 (acknowledged).
- Systems: SYS-1 merged into F1; SYS-2 already in Remarks; SYS-3 pre-existing and in Remarks; documented-standard note → F2.

## Budget

Bounded mode, no hard cap enforced. Agents: 3 in-process reviewers (Systems sonnet ~75 tool calls, over its ~40 target; Concurrency opus ~40; Compat opus ~51, over its ~45 target), 0 retries. Coordinator: build + 2 runtime environments + TC replays. Per-agent usage measured only as subagent tokens (Systems 266k, Concurrency 119k, Compat 156k); account-level quota telemetry unavailable. Storage/perf and Recovery roles not applicable (no page/WAL/redo/undo change).

## Appendix A: evidence excerpts

Environment: Rocky Linux 9.6, glibc 2.34, 80 cores; debug_gcc builds; scratch databases `rvdb` (en_US.utf8) on private ports; head = 39b0e012260c built from this PR, base proxy = 7bfcaf7c8c install (6 commits before the merge base; the intervening commits do not touch `system_parameter.c` parameter checks, `db_admin.c`, authorization, `log_manager.c` or `log_tran_table.c`).

**A1. F1 at head (`evidence/rt-compat1.txt`)**, `csql -u dba rvdb -c "set system parameters '<x>'"`:

```
max_request_concurrency=default  -> ERROR: "max_request_concurrency=default": Unknown system parameter or bad value.  exit=1
max_request_concurrency=2        -> ERROR: "max_request_concurrency=2": Unknown system parameter or bad value.        exit=1
max_request_worker=5000          -> ERROR: "max_request_worker=5000": Unknown system parameter or bad value.          exit=1
max_request_concurrency=200      -> Execute OK.  exit=0
data_buffer_neighbor_flush_pages=16 (control) -> Execute OK.  exit=0
```

**A2. F1 at base proxy 7bfcaf7 (`evidence/rtb-compat1.txt`)**: the same first three statements → `Execute OK. ... Committed.` `exit=0` each.

**A3. CONC-1 replay, head vs base.** Setup: `create user u1 groups dba`. Session u1 with `--no-auto-commit`: `set system parameters 'data_buffer_neighbor_flush_pages=16'`, then `cubrid lockdb`, then a concurrent `csql -u dba` running `set transaction lock timeout 3; alter user u1 password 'x';`, then rollback.

```
head (rt-conc1-u1-server-alter.txt):
ERROR: Your transaction (index 2, DBA@dev2|2911840) timed out waiting on X_LOCK lock on instance 0|833|4 of class _db_user. You are waiting for user(s) U1@dev2|csql(2911797) to finish.
base (rtb-conc1-u1-server-alter.txt):
ERROR: Your transaction (index 2, DBA@dev2|3005013) timed out waiting on X_LOCK lock on instance 0|833|4 of class _db_user. You are waiting for user(s) U1@dev2|csql(3005006) to finish.

lockdb, locks held by the u1 transaction (head | base):
_db_user 0|833|4  S_LOCK count 2 | S_LOCK count 1
_db_user 0|833|2  S_LOCK count 1 | S_LOCK count 1
_db_user 0|833|1  S_LOCK count 2 | S_LOCK count 1
class _db_user    IS_LOCK count 5 | IS_LOCK count 3
```

Controls at head: the same flow as `dba` (fast path), or as u1 with the session parameter `query_trace=yes`, shows no `_db_user` locks, and the concurrent DDL succeeds.

**A4. Unit test.** As written, on glibc 2.34:

```
<build>/unit_tests/catch2-prefix/src/catch2/single_include/catch2/catch.hpp:10763:58: error: call to non-'constexpr' function 'long int sysconf(int)'
<build>/unit_tests/catch2-prefix/src/catch2/single_include/catch2/catch.hpp:10822:45: error: size of array 'altStackMem' is not an integral constant-expression
```

With `-DCATCH_CONFIG_NO_POSIX_SIGNALS` added to the `test_main.cpp` compile only: `Passed all 8 test cases with 44 assertions.` (exit 0).

**A5. Library build at head**: `cmake --build <scratch> --target cubrid cubridsa cubridcs` exit 0. No compiler warning in `system_parameter.c`, `util_common.c`, `network_interface_sr.cpp`, `log_manager.c` or `log_tran_table.c`.
