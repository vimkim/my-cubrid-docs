# CUBRID 헤더(.h/.hpp)의 C++ 컴파일에 따른 잠재 문제: 후속 서베이

- 대상: `~/gh/cb/develop` @ `ee957d8b63` (develop), Linux x86-64, GCC 11.5, `build_preset_debug_gcc`
- 작성: 2026-12-17 (Asia/Seoul), Herdr Space `c-as-cpp-survey` (w330)
- 관련: Epic [CBRD-29099](https://jira.cubrid.org/browse/CBRD-29099), 1차 서베이 [survey-report.md](survey-report.md)
- 질문: `.h`는 단독으로 컴파일되지 않고 include하는 TU와 함께 g++로 빌드된다. 1차 서베이는 헤더 코드를 TU 단위로만 검사했다. 헤더에서만 생기는 C++ 문제 세 가지를 따로 조사했다.
  - H1: ODR 위반 (헤더가 TU마다 다르게 컴파일되어 한 바이너리에 섞임)
  - H2: 헤더 스코프 객체의 linkage 차이 (C++에서 `const`가 internal linkage)
  - H3: 키워드나 표준 이름을 재정의하는 헤더 매크로와 include 순서
- 원본 리포트: [evidence/H1-odr.md](evidence/H1-odr.md), [evidence/H2-header-linkage.md](evidence/H2-header-linkage.md), [evidence/H3-keyword-macros.md](evidence/H3-keyword-macros.md). raw 데이터(약 250MB)는 저장소 규칙에 따라 커밋하지 않았고 작성자 로컬 `~/.local/state/c-as-cpp-survey/headers/{H1,H2,H3}/`에 있다. 축별 리포트가 가리키는 `H1/`, `H2/`, `H3/` 경로는 이 로컬 디렉터리 기준이다
- `~/gh/cb/develop`는 바꾸지 않았다. LTO 오브젝트는 저장소 밖에서 만들고 지웠다.

## 0. 결론

1. **H3 서버 `#define new`에서 실제 결함 2건과 위험 1건이 나왔다.** 나머지 두 축(H1, H2)은 실행 중인 프로세스에서 동작을 바꾸는 문제가 없다.
2. **Critical, High 없음.** Medium 3건(H3-1, H3-2, H3-4), 나머지는 Low/Info/잠재.
3. **가장 구체적인 결함: H3-1.** 서버 빌드의 `new` 매크로가 C++17 extended alignment를 무시해 `alignas (64)` 객체 6곳이 16바이트 정렬 메모리를 받는다. 컴파일러 경고가 없다.

## 1. 정량 요약

| 축 | 방법 | 결과 |
|---|---|---|
| H1 ODR | 1543 TU를 `-flto`로 재컴파일 후 라이브러리별, 실제 프로세스 42개별로 `-Wodr -Wlto-type-mismatch` 링크. inline/template COMDAT 본문 비교 | `cubrid` 0, `cascci` 0, `cubridsa`/`cubridcs`/`cubridcs_mc` 각 3건. 프로세스 기준 6건(근본 원인 5개). 의미가 다른 inline 본문 0건 |
| H2 linkage | 서버/SA/CS 오브젝트의 local data 심볼 census + 소스 sweep | TU별로 갈라지는 mutable 상태 0, 주소 비교 0, C/C++ linkage 불일치 0. 중복 상수 약 124개(debug 기준 라이브러리당 약 54KB, `-O2`에서 대부분 사라짐) |
| H3 매크로 | 헤더 매크로 인벤토리, 1533 TU `g++ -E -H` include 순서 측정, 서버 TU 340개 매크로 전개 집계 | 키워드/표준 이름 재정의 27개. `memory_wrapper.hpp` 마지막 include 규칙 준수 320/320. `memory_cwrapper.h`(규칙 없음) 뒤에 STL/서드파티 헤더가 오는 TU 206/328 (현재 실제 전개 0건) |

## 2. 주요 발견

| ID | 등급 | 상태 | 근거 | 내용 |
|---|---|---|---|---|
| H3-1 | Medium | Verified | `src/base/memory_wrapper.hpp:68-81`, `query_hash_join.c:467, 494, 10761` (타입), 할당 `query_hash_join.c:3556, 4632, 6226, 11427, 11428`, `px_query_executor.cpp:45` | 서버 `new`는 `operator new (size_t, const char *, int)`만 정의하고 align_val_t 오버로드가 없다. C++17은 over-aligned 타입에 대해 이 오버로드로 fallback하므로 `alignas (64)` 객체가 `cub_alloc`(malloc) 정렬만 받는다. SA는 aligned operator를 쓴다. false sharing 방지 의도가 서버에서만 깨지고, 64바이트 정렬을 가정한 SIMD 코드가 생기면 crash 원인이 된다 |
| H3-2 | Medium | Verified | 같은 파일, 201곳/70파일 (그중 157곳/56파일은 SA/CS에서도 빌드) | 서버 `new`는 `noexcept`라 OOM 시 NULL을 반환하고, SA/CS/ASan 서버 빌드는 `std::bad_alloc`을 던진다. 같은 코드가 모드에 따라 실패 방식이 다르다. 예: `query_hash_join.c:3556`의 `catch (const std::bad_alloc &)`는 서버에서 도달 불가. CBRD-29093과 겹침 |
| H3-3 | Low | Verified | `log_prior_inflight.cpp:172`, 생성자 `lockfree_transaction_table.cpp:37-48` | 매칭되는 placement `operator delete`가 없어 서버 `new` 중 생성자가 예외를 던지면 블록이 샌다 |
| H3-4 | Medium | Verified | `src/base/mprec.h:356` `#define ratio _Jv_ratio` 외 일반 이름 19개 | `<ratio>`/`<chrono>` 안의 `std::ratio`를 rename한다. 서버 `dtoa.c`, `mprec.c`와 CS 소스 3개에 걸리고, include 순서에 따라 걸리는 파일이 달라진다. 지금은 링크되지만 잠재 ODR/링크 위험 |
| H3-5/6 | Low | Verified | `memory_cwrapper.h:201-205`, 주석 "ANYWHERE" | include 순서가 깨질 때 대부분은 컴파일 오류(`<map>`, `<set>`, `<regex>`, 멤버 이름 `free`)로 잡히지만, `<sstream>`이 `new` 뒤에 오면 libstdc++의 `new`가 조용히 NULL 반환 할당자로 바뀐다 |
| H3-8 | Low | Verified | TU 로컬 `strlen` 매크로 44개 파일 | 헤더 코드까지 전개되어 `int`가 `%zu` 가변 인자로 넘어가는 곳이 있다 |
| H3-9 / H1-7 | Low | Suspected | 공개 `dbi.h` `#define bool char` | C 클라이언트는 `bool = char`, 라이브러리는 C++ `bool`. CBRD-29100(A-7)과 같은 문제 |
| H3-10 | Low | Verified | SA/CS `pthread_mutex_*` stub 21개 파일 | `<mutex>`가 나중에 오면 `std::mutex`가 no-op이 된다. 지금은 우연히 빌드가 잡는다 |
| H1-1 | Low | Verified | `src/compat/dbtype_def.h:37-42` | `DB_VALUE::need_clear`가 C에서는 `char`, C++에서는 `bool`. 레이아웃은 같고 C 코드는 0/1만 쓴다 |
| H1-2 | Low | Verified | `src/parser/cnf.c:46`, `src/parser/view_transform.c:81` | `struct find_id_info`가 두 가지로 정의됨(export 심볼은 없음) |
| H1-3 | Low | Verified(타입)/Suspected(런타임) | `src/base/lock_free.h:147` | `unittests_lf`가 `UNITTEST_LF`로 `lf_tran_entry`에 필드 2개를 추가하고, 레이아웃이 다른 `libcubrid`와 같은 전역 12개를 함께 링크한다 (테스트 한정) |
| H1-4/5 | Low | Verified | `DBDEF_HEADER_`를 정의하는 엔진 파일 3개, `broker_cas_cci.h` vs CCI `cas_cci.h` | `T_CCI_CUBRID_STMT`가 `int` vs enum, `T_CCI_U_TYPE` enumerator 이름 차이. ABI는 같음 |
| H1-6/8 | 잠재 | Verified | — | `libcubridsa`와 `libcubridcs`를 한 프로세스에 올리면 타입 21개, 함수/변수 37개 충돌(현재 도달 경로 없음). `csql_lexer.c`를 C++로 바꾸면 `yy_buffer_state`가 두 가지로 정의됨 |
| H2-1 | Low | Verified | `src/object/identifier_store.hpp:36` | `const std::string`이 TU 3개에서 따로 생성/소멸(2개는 미사용) |
| H2-2 | Low/Info | Verified | `connection_statistics.hpp:92` (1차 C-17) | guarded initializer가 TU 147개에, 그중 112개에서는 유일한 정적 초기화로 약 69KB |
| H2-3/4 | Low | Verified | `log_lsa.hpp:200` 등, `log_2pc.h:41-43`, `log_impl.h:195-196`, `page_buffer.h:267`, `scan_manager.h:943-946` | 헤더 const 중복과, C++ 규칙에서만 성립하는 non-static const 정의 |

## 3. 권장 후속 조치 (초안, JIRA 미등록)

| 제안 | 포함 ID | 성격 | 등급 | 위치 |
|---|---|---|---|---|
| 14. 서버 `new` 매크로의 정렬, placement delete 누락 정리 | H3-1, H3-3 (+H3-5/6의 `<sstream>`) | Correct Error | Medium | CBRD-29099 새 Sub-task |
| 15. 헤더 매크로 위생: `mprec.h` 일반 이름 매크로, `memory_cwrapper.h` include 순서 규칙과 CI 검사, TU 로컬 `strlen`/`pthread_mutex_*` stub | H3-4, H3-5/6, H3-8, H3-10 | Refactoring | Low~Medium | CBRD-29099 새 Sub-task |
| 16. 헤더 ODR/linkage 정리: `need_clear` 타입, 중복 구조체, `DBDEF_HEADER_`/`T_CCI_U_TYPE` 불일치, 헤더 const를 `inline constexpr`로 | H1-1~H1-5, H1-8, H2-1~H2-4 | Refactoring | Low | CBRD-29107(08, 우연에 기댄 링키지)에 범위 추가 댓글, 또는 새 Low Sub-task |
| H3-2 NULL vs throw | H3-2 | — | Medium | CBRD-29093(C++ 예외 Epic)에 근거 댓글 |
| H3-9/H1-7 `dbi.h` `bool` | H3-9, H1-7 | — | Low | CBRD-29100이 이미 다룸(A-7) — 추가 조치 불필요 |

## 4. 한계

- Linux debug-gcc preset만 봤다. Windows, `NDEBUG`/Release 빌드는 표본 확인만 했다.
- H3-1, H3-3은 컴파일러 front-end 출력과 C++ 표준에 근거하며 실행해서 관찰하지는 않았다.
- H1: `cubrid-cci` submodule이 develop이 기록한 `979c91f3`이 아니라 `ef5470ff`로 checkout되어 있다. H1-4/5 구조는 둘 다에 있다.
- H2 소스 sweep은 휴리스틱이라 오브젝트 census를 기준 수치로 삼았다.

## 5. JIRA 반영 결과 (2026-12-17)

- 14 → [CBRD-29138](https://jira.cubrid.org/browse/CBRD-29138) (CBRD-29099 Sub-task, Relates CBRD-29093)
- 15 → [CBRD-29139](https://jira.cubrid.org/browse/CBRD-29139) (CBRD-29099 Sub-task)
- 16 → [CBRD-29107](https://jira.cubrid.org/browse/CBRD-29107)에 헤더 ODR/linkage 범위 추가 댓글
- H3-2 → [CBRD-29093](https://jira.cubrid.org/browse/CBRD-29093)에 측정 근거 댓글
- 초안 작성 중 정정: `query_hash_join.c:10761` 타입은 `new`가 아니라 `calloc`(`:11435`)으로 할당되어 6곳에서 제외하고 관련 관찰로 옮겼다(남은 6곳은 3556, 4632, 6226, 11427, 11428, `px_query_executor.cpp:45`). `cub_alloc`은 malloc 포인터를 그대로 돌려주므로 정렬은 정확히 16바이트다. 영향 지점은 모두 `19d436cc48`(2026-12-04)에서 들어와 릴리스 태그에는 없다. H3-4 영향 오브젝트는 8개, `strlen` 매크로 파일은 43개다.
