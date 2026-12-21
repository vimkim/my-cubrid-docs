# CUBRID 엔지니어링 프로젝트 제안서: Storage·MVCC·Log 근본 재설계와 Active-Active 아키텍처

| 항목 | 내용 |
| --- | --- |
| 문서 종류 | 엔지니어링 프로젝트 제안서 (아키텍처 감사 결과 + AA 모델 선택 + 단계별 로드맵) |
| 기준 소스 | CUBRID `develop` `dd84074ab80659cbc9300d01b36803c032a7a06c` (2026-12-10 커밋, CBRD-28773) |
| 분석일 | 2026-12-13 (Asia/Seoul) |
| 분석 방법 | 읽기 전용 정적 분석. 빌드, 실행, 소스 수정 없음. 4개 트랙 병렬 조사 후 Space Lead 교차 검증 |
| 추적 | work-tracker #1258 |
| 대상 독자 | CUBRID 엔진 개발팀, 아키텍처 의사결정자, HA/복제 담당자 |
| 상세 증거 | [부록 A Storage](appendix-a-storage.md), [부록 B Vacuum/MVCC](appendix-b-vacuum-mvcc.md), [부록 C Logging/Recovery/HA](appendix-c-logging-recovery-ha.md), [부록 D AA 컨텍스트](appendix-d-aa-context.md) |

이 제안서의 모든 결함 ID(`S##`, `V##`, `LG-##`, `HA-##`, `RC-##`, `AA-##`)는 부록의 같은 ID 절로 연결된다. 부록에는 각 결함의 `file:line`, 심볼, 메커니즘, 심각도, AA 모델별 영향, 단계별 해결안이 있다. 줄 번호는 모두 `dd84074ab8` 기준이다.

> **2026-12-22 코드 팩트체크 정정 노트 (`develop` `ee957d8b63` 기준)**: 아래 본문(`dd84074ab8` 기준)은 역사적 기록으로 유지한다. 이후 머지된 `#9050`·`#8731` 반영 사항과 `V23`·`AA-24`·`LOG_CS`·`pgbuf`·HA 현행 동작 정정은 [factcheck-2026-12-22.md](factcheck-2026-12-22.md)를 먼저 확인한다.

---

## 0. 요약 (Executive Summary)

### 0.1 결론

1. **AA 모델: (b) Shared-Nothing Multi-Master를 목표로 선택한다.** 첫 제품 형태는 노드별로 쓰기 소유권(테이블, 파티션, 키 범위, 테넌트)을 나누는 **Partitioned-Write AA**로 한다. 구현 경로는 현재 HA 파이프라인(`copylogdb`/`applylogdb`/heartbeat)을 컴포넌트 단위로 교체하여 (b)로 진화시키는 것이다. 범용 충돌 인증(certification) 기반 Multi-Master는 그 다음 단계의 선택 사항이다.
2. **(a) Shared/Disaggregated-Storage AA(RAC/Aurora/PolarDB)는 별도 장기 연구 트랙으로 보류한다.** 차단 요소가 page buffer, lock manager, log, MVCC, space manager, catalog라는 엔진 핵심 런타임 전부에 걸쳐 있다(Storage 9건, Vacuum 7건, AA 컨텍스트 10건). 점진 개선으로 도달할 수 없고 사실상 새 엔진이 필요하다.
3. **(c) 현 HA 확장은 목표 아키텍처로 채택하지 않는다.** 현재 HA는 4개 독립 계층(복제 발행 게이트, 서버 쓰기 게이트, HA 상태표, heartbeat)에서 단일 writer를 강제한다(AA-01, HA-01). 이 불변식을 깨는 순간 (c)는 (b)가 된다. 따라서 (c)는 목표가 아니라 (b)로 가는 이행 수단이다.
4. **AA와 무관하게 단일 노드 엔진 자체에 근본 결함이 있다.** 가장 큰 것은 다음 세 가지다. (1) 물리 주소(OID = volid/pageid/slotid)가 행 정체성, 인덱스, lock 이름, 로그 레코드, 클라이언트 프로토콜에 그대로 쓰인다. (2) MVCC 구버전이 WAL 안에 있다(`prev_version_lsa`). 이 때문에 reader, vacuum, 로그 아카이브 보존이 한 수명에 묶인다. (3) 커밋이 durable해지기 전에 다른 트랜잭션에 보인다(V4, RC-04, LG-04).
5. **즉시 시작할 Phase 0 프로젝트가 있다.** release 빌드에서 vacuum worker가 무한 재시도에 빠지는 현재 코드 버그(V13a), 작업을 조용히 버리는 잠재 결함(V14), 한 줄짜리 확정 버그(V23, AA-24)가 확인되었다. 데이터를 덮어쓸 수 있지만 현재 도달 경로가 확인되지 않은 방어 공백(S02, S17)도 있다. 모두 정적 확인이며 재현은 하지 않았다. 항목별 분류는 [9.3절](#93-phase-0-분류-정정)에 있다. 모두 디스크와 프로토콜 호환을 유지하면서 `develop`에 착지할 수 있다.

### 0.2 핵심 수치

| 트랙 | 결함 수 | Critical | (a) 차단 | (b) 차단 | (c) 차단 |
| --- | --- | --- | --- | --- | --- |
| A Storage | 25 | 7 | 9 | 3 | 0 |
| B Vacuum/MVCC | 23 | 단일 노드 0, AA 기준 7 | 7 | 5 (applier가 MVCCID를 재부여하면 0) | 0 |
| C Logging/Recovery/HA | 25 | 3 | 3 | 2 + 인증 필요 1 | 3 |
| D AA 컨텍스트 | 24 | 16 | 10 | 11 (소유권 분할 시 대부분 회피) | 5 |
| 합계 | 97 | - | 29 | 21 | 8 |

차단 개수만 보면 (c)가 가장 적다. 그러나 (c)의 차단 8건은 "단일 writer"라는 설계 불변식 자체이므로 이를 해소하면 (b)의 요구사항이 그대로 따라온다. 판단 기준은 개수보다 **차단 요소가 어디에 있고, 제약으로 회피할 수 있는가**이다. 상세는 [5.3절](#53-차단-요소의-위치-분석)에 있다.

### 0.3 권장 시작 프로젝트

| 순서 | 프로젝트 | 근거 결함 | 크기 | 호환성 |
| --- | --- | --- | --- | --- |
| P0-1 | Release 빌드 결함과 방어 공백 묶음: `vacuum_heap` 무한 재시도(현재 버그), vacuum block 버퍼 가득 참(잠재 결함), `spage_insert_for_recovery` 점유 슬롯 검사와 `pgbuf_invalidate_bcb` "todo" 분기(방어). 함께 정리: B-tree vacuum 오류 정책, `disk_reserve_sectors` 자가 복구, `dwb_read_page` 도달 불가 분기 | V13a, V14, S02, S17 (정리: V13b, S22, S19) | S | 무변경 |
| P0-2 | 한 줄 버그 수정: `complete_sub_mvcc` 필드 오기입, `css_check_ha_log_applier_working` 의 `\|\|` | V23, AA-24 | XS | 무변경 |
| P0-3 | Vacuum, horizon, 아카이브 보존 관측성: horizon 보유 트랜잭션, 최고령 미처리 block, vacuum이 잡은 아카이브 수, TDE 대기 | V7, V10, V11, V12, LG-10 | S | 무변경 |
| P0-4 | HA 발산 가시화: PK 없는 테이블 경고, `fail_counter` 노출, `ha_apply_on_conflict={skip,stop,quarantine}` | HA-02, HA-05, AA-04, AA-06 | S–M | 기본값 유지 |
| P0-5 | Split-brain 설정 가드: ping host 없는 2노드 HA 경고 또는 거부 | AA-02 | XS | 설정 검증 |
| P0-6 | vacuum slot-undo TLA+ 모델을 현재 `develop` 형태로 재동기화 | V17, S03 | S | 해당 없음 |
| P1-1 | 커밋 경로 정리: unique-stats 로깅을 `complete_mvcc` 밖으로 이동, "보임→durable" 창 측정, CBRD-28065 | V5, V4, LG-04 | M | 무변경 |
| P1-2 | `LOG_CS` 분리: HA writer 대기를 `LOG_CS` 밖으로, drain과 write/fsync 분리 | LG-02, LG-03 | M | 무변경 |
| P1-3 | 복제 레코드 v2(추가형): origin id, commit seq, 프로토콜 버전 handshake, 원본 `repr_id`와 schema hash 검증 | HA-01, HA-08, AA-03, AA-05 | M | 추가형 |
| P1-4 | Serial과 AUTO_INCREMENT 노드별 offset/stride 파라미터 | HA-07, AA-10 | S–M | 파라미터만 |

---

## 1. 배경과 질문

CUBRID는 단일 writer + 비동기/동기 로그 복사 HA 구조다. 고객 요구는 쓰기 확장, 무손실 failover, 지리 분산 쪽으로 이동하고 있다. 동시에 최근 1년간 OOS(Out-of-row Overflow Storage) 통합, vacuum slot undo, 2PC saved space, HA applier 결함이 반복되었다. 이 결함들은 개별 버그가 아니라 공통 구조 원인에서 나온다는 의심이 있었다.

이 제안서가 답하는 질문은 다음과 같다.

1. Storage, Vacuum/MVCC, Logging/Recovery/HA에 코드로 증명되는 근본 구조 결함은 무엇인가.
2. 세 가지 AA 모델 중 CUBRID 코드 제약에 비추어 어떤 모델이 현실적인가.
3. 디스크/프로토콜 호환을 지키는 점진 개선(Phase A), 메이저 버전 포맷 재설계(Phase B), AA 런타임(Phase C)을 어떤 순서로 진행해야 하는가.

범위 밖: 쿼리 최적화기, broker 내부 성능, OLAP/HTAP 로드맵(관련 문서: [../olap-htap-roadmap/htap_olap_roadmap.md](../olap-htap-roadmap/htap_olap_roadmap.md)).

## 2. 방법과 증거 기준

- **소스**: `develop` `dd84074ab8` 를 읽기 전용으로 조사했다. 빌드, 데몬 실행, 소스 수정은 하지 않았다.
- **트랙**: Herdr Space `w32N` 의 4개 병렬 탭이 각자 하위 에이전트를 써서 조사했다. Storage(부록 A), Vacuum/MVCC(부록 B), Logging/Recovery/HA(부록 C), 기존 문서와 AA 전제 코드(부록 D)다.
- **증거 기준**: 모든 결함에 `file:line`, 심볼, 단계별 메커니즘, 심각도, AA 모델별 영향, Phase별 해결안을 요구했다. 코드를 읽어 확인한 것은 CONFIRMED 또는 re-verified로, 코드에서 추론한 것은 **INFERRED**로 구분했다. 런타임 관찰은 없다.
- **교차 검증**: Space Lead가 결정적 인용 15곳을 `sed -n` 으로 다시 확인했다([9.1절](#91-space-lead-교차-검증)).
- **한계**: 성능 수치는 측정하지 않았다. 병목 주장(예: V5, LG-02)은 구조 근거이며 크기는 미측정이다. 재현 실험도 하지 않았으므로 V4, S02 같은 이상 현상의 실제 발생 빈도는 열린 질문이다.

## 3. 현재 아키텍처: 단일 노드 권한 지도

CUBRID의 정합성은 "한 프로세스가 모든 권한을 가진다"는 전제 위에 서 있다. 아래 그림은 AA를 위해 분산되거나 교체되어야 할 프로세스 로컬 권한(authority)을 보여 준다.

```mermaid
flowchart TB
    subgraph Proc["cub_server 한 프로세스"]
        PL["prior_lsa_mutex<br/>LSA 할당 + MVCC op 체인 + vacuum block 생성 + tdes 상태"]
        LCS["LOG_CS<br/>drain + write + fsync + archive + HA 전송"]
        MV["mvcctable<br/>MVCCID 카운터, active bitmap, horizon"]
        LK["lk_Gl lock table<br/>OID 이름, 로컬 deadlock 탐지"]
        PB["page buffer<br/>유일한 page 디렉터리, coherence 없음"]
        DC["disk_Cache<br/>미기록 free sector 권한"]
        CT["boot_Db_parm, classname hash<br/>catalog 앵커와 이름 유일성"]
        SC["serial cache<br/>row lock 없는 블록 예약"]
    end
    WAL[("단일 WAL<br/>물리 redo/undo + 구버전 + HA 포인터 + CDC + vacuum 체인")]
    VOL[("볼륨 파일<br/>fcntl 단독 잠금")]
    HB["heartbeat<br/>점수 기반 master, quorum 없음"]
    PL --> WAL
    LCS --> WAL
    MV --> WAL
    PB --> VOL
    DC --> VOL
    HB -.->|"split-brain 시 SIGKILL"| Proc
```

| 권한 | 위치 | 결함 ID |
| --- | --- | --- |
| LSA 전순서와 vacuum/MVCC 체인 | `src/transaction/log_append.cpp:1407-1589` `prior_lsa_next_record_internal` | LG-01, V9 |
| MVCCID 발급 | `src/transaction/mvcc_table.cpp:624-634` `mvcctable::get_new_mvccid` (`log_Gl.hdr.mvcc_next_id`) | V1, RC-06, S10, AA-19 |
| 활성 트랜잭션 집합 | `src/transaction/mvcc_active_tran.cpp:332-367` `is_active` (모르는 ID는 active) | V2 |
| Lock과 deadlock | `src/transaction/lock_manager.c:641` `lk_Gl`, `:11053` `lock_detect_local_deadlock` | S24, AA-17 |
| Page 디렉터리와 버전 | `src/storage/page_buffer.c:8616-8629`, `src/storage/file_io.h:144-154` | S16, S17 |
| Free sector | `src/storage/disk_manager.c:159-214` `disk_Cache` | S22 |
| Catalog 앵커와 클래스 이름 | `src/transaction/boot_sr.c:123-143`, `src/transaction/locator_sr.c:175` | AA-13, AA-14 |
| Serial | `src/query/serial.c:604-606`, `:1685-1697` | AA-09 |
| 클러스터 멤버십 | `src/executables/master_heartbeat.c:1051-1057`, `:1465-1483` | AA-02 |

## 4. 근본 구조 결함

97건의 결함은 아래 10개 주제로 모인다. 각 주제는 여러 트랙에서 독립적으로 발견되었다. 같은 원인이 Storage, Vacuum, Log, HA에 다른 증상으로 나타난다.

### 4.1 물리 주소가 곧 정체성이다

- **무엇**: OID는 `struct db_identifier { int pageid; short slotid; short volid; }` (`src/compat/dbtype_def.h:1055-1060`)인 8바이트 물리 주소다. 다음이 모두 이 주소를 그대로 쓴다.
  - B-tree leaf 엔트리와 OID 정렬된 overflow OID 페이지: S05
  - lock 자원 이름: S24 (`lock_manager.h:186-209`)
  - 로그 레코드 주소 `LOG_DATA {rcvindex, pageid, offset, volid}`: LG-06 (`log_record.hpp:160-167`)
  - 사용자 데이터인 object 타입 컬럼과 catalog 링크: S07, AA-11
  - CAS 프로토콜 `CAS_FC_OID_GET/PUT`, JDBC `CUBRIDOIDImpl`: S06, AA-12
- **부가 문제**: OID의 "남는" 비트에 B-tree 플래그와 MVCC 플래그를 넣는다(`btree.c:121-136`). 이 때문에 slot id < `0x1000`, 즉 16 KiB 이하 페이지라는 제약이 정적 검사 없이 생긴다(S04, S15).
- **왜 근본적인가**: 행 위치가 바뀌면 정체성이 바뀐다. 그래서 relocation stub, 같은 슬롯 재삽입 undo(4.2), 노드마다 다른 OID(AA 복제)가 생긴다. `grep` 기준 `OID` 선언 3,721개, 서버 요청 핸들러 209개 중 44개가 OID를 직접 pack/unpack한다(부록 A S04).
- **AA 영향**: (b)에서 같은 OID가 노드마다 다른 행을 가리킨다. 복제, 클라이언트 핸들, object 컬럼이 모두 깨진다. (a)에서는 주소는 공유되지만 슬롯 재사용이 클러스터 전역 horizon을 요구한다.

### 4.2 "같은 슬롯에 되돌려 넣는" 물리 undo

- **무엇**: 삭제나 축소 update의 undo는 옛 이미지를 **같은 페이지의 같은 슬롯**에 다시 넣어야 한다. 이를 지키는 장치 세 가지가 모두 비영속이거나 로컬이다.
  - 메모리 전용이고 로그되지 않는 saved space 해시: S01 (`slotted_page.c:90-160`, `494-528`)
  - 디버그 빌드에서만 동작하는 assert: S02. release 빌드는 점유된 슬롯을 `REC_DELETED_WILL_REUSE` 로 바꿔 덮어쓴다(`slotted_page.c:2137-2147`).
  - sysop 커밋까지 유지되는 페이지 latch: S03, V17 (`vacuum.c:2699-2703`)
- **역사적 증거**: 같은 계열 결함이 반복되었다. CBRD-27935, 27858, 27781, 27237, 26950은 OOS와 vacuum slot undo, CBRD-28305와 27936은 saved space 문제다. Sidecar와 Inner Table 설계도 이 문제 때문에 시작되었다(부록 D K1–K3). vacuum slot-undo TLA+ 모델은 CBRD-28022 이후 `develop` 과 **동기화되어 있지 않다**(V17).
- **추가 문제**: vacuum undo가 런타임 horizon에 의존한다. 그래서 런타임 undo 결과 페이지와 복구 재생 결과 페이지가 바이트 단위로 다르다(V18, `vacuum.c:8703-8721`). 물리 페이지 비교나 배송을 전제하는 설계를 막는다.
- **방향**: ADR-0008이 OOS chunk에 적용한 "결정 후, 최종성 이후 redo-only로 회수" 원칙을 heap 슬롯과 overflow 페이지로 확장한다(Phase B-4).

### 4.3 MVCC 구버전이 WAL 안에 있다

- **무엇**: heap은 최신 버전만 가진다. 이전 버전은 WAL의 undo 이미지이며 레코드 헤더의 `prev_version_lsa` (`mvcc.h:45`)로 찾아간다. 이 스탬프 자체는 로그되지 않는다(`heap_file.c:34448-34477`; `log_recovery.c:3486-3487` 주석). reader는 각 hop마다 in-flight prior 창, `LOG_CS` 하의 drain, log buffer, 아카이브 순으로 읽는다(`heap_file.c:33870-33950`). 읽기 실패 시 서버를 정지한다.
- **결과**: 버전 저장소, vacuum 작업, 로그 아카이브 보존이 하나의 수명을 공유한다(V8, S09, LG-05). 장기 스냅샷이 로그를 붙잡고, 버전 읽기가 로그 I/O와 경쟁한다. 이 경로 최적화를 위해 `log_prior_inflight` 서브시스템(CBRD-27048)까지 생겼다.
- **AA 영향**: (a)에서는 노드 B의 reader가 노드 A의 로그를 노드 식별 없는 LSA로 읽어야 하므로 차단이다. (b)에서는 노드별 체인이 되므로 수용 가능하다.

### 4.4 로그 구동(log-driven) vacuum

- **무엇**: vacuum은 별도 작업 색인이 없다. `prior_lsa_mutex` 안에서 모든 MVCC 레코드를 `prev_mvcc_op_log_lsa` 로 연결하고, 31 로그 페이지 단위 block으로 작업을 만든다(V9, `log_append.cpp:1437-1483`). 이 구조에서 다음 문제가 나온다.
  - master는 준비되지 않은 첫 block에서 멈춘다(V10, `vacuum.c:3482-3488`). 장기 트랜잭션 하나가 전체 vacuum을 멈춘다.
  - READ COMMITTED도 첫 스냅샷의 horizon을 트랜잭션 끝까지 잡는다(V7). 완화 장치(snapshot-too-old, idle-in-transaction timeout, lag 모니터)가 없다.
  - vacuum backlog가 `log_max_archives` 를 무력화하고 아카이브를 무한히 보존한다(V11).
  - release 빌드에서 `vacuum_heap` 이 페이지 포인터를 전진시키지 않고 `continue` 하여 결정적 오류 시 같은 페이지를 무한 재시도한다(V13a, 현재 코드 버그, `vacuum.c:1646-1660`).
  - B-tree vacuum 오류는 의도적으로 무시되고 block이 완료로 표시되어, 해당 인덱스 엔트리의 insid/delid가 영구히 남는다(V13b, "Release should not stop" 주석의 의도된 정책, `vacuum.c:3969-3984`).
  - block 데이터 버퍼(1024 block)가 가득 차면 release 빌드에서 작업을 조용히 버린다(V14).
  - 모든 insert가 두 번째 쓰기(insid 제거와 인덱스별 root→leaf 재탐색)를 유발한다(V15).
- **AA 영향**: 로그가 N개이면 vacuum 체인도 N개다. 공유 페이지에서 서로의 horizon을 모른다. (a)에서는 차단이고, (b)에서는 applier가 재로깅하면 노드별로 유지된다.

### 4.5 하나의 노드 로컬 순서: LSA, MVCCID, TRANID

- `prior_lsa_mutex` 하나가 LSA 할당, 전역 MVCC op 체인, vacuum block 생성, checkpoint가 의존하는 tdes 상태 전이를 동시에 보호한다(LG-01).
- MVCCID는 로그 헤더의 단일 카운터에서 연속적이고 전순서로 발급된다(V1). active 집합은 그 카운터에 고정된 bitmap이며, 모르는 ID는 active로 간주한다(V2).
- 커밋 상태 저장소(CLOG류)가 없다. "inactive이면 committed"로 판정하므로, abort는 MVCCID를 inactive로 만들기 전에 물리 undo를 끝내야 한다(V3).
- 쓰기-쓰기 충돌 대기는 MVCCID에 거는 로컬 self-lock이다(V21, `log_tran_table.c:4960-4966`).
- LSA는 바이트 오프셋이 아니라 `pageid:48, offset:16` 페이지 기하 주소이며 로그 페이지 크기에 묶여 있다(LG-09).

### 4.6 커밋 가시성이 durability보다 먼저다

`log_commit_local` (`src/transaction/log_manager.c:5585+`)의 순서는 다음과 같다.

```mermaid
sequenceDiagram
    participant T1 as 커밋 트랜잭션 T1
    participant MV as mvcctable
    participant LOG as WAL
    participant LK as lock table
    T1->>MV: logtb_complete_mvcc, 5602행, 새 스냅샷에 보임
    T1->>LOG: postpone 실행, 5619행
    T1->>LOG: commit 레코드 append, 5636-5641행
    T1->>LK: lock_unlock_all, 5655행
    T1->>LOG: flush 대기, 5663행, 이때 durable
```

- 다른 reader는 1단계 이후 T1의 변경을 본다. 이를 근거로 T2를 커밋할 수 있다. 엔진 주석도 순서 역전을 인정한다(`log_tran_table.c:5066-5068`, V4).
- 로컬 crash에서는 group flush가 둘 다 덮으므로 안전하다는 추론이 있다(INFERRED, RC-04). HA ASYNC/SEMISYNC failover에서는 T1 없이 T2만 살아남는 창이 있다(LG-04, CBRD-28065).
- 이 순서를 뒤집지 못하는 직접 원인은 `complete_mvcc` 가 `m_active_trans_mutex` 안에서 unique-stats 로그를 append하는 것이다(V5, `mvcc_table.cpp:523-597`). 코드 534행의 todo 주석이 이를 지적한다.
- AA에는 "단일 커밋 순서"가 필요하다. 현재는 가시성 순서와 로그 순서라는 두 순서가 있다.

### 4.7 `LOG_CS` 단일 임계구역과 그 안의 HA 전송

- flush daemon은 `LOG_CS` 를 잡은 채 drain, page write, fsync를 수행한다. HA SYNC 모드에서는 각 log writer 스레드가 copylogdb에 전송하고 응답을 받을 때까지도 잡고 있다(LG-02, LG-03; `log_page_buffer.c:3983-4015` 의 timeout 없는 `pthread_cond_wait`).
- 느린 standby 하나가 master의 모든 커밋을 늦춘다. writer를 더하면 이 대기 목록이 길어지므로 (c) 확장의 구조적 한계다.
- checkpoint는 `LOG_CS`, `TR_TABLE_CS`, `prior_lsa_mutex` 를 잡고 전체 버퍼 풀과 트랜잭션 테이블을 훑는다(RC-05).
- 재시작 복구는 단일 스레드 analysis와 undo, 단일 dispatcher redo로 부팅을 막는다(RC-01).

### 4.8 복제 스트림이 논리 스트림이 아니다

- `LOG_REPLICATION_DATA` 는 `{LSA, length, rcvindex}` 로서 물리 레코드를 가리키는 포인터일 뿐이다(LG-07, `log_record.hpp:231-237`). applylogdb는 heap, overflow, OOS의 물리 포맷을 해독한다(`log_applier.c:5767-5830`).
- applier는 master의 레코드 바이트를 그대로 설치하고 로컬 최신 `repr_id` 를 덮어쓴다(HA-03, AA-05, `locator_sr.c:9180-9193`). 스키마 레이아웃이 다르면 오류 없이 손상된다.
- 하나의 WAL에 물리 redo/undo, HA 레코드, CDC supplemental, vacuum 체인이라는 4개 채널이 섞여 있다. 새 쓰기 경로는 네 곳을 모두 기억해야 한다(LG-08). OOS도 slave 전용 `LOG_DUMMY_OOS_RECORD` 를 추가해야 했다.
- origin id, GTID, 프로토콜 버전이 없다. 오래된 applier는 모르는 항목을 조용히 건너뛴다(AA-03, CBRD-28292).

### 4.9 충돌과 발산을 감지하지 못한다

- 적용 실패 행은 로그만 남기고 `NO_ERROR` 로 계속 진행한다(HA-05, AA-04; `locator_sr.c:9697-9711`, `log_applier.c:6024-6025`).
- PK가 없는 테이블은 경고 없이 복제되지 않는다(HA-02, AA-06; `locator_sr.c:11126-11131`). 이를 막는 파라미터는 숨겨져 있고 기본값이 꺼져 있다.
- applier는 FK와 RESTRICT 검사를 건너뛴다(AA-08).
- DDL과 `USE_SBR` DML은 SQL 텍스트로 재실행된다. 비결정 함수와 세션 환경 차이가 반영된다(HA-06, AA-07).
- Serial은 row lock 없이 페이지 latch만으로 블록을 예약하고, 복제는 절댓값 "forward" 병합이다. AUTO_INCREMENT의 노드 offset/stride 파라미터가 없다(HA-07, AA-09, AA-10; `grep auto_increment_offset` 결과 없음).
- Heartbeat에 quorum, term, lease가 없다. ping host가 없으면 고립된 master가 master로 남고, 회복 시 한쪽을 SIGKILL한다. 그동안의 쓰기는 조정되지 않는다(AA-02, `master_heartbeat.c:1051-1057`).

### 4.10 Release 빌드의 무음 결함과 방어 공백

debug 빌드에서는 assert로 잡히지만 release 빌드에서는 동작이 달라지는 경로를 확인했다. 아래 표는 각 경로를 현재 코드 버그, 잠재 결함, 방어 공백, 의도된 정책, 무음 아님, 도달 불가로 나눈다. 모두 정적 확인이며 재현은 하지 않았다. 근거는 [9.3절](#93-phase-0-분류-정정)에 있다.

| 경로 | release 동작 | 분류 | 결함 |
| --- | --- | --- | --- |
| `vacuum_heap` 오류 | 같은 페이지를 무한 재시도한다 | 현재 코드 버그 | V13a |
| `css_check_ha_log_applier_working` | 항상 참인 조건 `x != A \|\| x != B` 때문에 host가 1개 이상이면 항상 false | 현재 코드 버그 | AA-24 |
| vacuum block 버퍼 가득 참 | block 작업을 조용히 버린다. 코드 TODO가 인정한다 | 잠재 결함 | V14 |
| `spage_insert_for_recovery` | 점유된 슬롯을 덮어쓰고, 나중에 `spage_compact` 에서 fatal | 방어 공백. 현재 도달 경로 미확인 | S02 |
| `pgbuf_invalidate_bcb` "todo" 분기 | 다른 스레드가 잡은 latch를 `PGBUF_NO_LATCH` 로 덮어씀 | 방어 공백. 호출부가 막는 것으로 보임 | S17 |
| B-tree vacuum 오류 | 오류를 지우고 block을 완료로 표시한다. insid/delid가 남는다 | 의도된 정책. 작업 유실 개선 대상 | V13b |
| `disk_reserve_sectors` 캐시 불일치 | `assert_release(false)` 는 release에서 알림만 남기고, 함수는 `ER_FAILED` 를 반환한다. 할당은 실패하지만 손상은 없다 | 무음 아님. 자가 복구 개선 대상 | S22 |
| `dwb_read_page` 오류 분기 | 분기 안에서 BCB mutex와 page lock을 놓지 않는다. 그러나 `dwb_read_page` 는 항상 `NO_ERROR` 를 반환한다 | 도달 불가 코드. 정리 대상 | S19 |
| `fileio_set_page_checksum` | 선언만 있고 정의 없음. 페이지 checksum이 없음 | 기능 부재 | S16 |

---

## 5. AA 모델 비교와 선택

### 5.1 후보 정의

| 모델 | 정의 | 대표 시스템 |
| --- | --- | --- |
| (a) Shared/Disaggregated Storage AA | 여러 compute 인스턴스가 같은 데이터 파일 또는 페이지 서비스를 공유한다. 전역 lock/cache coherence 또는 로그가 곧 데이터베이스인 저장 계층이 필요하다 | Oracle RAC, Aurora, PolarDB |
| (b) Shared-Nothing Multi-Master | 각 노드가 자기 데이터 사본을 소유하고 논리 변경을 교환한다. 충돌은 소유권 분할, 인증(certification), 결정적 해소로 처리한다 | Galera, Group Replication, BDR, 파티션 소유 방식 |
| (c) 현 HA 확장 | `copylogdb`/`applylogdb`/heartbeat를 확장하여 여러 writer를 허용한다 | CUBRID HA |

### 5.2 CUBRID 제약별 비교 매트릭스

| CUBRID 제약 | (a) Shared Storage | (b) Shared-Nothing | (c) HA 확장 |
| --- | --- | --- | --- |
| 프로세스 단독성: 볼륨 잠금, 단일 버퍼 풀, 단일 로그 | **차단**: AA-20, AA-13, S16–S18, S22, S23. coherence 프로토콜 부재 | 해당 없음 | 해당 없음 |
| Lock과 deadlock | **차단**: S24, AA-17. 전역 lock 서비스 필요 | 높음: 노드 간 lock 없음. 소유권 분할로 회피 | 높음 |
| MVCC: MVCCID, 스냅샷, horizon, 구버전 | **차단**: V1–V3, V8, V9, V21, AA-19, LG-05 | 중간: 노드 로컬 유지. applier가 MVCCID 재부여(이미 수행) | 낮음 |
| 슬롯 재사용과 물리 undo | **차단**: S01, V17. 전역 page grant 필요 | 해당 없음 | 해당 없음 |
| Unique, FK | **차단**: AA-18 (page LSA 재검사가 단일 LSA 공간 전제) | **차단**: AA-18, AA-08. 소유권 분할 또는 인증 | 높음 |
| 행 정체성(OID) | 중간: 공유 주소. 슬롯 재사용 문제 | **차단**: S04–S07, AA-11, AA-12. PK 필수와 object 컬럼 제한으로 v1 회피 | 높음 |
| Serial/AUTO_INCREMENT | **차단**: AA-09 | **차단**: AA-09, AA-10. stride로 회피(P1-4) | **차단**: 동일 |
| Catalog, DDL, 스키마 캐시 | **차단**: AA-13–AA-16, S14 | **차단**: AA-07, AA-05, AA-15. 단일 DDL 노드로 v1 회피 | 높음 |
| 복제 스트림 의미 | 해당 없음 | **차단**: AA-03, LG-07, HA-03, AA-21. 논리 레코드 필요(B-5) | **차단**: AA-01, HA-01 |
| 멤버십과 failover | **차단**: AA-02, 스토리지 fencing 없음 | **차단**: AA-02, quorum 필요(C-1) | **차단**: AA-02 |
| 클라이언트 라우팅 | 중간 | 높음: 소유권 기반 라우팅(C-4) | 중간 |

### 5.3 차단 요소의 위치 분석

차단 개수보다 **차단 요소가 어디에 있는가**가 결정적이다.

```mermaid
flowchart LR
    subgraph Core["엔진 핵심 런타임"]
        C1["page buffer coherence"]
        C2["lock manager"]
        C3["log 순서와 checkpoint"]
        C4["MVCC 스냅샷과 vacuum"]
        C5["space allocator"]
        C6["catalog 앵커"]
    end
    subgraph Edge["경계 계층"]
        E1["복제 레코드 형식"]
        E2["apply와 충돌 처리"]
        E3["DDL과 serial 복제"]
        E4["멤버십과 라우팅"]
        E5["클라이언트 OID 핸들"]
    end
    A["(a) 차단 29건"] --> Core
    B["(b) 차단 21건"] --> Edge
    B -.->|"applier 재부여로 회피"| C4
    Cc["(c) 차단 8건"] --> E4
    Cc --> E1
```

- **(a)의 차단 요소는 엔진 핵심 런타임에 있다.** page buffer, lock manager, log, MVCC, space, catalog가 각각 클러스터 권한(cache directory, DLM, global SCN, space authority)을 새로 가져야 한다. 기존 인터페이스 뒤에서 점진적으로 착지할 수 없다. 제약을 걸어 회피할 방법도 없다.
- **(b)의 차단 요소는 경계 계층에 있다.** 복제 레코드, apply, DDL/serial, 멤버십, 클라이언트 핸들이다. 단일 노드 엔진은 대부분 그대로 둔다. 다음 제약을 걸면 v1에서 대부분 회피된다.
  - 노드별 쓰기 소유권 분할 → 충돌 없음 (AA-04, AA-08, AA-18 회피)
  - AA 대상 테이블 PK 필수 (AA-06, HA-02)
  - AA 대상 테이블 object 타입 컬럼과 OID API 금지 (AA-11, AA-12, S06, S07)
  - 단일 DDL 노드 (AA-07, AA-14, AA-15)
  - serial stride (AA-10)
  - Vacuum/MVCC 차단 5건은 applier가 복제 행에 로컬 MVCCID를 다시 부여하므로 회피된다. 현재 applier가 이미 그렇게 동작한다(부록 B V1, `log_applier.c:4501-4560`).
- **(c)의 차단 8건은 단일 writer 불변식 자체다.** AA-01, HA-01, AA-02, AA-03, AA-09, AA-10, HA-05, HA-08을 해소하면 결과는 (b)다.

### 5.4 결정

| 결정 | 내용 |
| --- | --- |
| 목표 모델 | **(b) Shared-Nothing Multi-Master** |
| 제품 1단계 | **Partitioned-Write AA**: 각 노드가 서로 겹치지 않는 테이블, 파티션, 키 범위, 테넌트에 대해 쓰기 권한을 가진다. 충돌이 구조적으로 생기지 않는다 |
| 이행 경로 | 현 HA 파이프라인을 교체한다. 복제 레코드 v2(P1-3) → 논리 변경 레코드(B-5) → 합의 기반 멤버십(C-1) → ACTIVE_PEER 역할과 소유권 맵(C-2) 순서 |
| 2단계(선택) | 분할할 수 없는 테이블에 대해 쓰기 집합 인증 기반 범용 Multi-Master(C-6). B-3(commit timestamp)가 선행되어야 한다 |
| 보류 | (a)는 연구 트랙으로 둔다. 재검토 조건은 [5.6절](#56-a-재검토-조건)에 있다 |
| 기각 | (c)를 목표 아키텍처로 두는 것. 단, 컴포넌트는 이행 수단으로 재사용한다 |

근거 요약:

1. (b)는 단일 노드 엔진을 대부분 유지하므로 Phase A/B 작업이 단일 노드 제품에도 이익이 된다. 예를 들어 논리 복제 레코드(B-5)는 HA와 CDC의 현재 결함(LG-07, LG-08, HA-03, AA-05)도 해소한다.
2. 기존 HA는 이미 PK 기반으로 행을 찾는다(S08). 이는 논리 복제의 올바른 출발점이다.
3. 소유권 분할 AA는 범용 Multi-Master보다 정합성 위험이 훨씬 작다. 고객 요구(쓰기 확장, 무손실 failover)의 상당 부분을 충족한다. 단, 이는 [8절](#8-의사결정-요청과-열린-질문) Q1에서 확인해야 한다.
4. 기존 문서에는 AA, Multi-Master, RAC, Aurora 설계가 전혀 없다(JIRA 키워드 0건, 부록 D 1.3절). 다만 Inner Table의 논리 value ID(K3)와 CDC×HA 분석의 `(node-id, LSA)` 북마크 제안(K4)이 (b) 방향의 씨앗이다.

### 5.5 목표 아키텍처: Partitioned-Write AA

```mermaid
flowchart TB
    App["애플리케이션"] --> BR["Broker<br/>소유권 라우팅 테이블"]
    BR -->|"파티션 P1 쓰기"| N1
    BR -->|"파티션 P2 쓰기"| N2
    subgraph N1["노드 1, ACTIVE_PEER"]
        E1["단일 노드 엔진<br/>로컬 MVCC, vacuum, lock"]
        L1["논리 변경 레코드<br/>origin, GTID, commit ts, PK, 값"]
    end
    subgraph N2["노드 2, ACTIVE_PEER"]
        E2["단일 노드 엔진"]
        L2["논리 변경 레코드"]
    end
    L1 -->|"origin 필터, GTID set"| AP2["노드 2 병렬 applier"]
    L2 -->|"origin 필터, GTID set"| AP1["노드 1 병렬 applier"]
    AP1 --> E1
    AP2 --> E2
    RAFT["Raft 멤버십<br/>epoch fencing, 소유권 맵, DDL 조정, sequence lease"]
    RAFT -.-> N1
    RAFT -.-> N2
    RAFT -.-> BR
```

구성 요소와 근거:

| 구성 요소 | 해결하는 결함 | 프로젝트 |
| --- | --- | --- |
| 논리 변경 레코드 `{origin, gtid, commit_ts, schema_version, pk/before, after}` | LG-07, LG-08, HA-03, AA-03, AA-05, S08 | P1-3, B-5 |
| origin 필터와 GTID-set 위치 | HA-01, HA-08, AA-03 | C-3 |
| 병렬 applier (PK 해시, 커밋 순서 장벽) | HA-04 (CBRD-26618) | A-9 |
| 충돌 정책 (stop/quarantine, 이후 인증) | HA-05, AA-04, AA-08 | P0-4, C-6 |
| Raft 멤버십과 epoch fencing | AA-02, HA-01 | C-1 |
| ACTIVE_PEER 역할과 소유권 맵 | AA-01 | A-11, C-2 |
| DDL 조정자와 catalog delta | AA-07, AA-14, AA-15, AA-16 | B-6, C-5 |
| Sequence stride 또는 lease | AA-09, AA-10, HA-07 | P1-4, C-5 |
| Broker 소유권 라우팅 | AA-23 | C-4 |

v1 제약: AA 대상 테이블은 PK 필수, object 타입 컬럼과 OID API 미지원, DDL은 단일 조정 노드에서만, 노드 간 트랜잭션은 소유권 경계를 넘지 않는다(넘으면 2PC, C-7).

### 5.6 (a) 재검토 조건

다음 중 하나가 성립하면 (a)를 다시 평가한다.

1. Phase B의 B-1(논리 행 ID), B-2(WAL 밖 버전 저장소), B-3(commit timestamp), B-8(page header v2)이 완료되어 (a) 차단 요소 중 MVCC와 정체성 계열이 사라졌다.
2. 제품 요구가 "분할 불가능한 단일 테이블에 대한 강한 일관성 쓰기 확장"으로 확정되었다.
3. 클라우드 배포에서 disaggregated storage(페이지 서비스)를 별도 제품으로 만들 계획이 생겼다.

---

## 6. 단계별 로드맵

### 6.1 단계 정의

| 단계 | 정의 | 호환성 |
| --- | --- | --- |
| Phase 0 | 위생(hygiene)과 관측성. 단일 노드 정확성 결함 수정 | 디스크, 프로토콜, 동작 호환 |
| Phase A | 이음새(seam)와 추가형 형식. 인터페이스 도입, 추가형 레코드와 파라미터 | 디스크, 프로토콜 호환. 추가형 로그 레코드 허용 |
| Phase B | 메이저 버전 재설계. 디스크, OID, slotted page, MVCC, 로그 형식 변경 | 비호환. 업그레이드 도구 필요 |
| Phase C | AA 런타임과 조정 | 새 기능 |

### 6.2 작업 흐름(Workstream)

| WS | 이름 | 범위 |
| --- | --- | --- |
| WS1 | 정체성(Identity) | OID, 논리 행 ID, 클라이언트 핸들, class UUID |
| WS2 | 버전과 Vacuum | 구버전 저장소, vacuum 작업 색인, horizon |
| WS3 | 로그와 커밋 | LOG_CS, 커밋 순서, commit timestamp, 복구, rcvindex |
| WS4 | 복제 스트림 | 논리 변경 레코드, applier, CDC 통합 |
| WS5 | 멤버십과 라우팅 | heartbeat 대체, fencing, broker |
| WS6 | Catalog·DDL·Serial | 스키마 버전, DDL delta, serial |
| WS7 | 페이지와 공간 | slotted page, page header, saved space, space 권한 |

### 6.3 Phase 0: 위생과 관측성

| ID | 프로젝트 | 결함 | WS | 크기 |
| --- | --- | --- | --- | --- |
| P0-1 | Release 결함과 방어 공백 묶음. 버그 수정: `vacuum_heap` 에서 `page_ptr` 전진 후 block 재시도 상한(V13a, 현재 버그), block 버퍼 가득 참 처리(V14, 잠재 결함). 방어 보강: `spage_insert_for_recovery` 에서 수정 전 점유 검사 후 오류 처리(S02), `pgbuf_invalidate_bcb` 대기 또는 실패(S17). 개선과 정리: B-tree vacuum 실패 시 block 미완료 유지(V13b, 정책 변경), `disk_reserve_sectors` 비트맵 기반 캐시 복구 후 재시도(S22, 현재도 `ER_FAILED` 반환), `dwb_read_page` 도달 불가 오류 분기 정리(S19) | V13a, V14, S02, S17, V13b, S22, S19 | WS7, WS2 | S |
| P0-2 | 한 줄 수정: `m_event_type = SUBTRAN` (V23), `\|\|` → `&&` 와 역할 전이 단위 테스트 (AA-24) | V23, AA-24 | WS2, WS5 | XS |
| P0-3 | Vacuum과 horizon 관측성(`statdump`, `vacuum_dump`): horizon 나이, 보유 tran index, 최고령 미처리 block, vacuum과 복제와 CDC가 잡은 아카이브, TDE 대기 상태, block 재실행 횟수 | V7, V10, V11, V12, V19, LG-10 | WS2 | S |
| P0-4 | HA 발산 가시화: PK 없는 테이블 DDL 경고와 보고, `fail_counter` 를 `applyinfo` 와 `hb status` 에 노출, `ha_apply_on_conflict={skip,stop,quarantine}` | HA-02, HA-05, AA-04, AA-06, AA-08 | WS4 | S–M |
| P0-5 | 2노드 HA에서 ping host가 없을 때 경고 또는 기동 거부. 고립 중 쓰인 LSA 범위 감사 로그 | AA-02 | WS5 | XS |
| P0-6 | vacuum slot-undo TLA+ 모델(`cubrid-verify-vacuum-slot-undo`)을 CBRD-28022 이후 형태로 재동기화. sysop/postpone 상태기계 단일 명세화 착수 | V17, S03, RC-03 | WS7 | S |
| P0-7 | server mode dropped-files 정리. master가 cutoff 경과 시 `vacuum_cleanup_dropped_files` 호출 | V16 | WS2 | S |

### 6.4 Phase A: 이음새와 추가형 형식

| ID | 프로젝트 | 결함 | WS | 크기 | 선행 |
| --- | --- | --- | --- | --- | --- |
| A-1 | 커밋 경로: unique-stats 로깅을 `m_active_trans_mutex` 밖으로 이동, 가시화→durable 창 측정, postpone 없는 트랜잭션에 대해 "flush 후 inactive" 실험(파라미터), CBRD-28065 | V5, V4, RC-04, LG-04 | WS3 | M | P0-3 |
| A-2 | `LOG_CS` 분리: flusher가 `nxio_lsa` 를 게시하고 `LOG_CS` 를 놓은 뒤 log writer 전송. SYNC 커미터는 `replicated_lsa` watermark에서 대기. drain과 write/fsync 분리. `nxio_lsa` 아래 페이지 무잠금 읽기. checkpoint가 `prior_lsa_mutex` 없이 tdes 스냅샷 | LG-02, LG-03, RC-05 | WS3 | M | - |
| A-3 | READ COMMITTED 문장 종료 시 horizon 슬롯 전진(TLA+ 또는 Z3 검증 포함), vacuum master 비준비 block 넘어 제한적 lookahead | V7, V10 | WS2 | M | P0-3 |
| A-4 | 복제 레코드 v2(추가형): origin node id, commit seq, copylogdb↔applylogdb 프로토콜 버전 handshake, 원본 `repr_id` 와 schema hash 검증(불일치 시 거부), class UUID | HA-01, HA-08, AA-03, AA-05, S07, S08 | WS4 | M | - |
| A-5 | Serial과 AUTO_INCREMENT의 `ha_serial_node_offset` / `ha_serial_node_stride` 파라미터. serial 단일 노드 결함 CBRD-28271, 28272, 28395 먼저 수정 | HA-07, AA-09, AA-10 | WS6 | S–M | - |
| A-6 | 이음새(seam) 도입. 동작 변경 없음: page-version 접근자, `wal_ensure_durable()`, lock-provider 인터페이스와 `(node, tran_index, token)` 대기자 핸들, `schema_invalidate(class)` / `file_destroyed(vfid)` 훅, MVCCID 발급/비교 인터페이스, `ha_role` 정책 객체 | S16, S18, S24, S14, S21, V1, AA-01 | 전체 | M–L | - |
| A-7 | 형식 버전 표지: `SPAGE_HEADER.reserved1`, `FILEIO_PAGE_RESERVED.p_reserve_1` 를 형식 버전으로 정의, 플래그 뒤 CRC32C, rcvindex 레코드 수준 payload 버전, release 모드 `rv_check_rvfuns` | S15, S16, RC-02 | WS7, WS3 | M | - |
| A-8 | 결정적 재생: `prev_version_lsa` 스탬프를 redo-only로 로깅(S09), `vacuum_rv_check_at_undo` 결정 로깅(V18) | S09, V18 | WS2, WS3 | M | A-7 |
| A-9 | 병렬 applylogdb: PK 해시 분배와 커밋 순서 장벽(CBRD-26618) | HA-04 | WS4 | M–L | A-4 |
| A-10 | 영속 복제 진행 기록(replication slot): standby별 마지막 복사/적용 페이지를 기록하여 아카이브 삭제에 반영 | LG-10, V11, HA-08 | WS4 | M | A-4 |
| A-11 | `ha_role` 정책 통합: 4개 단일 활성 게이트를 한 API 뒤로 이동, 일치 assert | AA-01 | WS5 | M | A-6 |
| A-12 | TDE nonce를 `(volid, pageid, LSA, counter)` 로 유도하여 `tde_nonce` 에 저장 | S25 | WS7 | S | - |
| A-13 | 2PC 정확성: CBRD-28422, gtrid 확장(XA 128바이트 XID 활용), applier 2PC 레코드 처리 | RC-07, AA-22 | WS3 | M | - |
| A-14 | 핫스팟 축소: `oos_find_best_page` 에서 힌트 우선 확인, heap header latch 범위 축소 | S12 | WS7 | S | 측정 |

### 6.5 Phase B: 메이저 버전 재설계

| ID | 프로젝트 | 결함 | WS | 크기 |
| --- | --- | --- | --- | --- |
| B-1 | **논리 행 정체성**: 8바이트 논리 row id + row-id→위치 맵(또는 PK clustered heap + PK를 담는 보조 인덱스), B-tree 플래그를 OID 비트에서 분리, `DB_TYPE_OBJECT` 논리 객체 ID, 프로토콜 버전업 후 16바이트 불투명 핸들 | S04–S07, AA-11, AA-12, S11 | WS1 | XL |
| B-2 | **WAL 밖 버전 저장소 + 로그 독립 vacuum 작업 색인**: undo/version segment를 데이터 볼륨에 두고 `prev_version_lsa` 를 version-store 포인터로 대체, vacuum은 segment 메타데이터 또는 페이지별 vacuum 비트맵으로 구동 | S09, V8, V9, V11, V15, V20, LG-05 | WS2 | XL |
| B-3 | **커밋 상태 저장소와 commit timestamp**: CLOG류 상태 또는 MVCCID→commit ts 맵, 스냅샷 = 읽기 timestamp, 가시화를 durability 이후로, 노드 비트를 가진 64비트 TRANID | V1–V4, RC-04, RC-06, LG-04 | WS3, WS2 | XL |
| B-4 | **undo 없는 공간 회수와 페이지 위 예약**: ADR-0008 원칙을 heap 슬롯과 overflow로 확장, ITL 방식 슬롯 예약 또는 논리 undo | S01–S03, V17, V18 | WS7 | L |
| B-5 | **통합 논리 변경 레코드**: `LOG_REPLICATION_DATA` 포인터와 CDC supplemental을 대체하여 HA, CDC, flashback이 공유. 물리 copylogdb와 분리된 논리 채널. A-4의 이중 발행으로 시작할 수 있다 | LG-07, LG-08, HA-03, AA-03, AA-05, AA-21, S08 | WS4 | L |
| B-6 | **Catalog 재설계**: 서버가 부여하는 전역 schema version, DDL을 catalog delta로 복제, 영속 unique 클래스 이름 색인을 원본으로(해시는 캐시), 미사용 `classname_table` EHID 제거 | AA-07, AA-14, AA-15, AA-16, HA-06 | WS6 | L |
| B-7 | **로그 형식**: 64비트 바이트 LSN, segment 파일, 봉인된 불변 segment는 `LOG_CS` 없이 읽기, 버전 있는 rcvindex 레지스트리, sysop 종료 유형 축소 | LG-09, LG-02, RC-02, RC-03, LG-06 | WS3 | L |
| B-8 | **Page header v2**: 64비트 클러스터 버전, writer node id, checksum, 형식 버전, 8바이트 슬롯으로 16 KiB 초과 페이지 허용 | S15, S16, S25 | WS7 | L |
| B-9 | Serial 상태 파일(고정 슬롯, MVCC 독립)과 `NODE PARTITIONED` 속성, 병합 가능한 unique 통계(노드별 delta), 128비트 GTRID | AA-09, AA-10, V5, RC-07, AA-22 | WS6, WS3 | M |
| B-10 | 온라인/지연 undo, 로그 segment 단위 병렬 analysis | RC-01 | WS3 | L |
| B-11 | 공간 소유권: 노드별 extent를 디스크에 기록, 클러스터 volume id 레지스트리, temp 별도 주소 공간, file tracker 샤딩 | S12, S13, S22, S23 | WS7 | L |

B-2, B-3, B-4는 AA와 무관하게 단일 노드 신뢰성과 운영성(장기 트랜잭션 bloat, 아카이브 폭증, slot undo 결함 계열)에도 필요하다. B-11은 (a)에만 필요하다.

### 6.6 Phase C: AA 런타임 (b 경로)

| ID | 프로젝트 | 결함 | 선행 |
| --- | --- | --- | --- |
| C-1 | Raft 방식 멤버십. epoch/term을 모든 복제 레코드에 포함하여 fencing token으로 사용 | AA-02, HA-01 | A-4, A-11 |
| C-2 | `HA_SERVER_STATE_ACTIVE_PEER` 역할과 파티션→소유 노드 맵. 쓰기 게이트와 발행 게이트가 맵을 참조 | AA-01 | C-1, A-11 |
| C-3 | 논리 복제 mesh 또는 hub. origin 필터, GTID-set 위치 | AA-03, HA-08 | B-5, A-9, A-10 |
| C-4 | Broker 라우팅 테이블(파티션→소유 노드) 배포 | AA-23 | C-2 |
| C-5 | DDL 조정자(단일 leader DDL 또는 DDL 장벽), sequence 범위 lease | AA-07, HA-07 | C-1, B-6 |
| C-6 | (선택) 분할 불가 테이블의 쓰기 집합 인증 기반 범용 Multi-Master, HLC 커밋 순서 | HA-05, AA-18, V21 | B-3, B-5 |
| C-7 | 소유권 경계를 넘는 트랜잭션용 2PC. `log_2pc` 를 합의 기반 coordinator의 participant로 재사용 | RC-07, AA-22 | A-13, C-1 |
| C-8 | (a) 연구 트랙 게이트 평가 | 5.6절 | B-1, B-2, B-3, B-8 |

### 6.7 의존 관계

```mermaid
flowchart LR
    P01["P0-1 release 결함과 방어"] --> A6["A-6 이음새"]
    P03["P0-3 관측성"] --> A1["A-1 커밋 경로"]
    P03 --> A3["A-3 RC horizon"]
    A1 --> B3["B-3 commit ts"]
    A2["A-2 LOG_CS 분리"] --> B7["B-7 로그 형식"]
    A4["A-4 복제 레코드 v2"] --> A9["A-9 병렬 applier"]
    A4 --> A10["A-10 복제 슬롯"]
    A4 --> B5["B-5 논리 변경 레코드"]
    A6 --> A11["A-11 ha_role"]
    A6 --> B1["B-1 논리 행 ID"]
    A7["A-7 형식 버전"] --> A8["A-8 결정적 재생"]
    A7 --> B8["B-8 page header v2"]
    A8 --> B2["B-2 버전 저장소"]
    P06["P0-6 TLA+ 재동기화"] --> B4["B-4 undo 없는 회수"]
    B2 --> B4
    A5["A-5 serial stride"] --> C5["C-5 DDL과 sequence"]
    A11 --> C1["C-1 Raft 멤버십"]
    A4 --> C1
    C1 --> C2["C-2 ACTIVE_PEER"]
    B5 --> C3["C-3 논리 복제 mesh"]
    A9 --> C3
    A10 --> C3
    C2 --> C4["C-4 broker 라우팅"]
    B6["B-6 catalog"] --> C5
    C1 --> C5
    B3 --> C6["C-6 인증 MM"]
    B5 --> C6
    C3 --> AA1(["Partitioned-Write AA v1"])
    C4 --> AA1
    C5 --> AA1
```

**Partitioned-Write AA v1의 최소 경로**는 P0 묶음 → A-4, A-5, A-9, A-10, A-11 → B-5, B-6 → C-1~C-5다. B-1, B-2, B-3은 v1의 전제가 아니다. v1 제약(PK 필수, object 컬럼 금지, 단일 DDL 노드)이 이를 대신한다. 그러나 이 세 항목은 범용 Multi-Master(C-6), (a) 재검토, 단일 노드 건강성에 필요하다.

### 6.8 착수 웨이브

| 웨이브 | 내용 | 산출 |
| --- | --- | --- |
| W1 | P0-1, P0-2, P0-5, P0-7 | release 현재 버그 수정과 방어 보강. `develop` 착지 |
| W2 | P0-3, P0-4, P0-6, A-6(일부: MVCCID, WAL, invalidation 이음새) | 측정 기반 확보. HA 발산 가시화 |
| W3 | A-1, A-2, A-3, A-4, A-5, A-7 | 커밋 순서 측정과 개선, 복제 레코드 v2 |
| W4 | A-8, A-9, A-10, A-11, A-13 | 병렬 apply, 복제 슬롯, 결정적 재생 |
| W5 | Phase B 설계 게이트: B-5, B-6 우선, B-2/B-3/B-4 설계 문서와 TLA+ 모델 | 메이저 버전 범위 확정 |
| W6 | Phase C: C-1 → C-2 → C-3/C-4/C-5 | Partitioned-Write AA v1 |

일정 추정은 하지 않았다. 크기는 상대 척도(XS < S < M < L < XL)다.

---

## 7. 위험과 완화

| 위험 | 영향 | 완화 |
| --- | --- | --- |
| Phase B 형식 변경이 HA applier, CDC, flashback을 동시에 깨뜨림(RC-02, LG-07) | 혼합 버전 클러스터 불가, 업그레이드 실패 | A-4 프로토콜 버전 handshake와 A-7 형식 버전 표지를 Phase B 이전에 착지. B-5 논리 레코드로 물리 형식과 복제를 분리 |
| 커밋 순서 변경(A-1, B-3)이 성능 회귀 | 커밋 지연 증가 | P0-3 측정 선행, 파라미터 뒤 실험, `cubrid-performance` 기준 측정 |
| Slot undo 계열 변경의 정확성 | 데이터 손상 | P0-6 TLA+ 재동기화, B-4 설계 전 모델 검사, P0-1 release 가드 |
| 고객이 object 컬럼이나 OID API에 의존(AA-11, AA-12) | v1 제약 수용 불가 | Q2 현장 조사. A단계 deprecation 경고와 감사 도구. 필요 시 B-1 우선순위 상향 |
| 소유권 분할이 고객 애플리케이션 구조와 맞지 않음 | AA v1 가치 감소 | Q1 요구 확인. C-6를 대안 경로로 유지 |
| HA 회귀 커버리지 부족(CBRD-26854: HA 수동 실패 95건, CI 재계획 ADR이 일반 HA 복제를 커버리지 공백으로 수용) | 회귀 누락 | A-4와 동시에 HA 회귀 TC와 checksum 비교 도구(checksumdb 일반화) 확충 |
| 장기 프로그램의 범위 확대 | 지연 | 웨이브별 게이트. 각 웨이브 산출물이 단일 노드 제품에도 독립적 가치 |

## 8. 의사결정 요청과 열린 질문

| # | 질문 | 왜 중요한가 | 결정 주체 |
| --- | --- | --- | --- |
| Q1 | 제품 요구의 "AA"는 쓰기 확장, 무손실/무중단 failover, 지리 분산 중 무엇인가 | Partitioned-Write AA로 충분한지, C-6가 필수인지 결정 | 제품, 아키텍처 |
| Q2 | object 타입 컬럼, object 집합, OID API를 쓰는 고객이 있는가 | B-1 필수 여부 | 기술지원, 제품 |
| Q3 | HA 고객 스키마 중 PK 없는 테이블의 비율 | v1 PK 필수 제약의 비용 | 기술지원 |
| Q4 | 혼합 버전(N/N+1) 롤링 업그레이드를 지원해야 하는가 | Sidecar와 OOS ADR-0006은 동일 빌드를 요구한다. A-4 handshake 범위 결정 | 아키텍처 |
| Q5 | V4 창(가시화→durable)의 실제 길이와 이상 현상 재현 가능성 | A-1과 B-3 우선순위 | 엔진팀(fault injection 실험) |
| Q6 | V13a 결정적 오류의 현장 발생 여부(vacuum worker 100% CPU 무진행) | P0-1 긴급도 | 기술지원 |
| Q7 | `fileio_set_page_checksum` 은 의도적으로 제거되었는가, 미완성인가 | A-7 CRC32C 도입 방식 | 엔진팀(이력 조사) |
| Q8 | `log_recovery.c:539, 554` 와 `log_recovery_redo.hpp:666-668` 의 "page server" 언급은 폐기된 물리 복제 설계의 흔적인가 | (a) 재검토 시 재사용 가능성 | 엔진팀 |
| Q9 | READ COMMITTED가 트랜잭션 단위로 horizon을 등록하는 규칙은 holdable cursor 보호를 위한 의도인가 | A-3 안전성 | 엔진팀 |

이 밖의 트랙별 열린 질문은 각 부록 6절에 있다.

## 9. 검증

### 9.1 Space Lead 교차 검증

Space Lead가 `dd84074ab8` 에서 결정적 인용을 직접 다시 읽었다. 모두 트랙 보고와 일치했다.

| 결함 | 확인 위치 | 확인 내용 |
| --- | --- | --- |
| V1, RC-06 | `src/transaction/mvcc_table.cpp:624-634` | `m_new_mvccid_lock` 하에서 `log_Gl.hdr.mvcc_next_id` 증가 |
| V23 | `src/transaction/mvcc_table.cpp:612-613` | `m_last_completed_mvccid` 에 `SUBTRAN` 대입 |
| AA-01 | `src/transaction/log_comm.c:288-310` | ACTIVE/TO_BE_STANDBY가 아니면 복제 발행 안 함 |
| AA-24 | `src/connection/server_support.c:1636-1641` | `!= WORKING \|\| != DONE` 항상 참 |
| V13a | `src/query/vacuum.c:1646-1660` | `NDEBUG` 에서 `page_ptr = obj_ptr` 전 `continue` |
| V10 | `src/query/vacuum.c:3482-3488` | 첫 비준비 block에서 `break` |
| S02 | `src/storage/slotted_page.c:2137-2147` | 점유 검사가 `assert` 뿐이고 `REC_DELETED_WILL_REUSE` 로 표시 |
| HA-02 | `src/transaction/locator_sr.c:11126-11131` | PK 없으면 `need_replication = false` |
| V4, RC-04 | `src/transaction/log_manager.c:5602-5663` | `logtb_complete_mvcc` → postpone → commit append → unlock → flush |
| S16 | `src/storage/file_io.h:144-154` | 페이지 버전은 `LOG_LSA lsa` 하나, `tde_nonce` 는 perm 페이지에서 LSA |
| S16 | `grep fileio_set_page_checksum src` | `file_io.h:354` 선언 1건, 정의 없음 |
| S17 | `src/storage/page_buffer.c:9659-9664` | `todo: what to do?` 후 `set_latch(..., PGBUF_NO_LATCH)` |
| LG-06 | `src/transaction/log_record.hpp:160-167` | `LOG_DATA {rcvindex, pageid, offset, volid}` |
| AA-02 | `src/executables/master_heartbeat.c:1051-1057` | ping host 없으면 master 유지, split-brain 가능 주석 |
| AA-10 | `grep auto_increment_offset\|auto_increment_increment src` | 결과 없음 |

### 9.2 증거 등급

- 부록의 결함은 대부분 CONFIRMED(코드 확인)다. 런타임 결과(V4 이상 현상, S02 도달 가능성, V13a 실제 루프, S25 nonce 충돌 빈도)는 INFERRED이며 [8절](#8-의사결정-요청과-열린-질문)의 실험으로 확인해야 한다.
- 이전 문서의 결함 상태는 부록 A 1절에서 `dd84074ab8` 기준으로 재확인했다. 예: sidecar #774/#775/#776은 수정됨, pgbuf P1은 남아 있음.

### 9.3 Phase 0 분류 정정

2026-12-13에 Space Lead가 P0-1과 P0-2의 각 항목을 `dd84074ab8` 에서 다시 읽었다. 첫 판은 S19, S22, V13의 B-tree 부분을 "release 침묵 실패"로 분류했다. 이 분류는 틀렸으므로 아래와 같이 바로잡는다. 부록 A의 S19와 S22, 부록 B의 V13 원문은 트랙 보고 원문으로 보존하며, 이 절이 우선한다.

같은 날 중복 조회 뒤 V14, V23, AA-24를 JIRA에 등록했다. V13a는 이미 CBRD-27979가 추적하고 있어 새 이슈를 만들지 않고, `dd84074ab8` 과 유지보수 브랜치의 상태를 댓글로 보탰다. 나머지 항목은 이슈로 만들지 않았다.

| 결함 | 분류 | 위치 | 근거 | JIRA |
| --- | --- | --- | --- | --- |
| V13a | 현재 코드 버그 | `src/query/vacuum.c:1646-1655` (루프 `1593`, 전진 `1660`) | release 분기가 `page_ptr = obj_ptr` 전에 `continue` 한다. OOS 지연과 OOM은 `1612-1636` 에서 따로 처리한다 | [CBRD-27979](https://jira.cubrid.org/browse/CBRD-27979) (기존 이슈) |
| V13b | 의도된 정책 | `src/query/vacuum.c:3969-3984`, 완료 표시 `4063` | 주석 "Release should not stop. Continue." `assert_release` 는 release에서 `er_set (ER_NOTIFICATION_SEVERITY, ...)` 이다(`src/base/error_manager.h:189-190`) | - |
| V14 | 잠재 결함 | `src/query/vacuum.c:3337-3338`, `3353-3362`, 용량 `477` | 헤더 필드를 먼저 초기화하고, `produce` 실패 시 `assert (false); return;`. 코드의 TODO가 유실을 인정한다 | [CBRD-28863](https://jira.cubrid.org/browse/CBRD-28863) |
| V23 | 현재 코드 버그 | `src/transaction/mvcc_table.cpp:612-613` | 진단용 필드만 틀린다. visibility 영향 없음 | [CBRD-28865](https://jira.cubrid.org/browse/CBRD-28865) |
| AA-24 | 현재 코드 버그 | `src/connection/server_support.c:1636-1641`, 호출부 `1743`, `1910` | host가 1개 이상이면 항상 false. 이 함수를 통한 STANDBY 전이가 일어나지 않는다. 실제 증상은 미확인 | [CBRD-28864](https://jira.cubrid.org/browse/CBRD-28864) |
| S02 | 방어 공백 | `src/storage/slotted_page.c:2137-2147` | S01/S03 불변식이 깨질 때만 도달한다. 현재 알려진 경로는 없다 | - |
| S17 | 방어 공백 | `src/storage/page_buffer.c:9659-9664` | latch된 BCB에 대해 호출될 때만 도달한다. `pgbuf_invalidate` 는 fcnt를 확인한다(`3461-3465`) | - |
| S22 | 무음 아님, 개선 대상 | `src/storage/disk_manager.c:4264-4270` | release에서 알림을 남기고 `ER_FAILED` 를 반환한다. 할당은 실패하지만 손상은 없다 | - |
| S19 | 도달 불가 코드 | `src/storage/page_buffer.c:9328-9333` | `dwb_read_page` (`src/storage/double_write_buffer.cpp`)의 반환문은 모두 `return NO_ERROR;` 이다 | - |

## 10. 관련 문서

| 문서 | 관계 |
| --- | --- |
| [../oos/README.md](../oos/README.md) | OOS와 ADR-0008 회수 설계. 4.2절 원칙의 출처 |
| [../sidecar/README.md](../sidecar/README.md) | Sidecar 설계. 물리 slot undo 계열 회피 시도 |
| [../inner-table/design.md](../inner-table/design.md) | 논리 value ID 기반 설계. (b)에 가장 친화적인 정체성 모델 |
| [../cdc-ha-failover/](../cdc-ha-failover/) | CDC×HA failover 분석. `(node-id, LSA)` 북마크 제안 |
| [../log-manager/](../log-manager/) | 로그 매니저 개요(이전 커밋 기준) |
| [../mvcc-version-read-path/](../mvcc-version-read-path/) | WAL을 통한 구버전 읽기 경로 개선안 |
| [../pgbuf-rebuild-spec/](../pgbuf-rebuild-spec/) | page buffer 재작성 명세. coherence 프로토콜 없음 |
| [../cbrd-27858/README.md](../cbrd-27858/README.md) | vacuum slot-undo TLA+ 모델(현재 비동기화) |
| [../cbrd-26659/](../cbrd-26659/) | OOS HA 결함 분석 |
| [../code-analysis/README.md](../code-analysis/README.md) | 분석 라이브러리 색인 |
