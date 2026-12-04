# CBRD-27981: snapshot 없는 OOS reader와 tail-first 회수의 겹침 — develop 재검증과 reader 쪽 수정

- 질문: MVCC snapshot 없이 OOS chain을 읽는 호출자가 회수 도중의 chain을 읽을 수 있는가? 읽을 수 있다면, head stamp만 확인하는 reader가 연속 chunk에서 다른 chain의 바이트를 돌려주거나 해제된 페이지에서 멈출 수 있는가?
- 독자: [CBRD-27981](https://jira.cubrid.org/browse/CBRD-27981)을 닫을지 정할 사람, 수정 PR 리뷰어.
- 기준: `CUBRID/cubrid` `develop` [`64f49d2054`](https://github.com/CUBRID/cubrid/commit/64f49d2054) (OOS가 develop에 들어온 뒤, PR #8493(ADR-0011)은 아직 열려 있음). 수정은 branch `vimkim/cubrid:CBRD-27981`.
- 명세: `cubrid-oos-context/OOS-CONTEXT.md` (SHA-256 `78b064ff…4198`, Last updated 2026-11-30), §2 "Accepted identity checks (CBRD-26950)".
- 조사일: 2026-12-04 (Asia/Seoul).
- 이전 조사: [null-snapshot-reader-investigation.md](../cbrd-27781/null-snapshot-reader-investigation.md) (PR #8434 head `94ed2ea46`, `443073283`, `feature/oos-merge` 기준). 아래 "develop 재검증"이 무엇을 다시 확인했는지 적는다.

## 결론

**겹칠 수 있다. 그래서 reader 쪽을 고쳤다(branch `CBRD-27981`, commit `2096884a17`).**

- develop `64f49d2054` 에서 회수 중인 chain과 겹칠 수 있는 snapshot 없는 reader가 둘 있다. (1) MVCC가 꺼진 `_db_ha_apply_info` 를 fixed가 아닌 scan(join, subquery, index scan)으로 읽는 SELECT와 applylogdb UPDATE의 commit 회수. (2) 로그 이미지의 OOS stub을 `heap_attrinfo_read_dbvalues` 로 푸는 CDC·flashback과 vacuum 회수. 작은 page DB의 `_db_serial` 은 ALTER SERIAL과 조건부로 겹친다.
- 겹친 reader는 head stamp 검사를 통과한 뒤, 링크 stamp를 보지 않고 일반 fix로 연속 chunk를 읽는다. 수정 전 엔진에서 실제 회수 코드로 회수 도중 상태를 만들고 읽어 보니 세 가지가 재현되었다. 다른 chain이 재사용한 slot의 바이트가 **오류 없이** 값으로 반환되었고, 해제된 페이지에서 `pgbuf_fix` assert가 났고, metadata로 재사용된 페이지에서 `spage_get_record` assert가 났다(debug 빌드, 아래 "검증").
- 수정은 연속 chunk도 head처럼 확인한다. 해제 허용 fix로 잡고, page type을 확인하고, 앞 chunk 링크의 stamp와 순번·길이를 payload 복사 전에 비교한다. 불일치는 모두 assert 없이 `ER_HEAP_OOS_CORRUPTED_RECORD` 로 끝난다. 이것으로 명세 §2의 conformance gap도 닫힌다.
- JIRA 결론 권고: "겹치는 reader 있음 → reader 쪽 확인으로 수정"(2026-11-12 결정대로). 수정 PR이 merge되면 Resolved로 옮긴다. JIRA는 이 작업에서 직접 바꾸지 않았다.

## 회수와 reader가 어긋나는 지점 (develop `64f49d2054`, 수정 전)

### reclaimer는 링크마다 stamp를 확인하고, reader는 head만 확인한다

- chunk header의 `next_chunk_stamp` 는 다음 chunk가 가진 identity stamp다. 이 값을 쓰는 곳은 `oos_insert_across_pages` 하나다. chain을 tail부터 쓰면서 방금 넣은 chunk의 stamp를 다음(앞쪽) chunk의 링크에 넣는다([oos_file.cpp:2467-2526](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/storage/oos_file.cpp#L2467-L2526)). 따라서 온전한 chain에서는 모든 링크 stamp가 그 링크가 가리키는 chunk의 stamp와 같다. no-logging 적재에서 stamp가 반복될 수는 있어도 링크와 chunk가 어긋나지는 않는다. 같은 값을 그대로 복사하기 때문이다.
- reclaimer `oos_collect_chain_prefix` 는 링크의 stamp가 맞을 때만 다음 chunk로 간다. 페이지는 `oos_fix_expected_chunk` → `oos_fix_page_if_oos` 로 해제 허용 fix하고 page type을 먼저 본다([oos_file.cpp:3428-3480](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/storage/oos_file.cpp#L3428-L3480), [3498-3576](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/storage/oos_file.cpp#L3498-L3576)). `oos_delete_chain` 은 모은 chunk를 tail부터 지우고 head를 마지막에 지운다([3606-](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/storage/oos_file.cpp#L3606)). 지운 slot은 곧바로 재사용될 수 있다(ADR-0008 결정 1). develop에서는 빈 페이지가 `oos_reclaim_empty_pages` 로 해제될 수도 있다([1744-](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/storage/oos_file.cpp#L1744)).
- reader `oos_read` / `oos_read_many` 는 head만 `oos_fix_page_if_oos` 로 fix하고 `oos_check_head_header` 로 stamp, chunk 순번, 전체 길이를 본다([2861-2891](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/storage/oos_file.cpp#L2861-L2891)). 연속 chunk는 `oos_read_within_page` 가 일반 `pgbuf_fix(OLD_PAGE)` 로 읽고([2784-2801](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/storage/oos_file.cpp#L2784-L2801)), `oos_read_across_pages` 는 chunk 순번과 전체 길이만 assert한 뒤 비교한다. 링크의 `next_chunk_stamp` 는 비교하지 않고, payload는 비교 전에 이미 caller 버퍼에 복사된다([2806-2846](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/storage/oos_file.cpp#L2806-L2846)).
- `oos_read_within_page` 주석은 일반 fix의 근거를 "caller가 head identity를 확인했으므로 chain은 살아 있고 링크도 온전하다"고 적는다. tail-first 회수에서는 head가 마지막까지 남으므로, 이 전제는 회수와 겹치지 않는 reader에서만 성립한다.

명세 §2는 "Reads reject stale references with `ER_HEAP_OOS_CORRUPTED_RECORD`, rather than returning another occupant's bytes"와 "Continuation fixes tolerate deallocated/retyped pages like the head fix"를 요구한다. develop의 reader는 연속 chunk에서 두 요구를 모두 지키지 않는다. 호출자가 겹칠 수 있는지와 별개로, 이것은 명세 conformance gap이다.

### 겹친 reader가 만나는 상태별 결과 (수정 전)

| 연속 chunk 상태 | debug | release |
|---|---|---|
| slot이 비어 있음 | `ER_HEAP_OOS_CORRUPTED_RECORD` (의도한 결과) | 같음 |
| 다른 chain이 slot을 재사용, chunk 순번과 전체 길이가 같음 | **오류 없이 다른 chain의 바이트를 값으로 반환** | 같음 |
| 다른 chain이 slot을 재사용, 순번이나 길이가 다름 | `assert` 로 서버 중단 | `ER_HEAP_OOS_CORRUPTED_RECORD`. 다만 그 chunk의 payload는 이미 버퍼에 복사됨 |
| 페이지가 해제됨 | `pgbuf_fix` 의 dead-page `assert (false)` 로 서버 중단 | `ER_PB_BAD_PAGEID` |
| 해제된 페이지가 같은 file의 다른 용도(예: `PAGE_FTAB`)로 재할당됨 | page type을 보지 않고 slotted page로 해석 | 같음. 쓰레기 header를 slotted page로 읽는다 |

두 번째 행은 아래 회귀 테스트가 실제 엔진 코드로 재현한다(수정 전 빌드에서 실패해야 할 테스트, "검증" 절).

## develop 재검증: 회수와 겹칠 수 있는 snapshot 없는 reader

이전 조사는 `feature/oos-merge` 판본 기준이다. 아래는 develop `64f49d2054` 에서 다시 읽은 결과다. VERIFIED는 이 판본 소스로 확인한 것, INFERRED는 추론이다. 조사는 소스 판독이고, 경합 자체를 이 판본에서 실행으로 재현하지는 않았다.

### 회수 경로 (develop)

- (a) vacuum REMOVE: heap slot을 비우는 sysop 안에서 회수 intent를 남기고 sysop commit 때 실행한다. home page latch는 commit까지 쥔다(이전 조사, 재확인 대상 아님). 빈 페이지는 그 뒤 `vacuum_oos_reclaim_empty_pages` → `oos_reclaim_empty_pages` → `file_dealloc` 으로 해제된다([vacuum.c:2018-2024](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/query/vacuum.c#L2018-L2024)). VERIFIED.
- (b) `RVOOS_NOTIFY_VACUUM`: MVCC UPDATE가 버린 chain을 vacuum이 모든 snapshot보다 오래된 뒤에 회수한다. heap page는 fix하지 않는다.
- (c) non-MVCC commit 회수: non-MVCC UPDATE/DELETE는 `heap_oos_delete_unreferenced` 로 버린 chain의 회수 intent를 남기고, commit postpone `oos_rv_reclaim_on_postpone` 이 실행한다([heap_file.c:30544-30550](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/storage/heap_file.c#L30544-L30550), [heap_oos.cpp:1040-](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/storage/heap_oos.cpp#L1040)). VERIFIED.

### 겹칠 수 있는 호출자 (develop에서 확인)

1. **`_db_ha_apply_info` 의 fixed가 아닌 SELECT vs applylogdb UPDATE (경로 c)**
   - MVCC가 꺼진 클래스다([mvcc.c:650-653](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/transaction/mvcc.c#L650-L653)). `copied_log_path` 는 `varchar(4096)` 이다. VERIFIED.
   - applylogdb의 UPDATE는 `copied_log_path` 를 SET하지 않고 WHERE에만 쓴다([log_applier.c:1997-2002](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/transaction/log_applier.c#L1997-L2002)). VERIFIED.
   - 그런데 할당하지 않은 OOS 열의 chain 재사용(CBRD-27230)은 MVCC UPDATE에만 적용된다(`reuse_oos_stubs = ... HEAP_UPDATE_IS_MVCC_OP (!mvcc_is_mvcc_disabled_class (...), ...)`, [locator_sr.c:10156-10161](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/transaction/locator_sr.c#L10156-L10161)). 따라서 이 클래스의 UPDATE는 바뀌지 않은 `copied_log_path` 도 새 chain으로 쓰고 이전 chain을 commit 때 회수한다. VERIFIED(소스). 같은 동작은 이전 조사에서 `443073283` 의 debug 빌드로 실행 확인했다(INSERT 뒤 OOS 레코드 1, UPDATE 뒤 2, commit 뒤 1).
   - fixed가 아닌 scan(join의 바깥쪽, subquery가 있는 scan, index scan)은 `cache_last_fix_page = scan_id->fixed` 로 scan cache를 시작하고([scan_manager.c:4365-4371](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/query/scan_manager.c#L4365-L4371)), 행을 COPY한 뒤 page를 놓고 OOS를 나중에 읽는다. SELECT에서 instance lock은 serial에만 건다([scan_manager.c:6353-6362](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/query/scan_manager.c#L6353-L6362)). VERIFIED.
   - 행이 OOS를 가지려면 레코드가 자동 inline target을 넘어야 한다. system class는 `oos_trigger_threshold` 와 무관하게 자동 target(16K page에서 4,060B)을 쓴다. 16K page에서는 약 3.7KB 이상의 경로가 필요하다. 발생 가능성은 낮지만 0이 아니다. INFERRED.
2. **CDC·flashback의 로그 이미지 decode vs vacuum 회수 (경로 a, b)**
   - `cdc_make_dml_loginfo` 는 로그의 undo/redo 이미지를 `heap_attrinfo_read_dbvalues` 로 푼다([log_manager.c:13675](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/transaction/log_manager.c#L13675), 13736). flashback도 같은 함수를 부른다([flashback.c:1127](https://github.com/CUBRID/cubrid/blob/64f49d2054/src/transaction/flashback.c#L1127), 1181, 1187, 1230). OOS stub을 거부하거나 건너뛰지 않으므로 `oos_read` 로 간다. snapshot도, heap page latch도, lock도 없다. vacuum은 CDC·flashback을 기다리지 않는다. VERIFIED(소스, grep).
   - 그러므로 로그 이미지가 가리키는 chain을 vacuum이 이미 회수했거나 회수하는 중일 수 있다. head가 이미 없으면 지금도 head 검사가 깨끗하게 실패한다. 회수 도중이면 연속 chunk에서 위 표의 결과가 난다. CDC는 system class를 건너뛰므로 user class가 대상이다.
   - 이 경로 전체는 CBRD-26939(PR [#8913](https://github.com/CUBRID/cubrid/pull/8913), 열림)가 OOS 값을 OOS file 대신 로그에서 읽도록 바꾸면 사라진다. 그 전까지는 이 이슈의 수정이 방어선이다.
3. **`_db_serial` 의 READ COMMITTED fixed가 아닌 SELECT vs ALTER SERIAL (경로 c)**
   - NEXT VALUE(`serial_update_serial_object`)는 `heap_attrinfo_transform_to_disk_keep_form` 으로 OOS stub을 그대로 재사용하고 chain을 버리지 않는다(CBRD-28035 결과). 그래서 NEXT VALUE는 회수를 만들지 않는다. VERIFIED(agent 판독, `heap_file.c:14818-14870`).
   - ALTER SERIAL은 일반 non-MVCC UPDATE 경로라 commit 때 회수한다. SELECT의 S lock은 READ COMMITTED에서 잡은 직후 풀린다(이전 조사 정정 절). comment가 OOS로 나가야 하므로 작은 page DB에서만 성립한다. INFERRED.

### 보호되는 호출자

| 호출자 | 보호 | 근거 |
|---|---|---|
| fixed 단일 테이블 SELECT (MVCC가 꺼진 클래스 포함) | PEEK, home page latch를 쥔 채 OOS를 읽음 | `scan_manager.c` `is_peeking = scan_id->fixed` (INFERRED, 이전 조사와 같음) |
| expand(`heap_record_replace_oos_oids`)를 쓰는 heap get | home page latch를 쥔 채 펼침 | `heap_oos.cpp:628`, `heap_file.c:8202`, `8224` |
| MVCC 클래스의 일반·parallel·page batch·cached scan | snapshot + A'. parallel/page batch/cached scan은 MVCC가 꺼진 클래스를 제외 | `px_scan.cpp:410`, `scan_manager.c:9758`, `5939` (agent 판독) |
| UPDATE·DELETE 적용(`locator_attribute_info_force`) | instance X lock | `locator_sr.c:10064-10106` |
| NEXT VALUE 읽기 | PEEK, page latch | `serial.c:1130-1170` |
| catalog PEEK 읽기(`sp_code.cpp:91`, `catalog_class.c:4974`) | page latch | 해당 줄 |

따라오지 않은 경로: `compactdb`, `dblink_global_tran_catalog.c`, `btree_load.c` 의 COPY scan(class lock으로 보호된다고 추론). reader 쪽 수정은 이 경로들이 어떻든 같이 덮는다.

### ADR-0008 B6 가정

ADR-0008의 B6 행은 "eager cleanup에는 동시 reader가 없다"고 가정한다. `_db_ha_apply_info` (그리고 작은 page DB의 `_db_serial`)에서는 이 가정이 성립하지 않는다. 수정 뒤에는 그런 reader가 다른 chain의 바이트를 받지 않고 `ER_HEAP_OOS_CORRUPTED_RECORD` 로 끝난다. 명세나 ADR의 문구를 고칠지는 별도 판단으로 남긴다.

## 수정 (branch `CBRD-27981`)

reader 쪽 확인으로 막는다(2026-11-12 JIRA 결정, 명세 §2와 일치). OOS 읽기 한 곳에서 모든 호출 경로를 덮는다.

- `oos_read_within_page` 는 연속 chunk 페이지를 head와 같은 `oos_fix_page_if_oos` 로 fix한다. 해제되었거나 OOS page가 아니면 `ER_HEAP_OOS_CORRUPTED_RECORD` 로 끝난다(`oos_stale_page_read_error`).
- `oos_read_across_pages` 는 앞 chunk의 링크(`next_chunk_oid`, `next_chunk_stamp`)를 기대값으로 넘긴다. `oos_read` 와 `oos_read_many` 는 head header의 링크로 시작한다.
- head와 연속 chunk가 같은 검사 `oos_check_chunk_header` 를 쓴다. 순서는 identity stamp, chunk 순번, 전체 길이다. 셋 다 payload를 버퍼에 복사하기 **전에** 검사하고, assert 없이 `ER_HEAP_OOS_CORRUPTED_RECORD` 로 보고한다. 링크를 따라간 reader가 회수 도중의 chain을 만나는 것은 정상 입력이기 때문이다(head의 stale reference와 같은 정책).
- 오류 뒤 재시도는 하지 않는다. JIRA DoD는 "`ER_HEAP_OOS_CORRUPTED_RECORD` 로 끝난다"를 요구한다. 오류가 난 경우 버퍼에는 앞 chunk들의 바이트, 즉 같은 chain의 바이트만 남는다.
- 주석: `oos_read_within_page` 의 잘못된 전제를 실제 근거로 고쳤고, `oos_read`/`oos_read_many`/`oos_record_header::next_chunk_stamp`(oos_file.hpp) 설명을 맞췄다.

### 비용

연속 chunk마다 해제 허용 fix의 sector 예약 확인(캐시된 volume header와 sector table page의 fix 2회)이 더해진다. 2-chunk 값 하나를 읽는 fetch는 4회에서 6회가 된다(head 1 + 확인 2 + 연속 1 + 확인 2). 이 확인을 없애거나 싸게 만드는 일은 [CBRD-28187](https://jira.cubrid.org/browse/CBRD-28187)이 head에 대해 다루고 있고, 결론이 나면 연속 chunk에도 같이 적용된다. 확인을 연속 chunk에서만 빼면 file 파괴(sector 반환) 뒤 release 빌드가 파괴된 file의 이전 image를 오류 없이 읽을 수 있다([cbrd-28011/oos-read-validation.md](../cbrd-28011/oos-read-validation.md)의 head 분석과 같은 이유). 그래서 head와 같은 fix를 썼다.

## 검증

모든 실행은 develop `64f49d2054` 위 branch `CBRD-27981` 의 debug 빌드(`debug_gcc`)에서 했다.

- **빌드 주의**: develop에서 `test_oos_vacuum_server`, `test_oos_real_vacuum_server` 두 단위 테스트가 컴파일되지 않는다. `heap_alloc_new_pages` 에 새 bestspace 인자가 생겼는데 테스트가 따라가지 않았다. 이 PR과 무관한 기존 문제이고 PR [#8895](https://github.com/CUBRID/cubrid/pull/8895)(CBRD-28605)가 고친다. 그래서 `ninja -k 0` 으로 나머지를 모두 빌드했다. 실패한 대상은 이 두 개뿐이었다.
- **새 테스트, 수정 후**: `ctest -R test_oos_identity_stamp` 38/38 통과. 새 `OosReadDuringReclaimTest` 5건 포함.
- **새 테스트, 수정 전**: `oos_file.cpp`/`.hpp` 만 develop으로 되돌리고 테스트는 그대로 둔 채 `libcubridsa` 를 다시 빌드했다. `LD_LIBRARY_PATH` 에 build tree의 `sa` 를 앞세워 설치본이 아닌 이 라이브러리를 쓰게 하고, 각 테스트를 `GTEST_FILTER` 로 따로 실행했다.

| 테스트 | 수정 전 | 수정 후 |
|---|---|---|
| `ReadThatPassesTheHeadFailsAtTheDeletedContinuation` (tail slot 비어 있음) | 통과 (이미 `ER_HEAP_OOS_CORRUPTED_RECORD`) | 통과 |
| `ReadDeliversNoBytesOfAChainThatReusedTheContinuationSlot` (같은 순번·길이의 다른 chain이 tail slot 재사용) | **실패**: `read_scalar` 가 `0`(NO_ERROR), 기대값 `-1398` | 통과 |
| `ReadFailsCleanlyAtADeallocatedContinuationPage` (tail 페이지 해제) | **중단**: `page_buffer.c:2604 pgbuf_fix_debug: Assertion 'false'` | 통과 |
| `ReadFailsCleanlyAtAContinuationPageReusedAsFileMetadata` (tail 페이지가 `PAGE_FTAB` 로 재할당) | **중단**: `slotted_page.c:3871 spage_get_record: Assertion offset_to_free_area < SPAGE_DB_PAGESIZE` | 통과 |
| `IntactMultiChunkChainReadsBackThroughEveryLink` (4-chunk 온전한 chain) | 통과 | 통과 |

  처음 한 번은 수정 전 실행에서 모두 통과했다. 테스트가 build tree가 아니라 수정본으로 설치된 `$CUBRID/lib/libcubridsa` 를 읽었기 때문이다. OOS 로그에 수정본에만 있는 메시지(`oos_stale_page_read_error`)가 찍힌 것으로 확인했고, 위처럼 라이브러리 경로를 고정해 다시 실행했다.
- **OOS 단위 테스트 전체, 수정 후**: `ctest -E '^(test_oos_vacuum_server|test_oos_real_vacuum_.*)$'` 75/75 통과(313초). 제외한 7개는 위 빌드 문제로 실행 파일이 없는 테스트다.
- **정적 검사**: cppcheck, clang-tidy(bugprone), 중복 코드 검사에서 새 지적 0건. 복잡도 증가 표시 없음.
- **코드 스타일**: CI의 astyle 옵션(`.github/workflows/codestyle.sh`)으로 바뀐 세 파일에 차이 없음.
- SQL 수준의 경합 재현(`_db_ha_apply_info`, CDC)은 하지 않았다. 같은 틈은 이전에 serial 경로에서 SQL로 재현되었다([race-repro.md](../cbrd-28035/race-repro.md), reader 오류 354건·492건).

## 남은 것

- **성능**: 연속 chunk마다 sector 예약 확인(fix 2회)이 더해진다. 코드로 계산한 값이고 측정하지 않았다. 리뷰에서 요구하면 release 빌드로 multi-chunk 값 scan의 fetch 수와 시간을 잰다. 확인 자체를 싸게 만드는 일은 CBRD-28187.
- **재시도**: 오류 뒤 행을 다시 읽어 재시도하지 않는다. `_db_ha_apply_info` 를 읽는 SELECT가 드물게 `ER_HEAP_OOS_CORRUPTED_RECORD` 를 받을 수 있다(수정 전에는 틀린 값이나 assert). 재시도는 호출자마다 행 재읽기가 필요해 이 이슈 범위 밖이다.
- **근본 경로**: CDC·flashback은 CBRD-26939(#8913)가 OOS 값을 로그에서 읽게 바꾸면 이 경로를 타지 않는다. `_db_ha_apply_info` 는 MVCC가 꺼진 클래스의 UPDATE에도 할당하지 않은 열의 chain 재사용을 넓히면 회수 빈도가 준다(틈은 남음).
- **ADR-0008 B6 문구**: "eager cleanup에는 동시 reader가 없다"는 가정이 `_db_ha_apply_info` 에서 성립하지 않는다는 점을 OOS 명세 저장소에 반영할지 정한다. 이 작업에서는 명세를 고치지 않았다.
- ADR-0011(PR #8493)이 merge되면 live file의 페이지는 해제되지 않는다. 그래도 file 파괴와 page type 확인 때문에 해제 허용 fix는 필요하다.
