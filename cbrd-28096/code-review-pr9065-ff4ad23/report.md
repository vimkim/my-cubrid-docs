# CUBRID/cubrid#9065 코드 리뷰: PL 시그니처 XASL 직렬화 (CBRD-28096)

- **판정:** 확인된 결함 없음 (`no-confirmed-findings`). 확인된 결함 0건.
- **후속 검토 필요:** 아니오. 남은 필수 확인 항목이 없습니다.
- **대상:** [CUBRID/cubrid#9065](https://github.com/CUBRID/cubrid/pull/9065), 작성자 `beyondykk9`, `CBRD-28096` → `develop`
- **검토 스냅숏 (2026-12-09 KST):**
  - head `ff4ad237b3a8f0a42855c20076c034bcf819c31f`
  - 공통 조상(GitHub `baseRefOid`) `5719a3b2f0a44e608f0802051a46d69471f272f4`
  - 비교 명령: `git diff 5719a3b2f0a44e608f0802051a46d69471f272f4 ff4ad237b3a8f0a42855c20076c034bcf819c31f`
  - 패치 sha256 `43b74f83f3276d79f51968f3dc4bf646741145c47328d1328c5832735af532c9`
  - 변경 파일: `src/query/xasl_to_stream.c` 1개 (+5/-3)
  - 게시 직전에 원격 base/head를 다시 확인했고 바뀌지 않았습니다.
- **연계 TC PR:** [cubrid-testcases#4867](https://github.com/CUBRID/cubrid-testcases/pull/4867), [cubrid-testcases-private-ex#5604](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5604). 둘 다 Draft이고 변경 파일이 0개라서 rulebook/TC 검증 대상이 없습니다.
- **커버리지 표:** [coverage.md](coverage.md)

## 1. 결론

수정은 PR 설명대로 동작합니다. `xts_save_packable_object()`의 동작은 이렇게 바뀌었습니다.

- 팩 버퍼 `eb`를 4바이트 넘어 읽던 문제가 없어졌습니다.
- 예약한 스트림 영역을 4바이트 넘어 쓰던 문제가 없어졌습니다.
- 길이 머리 값을 `L + 4`에서 `L`로 바꾸었습니다. 여기서 L은 팩 길이입니다.

길이 머리를 줄여도 읽는 쪽 `stx_build_pl_sig()` / `stx_build_pl_sig_array()`가 범위를 넘지 않는다는 점을 실제 코드로 확인했습니다. 서로 독립된 리뷰어 두 명(Opus, Sonnet)이 같은 질문을 각자 조사해 같은 결론을 냈고, 코디네이터가 실제 DB에서 재현했습니다.

| 확인 | 수정 전(base, 같은 빌드에서 이 파일만 base로 교체) | 수정 후(head) |
|---|---|---|
| `csql -S` valgrind memcheck, `xts_save_packable_object` 관련 Invalid read | **4건**: `xasl_to_stream.c:4279` `memmove`, SP 경로 2건과 method 경로 2건. "0~2 bytes after a block of size 152" | **0건** (Invalid read/write 전체 0건) |
| csql 결과 | `pl_f(1)=2`, `CALL pl_p(3)=NULL`, `pl_f(pl_f(10))=12`, `pl_many(...)='q17'`, Java SP는 클래스가 없다는 실행 오류 | 시간 표시를 뺀 출력이 base와 같음 |
| CS 모드 (`csql -C`, debug `cub_server`) | 실행하지 않음 | 모든 결과가 SA와 같음. `check_range` assert 없음, 서버 생존, core 없음 |

## 2. 변경 내용과 영향

```c
-  size = packer.get_current_size () + OR_INT_SIZE;
+  packed_length = (int) packer.get_current_size ();
+  size = OR_INT_SIZE + packed_length;
   offset = xts_reserve_location_in_stream (size);       /* 예약 크기는 그대로 */
-  ptr = or_pack_int (ptr, size);
-  memcpy (ptr, eb.get_ptr (), size);
+  ptr = or_pack_int (ptr, packed_length);
+  memcpy (ptr, eb.get_ptr (), packed_length);
```

- 예약 크기 `xasl_stream_make_align (4 + L)`는 수정 전후가 같습니다. 그래서 스트림 배치, 오프셋, 전체 크기는 달라지지 않습니다.
- 바뀌는 것은 두 가지입니다. 길이 머리 값이 `L + 4`에서 `L`로 바뀌고, 수정 전 코드가 뒤에 붙이던 힙 쓰레기 4바이트가 사라집니다.
- 이 바이트를 쓰는 곳과 읽는 곳은 각각 두 곳뿐입니다.
  - 쓰는 곳: `xasl_to_stream.c:5718` (`method_spec->sig_array`), `:6379` (`sp->sig`).
  - 읽는 곳: `stx_build_pl_sig*` (`stream_to_xasl.c:3269`, `:3282`).
  - 읽는 쪽은 길이 머리를 `packing_unpacker`의 범위로만 씁니다. 길이 머리 값으로 건너뛰며 탐색하는 코드, 해시, `memcmp`는 없습니다.
  - Java PL 서버는 XASL 스트림을 받지 않습니다.

## 3. 안전성 근거 (diff 밖의 영향 포함)

| ID | 안전 조건 | 근거 | 증거 수준 |
|---|---|---|---|
| SF1 | 쓰기(4 + L)는 예약 영역 `align8(4 + L)` 안에 들어가고, 복사(L)는 `eb` 할당 크기 안에 들어간다 | 정의상 `4 + L ≤ align8(4 + L)`. 프로브 12,046건과 28,040건에서 `get_current_size () == get_all_packed_size () == eb` 크기였고, 예약 영역 뒤 canary/sentinel 위반은 0건이었다 | 3 + 4 |
| SF2 (**공동 검증 질문**) | 길이 머리를 정확히 L로 잡아도 언팩에 L보다 많은 바이트가 필요하지 않다 | packer/unpacker는 **절대 주소** 기준으로 정렬한다(`PTR_ALIGN`, `packer.cpp:876/1012`). `pl_signature`, `pl_arg`, `pl_signature_array`가 팩하는 요소는 모두 INT(4) 정렬이다. int, bool(int로 팩), int 배열, OID, 문자열(작은/큰 문자열 모두 뒤에서 INT로 정렬)이 그렇고, `MAX_ALIGNMENT`, short, bigint, `db_value`는 없다. 그래서 **L은 항상 4의 배수**이다. 팩 쪽 `eb`는 클라이언트의 `new char[]`라서 16바이트 정렬이다. 언팩 쪽 `packed_xasl + offset + 4`는 offset이 8의 배수이고(`XASL_STREAM_ALIGN_UNIT = sizeof(double)`), base는 malloc 버퍼(prepare: `network_interface_sr.cpp:6202`)이거나 8바이트 정렬이 assert된 수신 버퍼 + 8(`receiver.cpp:153`)이다. 양쪽 모두 4로 나눈 나머지가 0이므로 언팩 쪽 패딩이 팩 쪽과 같고, 언팩은 정확히 L에서 끝난다. 길이 머리의 `or_unpack_int`가 이미 INT 정렬을 assert하므로 정렬이 어긋난 base는 구조적으로 배제된다 | 4 (실제 packer/`pl_signature` 코드를 링크한 프로브) + 5 (실제 DB의 SA/CS 실행) |
| SF3 | `L + 4`에 의존하던 소비자가 없다 | 위 2절의 쓰는 곳/읽는 곳 열거. `xts_sizeof`는 포인터 슬롯만 센다(`xasl_to_stream.c:8445`). 병렬 scan과 hash join도 같은 `packed_xasl`을 다시 언팩한다 | 2–3 |
| SF4 | 버전이 섞인 조합에서도 언팩된다 | 이전 클라이언트와 새 서버: 범위 L + 4 ≥ 소비량 L. 새 클라이언트와 이전 서버: 범위 L = 소비량 L. 읽는 코드는 CBRD-25184(`1ea4a86e0a`) 이후 바뀌지 않았다. 프로브에서 OLD 형식(길이 머리 L + 4)으로 쓴 스트림도 `consume_mismatch=0`이었다 | 3–4 |

해당 없음으로 판단한 영역과 그 근거:

- **HA / 디스크 호환성:**
  - 질의 XASL 스트림은 요청마다 클라이언트에서 만들어지고 서버의 xcache 메모리에만 머뭅니다. 엔트리가 제거되면 해제되고(`xasl_cache.c:825-827`) 디스크에 쓰이지 않습니다.
  - HA는 로그 레코드를 복제하고, DDL은 문장 텍스트로 복제합니다(`la_apply_statement_log`).
  - 디스크에 저장되는 필터 인덱스, 함수 인덱스, 파티션 식의 스트림에는 PL 시그니처가 들어갈 수 없습니다(parser 화이트리스트).
- **동시성 / 복구:**
  - `xts_*` 상태는 클라이언트 라이브러리 안의 file-static 전역이고, 한 번에 한 컴파일만 사용합니다. 이 PR은 이 구조를 바꾸지 않습니다.
  - 로그 레코드, 페이지, 영속 상태와 관련이 없습니다.
- **성능:** 코드 기준으로 판단했고 측정하지 않았습니다. 호출마다 4바이트 복사가 줄고 형변환과 덧셈이 하나씩 늘어납니다. 새 할당은 없고 스트림 크기도 같습니다.

## 4. 수행한 검증

| 검사 | 명령 / 조건 | 결과 |
|---|---|---|
| 빌드 (head) | `debug_gcc` 프리셋 `configure-build-and-install` | **PR과 무관하게 실패.** `unit_tests/oos/test_oos_vacuum_server.cpp:1243`이 `heap_alloc_new_pages`의 새 인자 `bestspace`를 넘기지 않음. 시그니처는 `f4c1a82107` (CBRD-27761)에서 바뀌었고, 공통 조상과 현재 `origin/develop` tip에서도 같은 상태 |
| 빌드 (head) | `debug_gcc_nounit` (debug, assert 켜짐, 단위 테스트 끔) `configure-build-and-install` | 성공 |
| 정적 분석 | `cubrid-static-check 5719a3b2f0 ff4ad237b3` (cppcheck, clang-tidy bugprone, PMD CPD, lizard) | 새 항목 0건. `xts_save_packable_object` 함수 길이 29 → 31, CCN 4 |
| 형식 | `git diff --check`, GNU `indent -l120 -lc120` 변경 구간 비교 | 통과, 차이 없음 |
| 실행: head SA | `valgrind --tool=memcheck csql -S` (PL/CSQL 함수/프로시저, 중첩 호출, 인자 7개 함수, 서브쿼리, 클래스 없는 Java SP, 255바이트 이상 Java target 이름, method 호출) | Invalid read/write 0건, `xts_*`/`stx_*` 관련 보고 0건 |
| 실행: head CS | debug `cub_server` + `csql -C`, 같은 스크립트 | 결과가 SA와 같음, assert 없음, 서버 생존 |
| 실행: base SA (변경 귀속) | 같은 빌드에서 `xasl_to_stream.c`만 공통 조상 버전으로 바꿔 설치한 뒤 같은 valgrind 실행. 실행 후 head로 되돌려 다시 설치하고 0건을 재확인 | `xts_save_packable_object` Invalid read 4건 (`xts_process_sp_type` 2, `xts_process_method_spec_type` 2) |
| 프로브 (Opus 리뷰어, 코디네이터 재실행) | PR head와 바이트 단위로 같은 `packer.cpp`, `pl_signature.cpp`를 담은 `libcubridsa`에 링크. 시작 주소를 8로 나눈 나머지 0/4: SP와 method, 이름 길이 0–9와 251–300, auth, 인자 0/1/3개, 시그니처 배열 1–4개 | 12,046건 실패 0, L mod 8 분포 {0: 6015, 4: 6031}. 나머지 1–3은 `or_pack_int` 정렬 assert로 의도대로 중단 |
| 프로브 (Sonnet 리뷰어, 코디네이터 재실행) | 실제 `packer.cpp`, `pl_signature.cpp`, `mem_block.cpp` 컴파일, xts/stx 함수는 고정 커밋에서 그대로 추출. old/new × debug/release × ASan/plain | new: 28,040건과 인접 쌍 2,000건 모두 이상 없음. old(ASan): `heap-buffer-overflow READ … 0 bytes to the right of 44-byte region` 재현. old(release): L%8==4인 14,315/14,315건이 예약 영역을 넘어 씀 |

Java SP와 method는 클래스나 구현이 없어 실행 단계에서 오류를 냅니다. 하지만 직렬화와 역직렬화는 실행 전에 끝나므로 검증 대상 경로는 모두 지나갑니다. base 실행의 Invalid read 4건이 그 증거입니다.

## 5. 비차단 관찰

PR 설명의 문구 한 군데를 정정할 것을 제안합니다. 코드 수정과는 관계없습니다.

- PR 설명에는 "팩 길이를 8로 나눈 나머지가 1~4이면 예약 영역 뒤 1~4바이트를 더 쓴다"고 되어 있습니다.
- 그런데 L은 항상 4의 배수이므로, 수정 전 코드는 **`L % 8 == 4`일 때 정확히 4바이트**를 넘어 썼습니다. 프로브에서는 전체 시그니처의 약 절반이 여기에 해당했습니다.
- 수정 전 코드가 `eb`를 넘어 읽은 양은 항상 4바이트였습니다.

## 6. 이 PR과 무관한 기존 문제 (참고)

모두 이 PR 이전부터 있던 코드입니다. 이 PR이 새로 만들거나 악화시키지 않았으므로 병합을 막지 않습니다.

1. **develop의 `UNIT_TEST_OOS` 빌드 실패.** `unit_tests/oos/test_oos_vacuum_server.cpp:1243`이 CBRD-27761(`f4c1a82107`) 이후 `heap_alloc_new_pages` 시그니처와 맞지 않습니다. `debug_gcc` 전체 빌드가 실패합니다.
2. `xts_save_packable_object`는 `packer.has_error ()`를 확인하지 않습니다. `stx_build_pl_sig*`는 `unpacker.has_error ()`를 확인하지 않고 항상 non-NULL을 반환합니다. `stx_restore_pl_sig*`는 `new (std::nothrow)`의 NULL을 확인하지 않습니다(`stream_to_xasl.c:1334-1339`, `1369-1374`).
3. `pl_signature::get_packed_size` / `pl_arg::get_packed_size`는 `curr_offset`으로 `start_offset + size` 대신 누적 증가분을 넘깁니다. 지금은 모든 요소가 INT 정렬이라 결과가 맞지만, short, bigint, `MAX_ALIGNMENT` 필드를 추가하면 크기 계산이 틀어집니다.
4. CBRD-28399 이후 `set_buffer_and_pack_all`이 `cubmem::bad_block_alloc`을 던질 수 있는데, 클라이언트 `xts_*` 경로에는 이를 잡는 곳이 없습니다. 메모리가 부족하면 `std::terminate`로 끝납니다.

## 7. 커버리지, 한계, 예산

- **커버리지:** 변경 경로 하나와 관련 불변식을 모두 다루었습니다. 상세는 [coverage.md](coverage.md)에 있습니다.
- **공동 검증 질문 SF2:** Opus와 Sonnet 리뷰어가 각자 조사했고 결론이 같았습니다.
- **한계:**
  - ASan 프리셋으로 전체 빌드는 하지 않았고, valgrind와 ASan 프로브로 대신했습니다.
  - release 빌드에서는 실행하지 않았습니다.
  - CS 모드는 head만 실행했습니다.
  - CI 결과는 이 검토 범위가 아닙니다.
- **예산:** bounded 모드였고 하드 상한은 적용되지 않았습니다. 리뷰어 2명(Opus xhigh, Sonnet xhigh)이 각각 약 25분 목표 안에서 끝났습니다. 재시도는 없었고, 사용량 계측은 제공되지 않았습니다.

<!-- cubrid-code-review: CUBRID/cubrid#9065 base=5719a3b2f0a44e608f0802051a46d69471f272f4 head=ff4ad237b3a8f0a42855c20076c034bcf819c31f -->
