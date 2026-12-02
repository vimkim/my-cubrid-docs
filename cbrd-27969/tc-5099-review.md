# TC review: CUBRID/cubrid-testcases-private-ex#5099 (CBRD-27969, develop shell TC)

**Goal:** review the shell testcase `cbrd_27969` for the engine fix [CUBRID/cubrid#8694](https://github.com/CUBRID/cubrid/pull/8694) at TC head `79c314fbc7`. The TC compiles a C client against the C API and calls `db_find_unique ()`, `db_find_multi_unique ()` and their other forms on indexes of different key shapes. Check that it covers each index shape the engine change handles, that its verdicts tell a correct result from a wrong one, that it follows the neighbouring C API shell TCs, and that it cleans up.

**Main result:** the TC does its job. Each of the 20 lookup checks compares the client's one output line with an exact expected line, so the checks are not always OK. The expected lines match the engine head `6422fabbaf` when traced through the source. The TC covers the primary key, a descending unique index, a non-unique index, a multi-column index, a function index, a prefix length index and a filter index. The prefix and filter checks are new since the earlier engine review, and they cover F1 of that review. The setup, the compile step and the cleanup follow the suite. Earlier revisions of the TC passed in gha-ci on two earlier engine heads. The current revision has not run yet, because gha-ci has not run on engine head `6422fabbaf`.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. GitHub review: `APPROVE` with two non-blocking remarks.
- **Follow-up review required:** no. Before the merge, run `test_shell` on engine head `6422fabbaf` (or later) to get a gha-ci result for this TC revision. A new review is needed only if the head moves.

## Snapshot

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid-testcases-private-ex#5099](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5099), author `cubrid-tc-sync-bot` (TC branch for #8694), draft, base `develop` |
| Head | `79c314fbc7624df31cd232636f83db049d844788` |
| Merge base | `5136a30b3f3a3c4c4076339c60e1eb2eb6f5c871` (develop tip at review `45e2da368d`; develop has no other `cbrd_27969` file) |
| Changed paths | `shell/_06_issues/_26_2h/cbrd_27969/cases/cbrd_27969.c` (+191), `shell/_06_issues/_26_2h/cbrd_27969/cases/cbrd_27969.sh` (+180) |
| Engine PR | [CUBRID/cubrid#8694](https://github.com/CUBRID/cubrid/pull/8694), base `develop`, head `6422fabbaf1bad11145794ca889166b0b2313804` |
| Earlier reviews | Engine review [code-review-pr8694.md](code-review-pr8694.md) at engine `abf044abcd` and TC `80163a4b1`. Since then, engine commit `6422fabbaf` excludes prefix length and filter indexes, and TC commit `79c314fbc` adds checks 2-3..2-5 and 4-4..4-6 for them |
| Existing reviews on #5099 | `hornetmj`: APPROVED |

## Confirmed findings

None.

## Non-blocking remarks

| ID | Kind | Remark |
|---|---|---|
| N-1 | test hygiene, `cbrd_27969.sh:87` | The setup removes only the directory (`rm -rf $db`) before `cubrid_createdb -r`. It does not stop a server or delete a database left registered by an earlier run that stopped in the middle. This can happen on a pre-fix server, which asserts. The neighbouring C API TC `cbrd_27445.sh` runs `cubrid server stop` and `cubrid deletedb` before `createdb` for this reason. CI starts from a clean environment, so this matters only for local reruns. |
| N-2 | bounded waits, `cbrd_27969.sh:78` | Each client runs without a time limit. The pre-fix runs ended (in the earlier engine review, all 15 checks NOK without a hang), so no hang was seen. `timeout 60 ./$prog ...` would bound a client that waits on a server that is stopping. This is optional, because `cbrd_27445` does not use a limit either. |

## Checks performed

### 1. What the engine PR changes and what the TC must catch

#8694 changes `src/object/object_accessor.c` only. At head `6422fabbaf`:
- `find_unique_index ()` (used by `db_find_unique ()`, `db_find_unique_write_mode ()` and `db_dfind_unique ()`) takes an index only if it has one attribute and `index_keys_attribute_values ()` is true. That means no function index, no prefix length (`attrs_prefix_length[0] == -1`) and no filter predicate. Otherwise the lookup returns `ER_OBJ_INDEX_NOT_FOUND`.
- `obj_find_multi_attr_internal ()` uses the same filter. With one attribute, it sends `values[0]` itself as the key, not a midxkey. It checks the type with `find_unique_key_matches ()` (`ER_TP_CANT_COERCE`). When no index matches, it sets `ER_OBJ_INVALID_ARGUMENTS`.

Before the fix, the lookup sent a single value to a midxkey index (or a midxkey to a one-column index), and a debug server asserted in `btree_compare_key ()`. On a prefix index, the intermediate head `abf044abcd` returned a wrong row or missed the row (F1 of the engine review).

### 2. Does the TC exercise it, and does it tell pre-fix from fixed?

I traced every check through the head source (`find_unique ()`, `obj_find_multi_attr_internal ()`, and the wrappers in `db_obj.c`):

| Checks | Table and index | Expected at `6422fabbaf` | Before the fix |
|---|---|---|---|
| 1-1..1-3 | `t_comp`: PK (id), unique (id, s) | `found one`: the UNIQUE pass skips the 2-column index, and the PK pass finds the row | assertion: the 2-column unique index came first |
| 1-4 | `t_desc`: unique (id desc), then unique (id, s) | `found one` | assertion (the TC creates the indexes in this order so the 2-column one comes first) |
| 1-5 | `t_idx`: unique (id, s), index (id) | `found one` through the INDEX pass | assertion |
| 2-1, 2-2 | `t_rev` (s, id); `t_fn` char_length(s) | `ER_OBJ_INDEX_NOT_FOUND` | assertion, or a lookup in the function index |
| 2-3, 2-4 | `t_pfx` (s(2)), values `'one'` and `'on'` | `ER_OBJ_INDEX_NOT_FOUND` | `abf044abcd`: `ER_OBJ_OBJECT_NOT_FOUND` / `found one` (wrong row) |
| 2-5 | `t_flt` (id) where id > 10 | `ER_OBJ_INDEX_NOT_FOUND` | `abf044abcd`: `ER_OBJ_OBJECT_NOT_FOUND` (`db_find_unique ()` keeps the warning) |
| 3-1..3-3 | one attribute on `t_pk` / `t_comp` | `found one`: the value is the key | assertion: a midxkey sent to a one-column index |
| 3-4 | (id, s) on `t_comp` | `found one`: a midxkey on the 2-column index | same result (control) |
| 4-1 | NULL on `t_pk` | `not found`: `db_find_multi_unique ()` clears `ER_OBJ_OBJECT_NOT_FOUND` | assertion |
| 4-2 | BIGINT on `t_pk` | `ER_TP_CANT_COERCE` | assertion or coercion error |
| 4-3..4-6 | one attribute on `t_fn`, `t_pfx` (`'one'`, `'on'`), `t_flt` | `ER_OBJ_INVALID_ARGUMENTS` | `abf044abcd`: `not found` / `found one` (wrong row) / `not found` |
| 5 | `csql -C` count on `t_pk` | `1` | fails after the server goes down |

The new checks (2-3..2-5, 4-4..4-6) fail on engine `abf044abcd`/`c808c816ef` and pass on `6422fabbaf`, so they test the last engine commit. The `'on'` value takes the same path on the fixed engine as `'one'` (the index is rejected before the value is used). It still has a purpose: it is the value that returned the wrong row before the fix.

The earlier engine review ran the 15-check revision `80163a4b1` with the native shell runner: 15/15 OK on head `abf044abcd`, 15/15 NOK on base `e23905d89a` (the first lookup stops the server, and the next checks cannot connect).

### 3. Verdict logic

`check_lookup ()` joins the client's stdout and stderr into one line and compares it with the exact expected text (`[ "$got" = "$3" ]`). A crash, an unknown check name, a connection error or an extra line gives NOK and prints the line it got. Setup failures (createdb, row count, the count of 9 named indexes in `db_index`, compile, server start) call `abort_test`, which writes NOK and cleans up. The row check uses a cross join of the 8 tables, so it is 1 only if each table has exactly one row. No check is always OK.

### 4. C program

- Error handling: a failure of `db_login ()`/`db_restart ()`, `db_find_class ()`, `db_get_attribute_descriptor ()` or `db_get ()` prints `error <code> <message>`. That never equals an expected line, so it gives NOK. A NULL result separates `not found` (no error) from a named or numbered error.
- Each check maps to one table and one call. I checked the `strncmp`/`strcmp` order. `multi1_comp` goes to `t_comp`, the other `multi1*` checks go to `t_pk`, and `unique`, `unique_write`, `dunique` and `multi2` fall through to `t_comp`.
- Resources: it frees the attribute descriptor and calls `db_shutdown ()` on every path after the restart. The `DB_VALUE`s it builds own no memory except `got`, which it clears.
- Headers: `dbi.h` and `error_code.h`. Both are installed by `cs/CMakeLists.txt`, and `cbrd_27445.c` on develop includes `error_code.h` the same way.

### 5. Suite conventions

- The folder `shell/_06_issues/_26_2h/cbrd_27969/cases/` follows the `_26_2h` neighbours. Base `develop` matches the engine PR's base.
- `. $init_path/init.sh`, `init test` and `finish` are present. `cubrid.conf` is not changed, so it needs no backup.
- Compile: `xgcc -lcubridcs -o $prog $prog.c`. This is the most common form on develop (34 uses of `xgcc -lcubridcs -o $file ${file}.c`). The CTP `xgcc` wrapper adds the `$CUBRID` include and library paths. The TC checks that the binary exists (`[ -x $prog ]`) instead of checking the exit code, which works the same here.
- Cleanup: `do_cleanup` stops the server, deletes the database and its directory, and removes the binary and logs. It runs on both the normal path and the abort path. See N-1 for cleanup before the run.
- Database name `db27969` is specific to the TC. No ports or fixed sleeps are used.

### 6. Flakiness

The TC uses no timing. Each check is a separate client on a running server with one row per table. The results do not depend on concurrency or on the build type: they come from index selection on the client and from `find_unique_key_matches ()`. See N-2 for the time limit.

### 7. CI evidence

| Source | Result |
|---|---|
| `gh pr checks 5099` | no checks reported (TC repository) |
| `cubrid-tcc history cbrd_27969` | PASS at TC `80163a4b1` on engine `abf044abcd` (run 45579653059). PASS at TC `917e84f6f` on engine `c808c816ef` (run 45624204026, shard 24) |
| Engine #8694 at `6422fabbaf` | static checks pass. `Check TC PRs` fails, as expected while the TC PR is open. No gha-ci run on this head (`cubrid-ci status`: build and test suites NOT OBSERVED, the previous `test_shell` failure at `c808c816ef` is in other TCs: `cbrd_27744_sa`, `cbrd_21506_dml_07`) |

The current TC revision `79c314fbc` has not run in CI. Its new checks need engine `6422fabbaf`: on `c808c816ef` they would correctly give NOK.

## Limitations

- I did not build or run CUBRID. The expected results of the 6 new checks come from source tracing at `6422fabbaf`, not from a run. The 15 older checks have runtime evidence from the earlier engine review and from two gha-ci PASS results.
- I did not check the claim that `db_find_multi_unique_catalog ()` asserts on a table other than `_db_histogram` beyond reading the `assert` in `obj_find_multi_attr_internal ()`. Its code is shared with the two forms that the TC calls.
- Pre-existing behavior outside the PR (partitioned tables, superclass lookups: U3 and U4 of the engine review) is not covered, as expected.

## Proposed GitHub review (not posted)

**Event:** `APPROVE`

**Body:**

```markdown
### TC 리뷰 요약

- **판정:** 승인. 확인된 결함 없음, 비차단 의견 2건.
- **검토 대상:** head `79c314fbc7` (base `develop`), 엔진 PR CUBRID/cubrid#8694 head `6422fabbaf`.

**주요 발견**
- 20개 조회 체크가 모두 클라이언트 출력 한 줄을 기대 문자열과 정확히 비교하므로, 항상 OK가 되는 체크는 없습니다.
- PK, 내림차순 unique, 일반 인덱스, 다중 컬럼, 함수 인덱스, prefix length 인덱스, 필터 인덱스를 모두 다룹니다. 새로 추가된 prefix/필터 체크(2-3~2-5, 4-4~4-6)는 `abf044abcd`에서는 NOK, `6422fabbaf`에서는 OK가 되도록 기대값이 맞습니다 (`index_keys_attribute_values ()` 기준 소스 추적).
- `xgcc -lcubridcs` 컴파일, `init`/`finish`, 서버 중지와 `deletedb` 정리 모두 주변 C API shell TC(`cbrd_27445`)와 같은 방식입니다.

**검증**
- 엔진 head 소스로 체크별 기대값 추적 (`find_unique ()`, `obj_find_multi_attr_internal ()`, `db_find_multi_unique ()`의 not-found 처리).
- gha-ci: 이전 TC 리비전 `80163a4b1`(엔진 `abf044abcd`)과 `917e84f6f`(엔진 `c808c816ef`)에서 PASS.

**한계**
- 현재 TC 리비전 `79c314fbc`와 엔진 `6422fabbaf` 조합은 아직 CI에서 돌지 않았습니다. 머지 전에 엔진 PR에서 `test_shell` 실행 결과를 확인하면 좋겠습니다.
- 직접 빌드/실행은 하지 않았습니다.
```

**Inline comments:**

- `shell/_06_issues/_26_2h/cbrd_27969/cases/cbrd_27969.sh:87`

  ```markdown
  (비차단) 이전 실행이 중간에 끝나 서버가 떠 있거나 DB가 등록된 채로 남으면 (pre-fix 서버 assertion 등) `createdb -r`이 실패할 수 있습니다. `cbrd_27445.sh`처럼 시작 전에 `cubrid server stop $db`와 `cubrid deletedb $db`를 한 번 실행해 두면 로컬 재실행이 안전해집니다.
  ```

- `shell/_06_issues/_26_2h/cbrd_27969/cases/cbrd_27969.sh:78`

  ```markdown
  (비차단, 선택) 클라이언트 실행에 시간 제한이 없습니다. 지금까지 hang은 없었지만, `timeout 60 ./$prog ...`로 감싸면 서버가 내려가는 중에 클라이언트가 기다리는 경우에도 TC가 끝납니다.
  ```
