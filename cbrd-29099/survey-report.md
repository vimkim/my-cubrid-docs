# CUBRID `.c`-as-C++ 잠재 문제 전수 서베이 리포트

- 대상: `~/gh/cb/develop` @ `ee957d8b63` (develop, 2026-12-15). 빌드 근거: `build_preset_debug_gcc` (Debug, GCC 11.5, Linux x86-64)
- 작성: 2026-12-17, Herdr Space `c-as-cpp-survey` (w330) Space Lead
- 제외 범위: C++ exception / `noexcept` (별도 Space `cpp-exception-audit`). 교차 참조만 §8에 남김
- 워킹 트리: 무변경 확인 (§9)
- 상세 근거: 영역별 리포트 4건 (`evidence/`, §10). raw 로그는 저장소에 넣지 않았다(§10)
- JIRA: Epic [CBRD-29099](https://jira.cubrid.org/browse/CBRD-29099), Sub-task CBRD-29100~29112 (§13)

---

## 0. 결론 요약 (Decision-first)

1. **규모**: 추적 중인 `src/**/*.c` 338개 가운데 324개(Linux 기준)가 `g++ -std=c++17`로 빌드됨. 컴파일 DB 기준 `.c` 엔트리는 C++ 947건, 진짜 C 12건(고유 파일 6개). `.c` 338개 중 213개는 이미 C++ 전용 기능(STL, 클래스, 템플릿, RAII 등)을 씀. 확장자 `.c`는 "C 코드"라는 뜻이 아님.
2. **Critical 등급은 없음.** 정상 경로에서 확정적으로 메모리를 손상시키는 결함은 찾지 못함. 대신 **High 5건**이 있고, 모두 실제 경로에서 재현했거나 코드로 확인함.
   - **A-1** 설치되는 공개 C API 헤더 `db_date.h`, `db_elo.h`에 `extern "C"`가 없음 → 함수 64개가 C++ mangled 이름으로만 export됨 → **Linux C 클라이언트에서 링크 실패 (재현함)**. 2018년 회귀(`29ee98f611`, CBRD-21949).
   - **C-1** loaddb SA의 `longjmp`가 C++ bison parser 프레임(`std::vector` 스택 보유)을 건너뜀. OOM뿐 아니라 **잘못된 행 하나로 중단되는 일반 데이터 오류 경로**에서도 발생.
   - **C-2** 서버 워커 스레드의 fatal 경로 `exit()`이 C++ 정적 소멸자 288개(서버 파일 204개, 그중 93개가 `.c`)를 실행함. 그동안 daemon과 워커는 계속 돌면서 lock-free hash, `LF_TRAN_SYSTEM`, `lk_Gl`, `vacuum_Data`를 사용함. C였을 때는 무해했던 `exit()`이 C++ 전환 뒤 종료 시 크래시나 hang을 부를 수 있는 경로가 됨.
   - **D-1** CI cppcheck가 `.c`/`.h`를 C로 파싱함. 141개 파일이 syntax error로 분석되지 않는데, 그 오류가 suppression 목록에 있어 **엔진의 약 절반이 조용히 분석에서 빠짐**. `--language=c++`로 돌리면 새 지적 5,858건(그중 의미 있는 규칙 511건, 실제 leak 1건 확인).
   - **D-2** CI 포매터 GNU `indent`(C 전용)가 `.c` 안의 C++ 코드를 망가뜨림. `INDENT-OFF/ON` 블록 617개(94개 파일)로 수작업 방어 중이고, 방어되지 않은 C++은 이미 망가진 채 트리에 들어와 있음.
3. **구조적 핵심**: 이 버그 부류를 잡아야 할 도구가 셋 다 꺼져 있음.
   - 컴파일러: `-Wclass-memaccess`가 `(void *)` 캐스트 20곳, `realloc` 매크로 치환, pragma로 가려짐 (B-1).
   - 정적 분석: cppcheck, CodeQL이 C로 파싱함 (D-1, D-3).
   - 플래그: C 전용 플래그 `-Wmissing-prototypes`, `-fstack-protector-strong`이 C++ TU 1533개 중 0개에 적용됨 (D-5, A-9).
4. **권장**: Epic 1개와 하위 이슈 6개(§7). 1순위는 A-1(공개 API 링크 실패, 수정 범위 작음), C-1/C-2(실제 경로 UB), D-1(CI 분석 복구).

---

## 1. 조사 방법

| 영역 | 범위 | 방법 | 상세 리포트 |
|---|---|---|---|
| A | 빌드 매트릭스, C/C++ 공유 헤더 ABI, ODR, `extern "C"` | `compile_commands.json`(1545건)과 `build.log` 대조, `nm`으로 심볼 mangling 확인, 실제 C 클라이언트 링크 재현 | `evidence/A-build-matrix-abi.md` |
| B | malloc/free/realloc/memset/memcpy를 non-trivial 타입에 적용 | C++ TU 1533개 전체에 GCC/clang `-fsyntax-only` 경고 sweep, libclang 타입 trait 스캔(레코드 타입 810개), clang-tidy 574개 파일, 캐스트 제거 재현 | `evidence/B-memory-ops.md` |
| C | setjmp/longjmp, varargs, union, SIOF/종료 순서, linkage, goto+RAII, 기타 의미 차이 | 1533 TU 진단 pass, `objdump`/`nm`으로 static init/dtor 등록 수 집계, 호출 체인 수동 추적, 최소 재현 컴파일 | `evidence/C-semantics-linkage.md` |
| D | 포매터, 린트, IDE, CI, 경고 플래그 사각지대 | cppcheck C vs C++ 비교 sweep(338개 파일), clang-tidy/clangd DB 유무 비교, `-Wmissing-declarations` pass, indent 재현 | `evidence/D-tooling.md` |

- 모든 발견에 Verified(코드를 읽었거나 검사를 돌림) / Suspected 표기. Space Lead가 A-1, C-1, C-2, C-3, C-6, D-1을 직접 재확인함 (§9).
- 분석용 컴파일은 모두 `-fsyntax-only`, 출력 `/dev/null`, `-o/-MD/-MF/-MT` 제거 상태로 실행함. 트리에는 아무것도 쓰지 않음.

---

## 2. 빌드 매트릭스 요약 (Scope 1)

| 소스 | 컴파일러 | 컴파일 DB 엔트리 | 고유 파일 |
|---|---|---|---|
| `.c` | g++ `-std=c++17` | 947 | 338 (tracked src + cci) |
| `.c` | gcc (진짜 C) | 12 | 6 |
| `.cpp` | g++ | 586 | 238 |

**진짜 C로 남은 6개 파일과 이유** (C→C++ 이관 시 지키거나 대체해야 할 제약):

| 파일 | 대상 | C인 이유 |
|---|---|---|
| `src/compat/dbtype_function.c` | cubridsa/cs/cs_mc | 공개 C API를 unmangled로 export (`sa/CMakeLists.txt:739-744`) |
| `csql_grammar.c`, `csql_lexer.c` (생성 파일) | 같은 3개 | `LANGUAGE C` 강제 |
| `src/cm_common/cm_broker_jni.c` | cmstat | JNI `Java_*` 엔트리 (`cm_common/CMakeLists.txt:33-36`) |
| `timezones/tzlib/timezones.c` (생성 파일) | cubrid_timezones | 파일 스코프 `const`가 C++에서 internal linkage가 됨 (A-4) |
| `src/executables/gencat.c` | gencat | 기본값 |

- 한 타깃에서는 C, 다른 타깃에서는 C++로 빌드되는 `.c` 파일: **0개** (다중 타깃 `.c` 259개 모두 확인).
- 모듈별 C++ 빌드 `.c` 파일 수: broker 67, base 45, query 38, executables 32, storage 27, transaction 26, object 18, parser 18, compat 14, optimizer 10, cm_common 8, connection 7, communication 4, loaddb 3, 기타 7.
- 이력: 2017년 `4feb3eb3a6`(CBRD-21142)에서 317개 파일을 한꺼번에 C++ 빌드로 전환했고 `c_to_cpp.sh`도 이때 추가됨. 일괄 rename은 실행되지 않음. 그 뒤 `.c→.cpp` rename은 10건뿐. 2025-01-01 이후 새로 추가된 `.c`는 32개(`.cpp/.hpp`는 237개). 새 `.c` 파일이 계속 생기고 있음.

---

## 3. 최우선 후보 (실제 버그/UB 가능성 순)

| 순위 | ID | 등급 | 상태 | 핵심 증거 | 영향 |
|---|---|---|---|---|---|
| 1 | A-1 | High | Verified, 재현 | `src/compat/db_date.h:35` (`extern "C"` 없음), `src/compat/db_elo.h:41`. `nm -D libcubridcs.so.11.5` → `_Z17db_date_to_stringPciPj`, `_Z11db_elo_sizeP6db_elo` | C 클라이언트에서 `undefined reference` (55+9 함수). Windows는 `.def`로 export되어 영향 없음 |
| 2 | C-1 | High | Verified | `src/loaddb/load_sa_loader.cpp:6943` `setjmp`, `:7174` `longjmp`, `src/loaddb/load_driver.cpp:93` `parser parser (*this);` | 잘못된 데이터 행으로 중단될 때마다 C++ parser 소멸자를 건너뜀 (UB, leak, 상태 오염) |
| 3 | C-2 | High | 메커니즘 Verified / 결과 Suspected | `src/transaction/log_page_buffer.c:12334` `exit (EXIT_FAILURE)`, `src/base/error_manager.c:1928`, `dblink_2pc_daemon.c:728`. 정적 소멸자 288개 등록 | fatal 종료 중 살아 있는 스레드가 이미 파괴된 lock-free hash와 `LF_TRAN_SYSTEM`(12개 전역, `lock_free.c:48-59`)을 사용함 → 2차 크래시/hang, core 오염 |
| 4 | D-1 | High | Verified | `.github/workflows/check.yml:185` (`--language` 없음), `.github/workflows/cppcheck-spr-list:1,5` (`syntaxError`, `preprocessorErrorDirective` suppress) | 141개 파일 미분석인데 CI는 통과. C++ 모드에서 실제 leak 확인: `src/executables/master_heartbeat.c:1452` `pids = realloc (pids, size)` |
| 5 | D-2 | High | Verified | `INDENT-OFF/ON` 617블록/94파일. 망가진 예: `std::lock_guard < std::mutex >`, `query_executor.c:20790` range-for가 0열로 밀림 | 동작 영향은 없음(컴파일은 됨). 가독성, 리뷰, 이후 C++ 도입 비용이 큼 |
| 6 | C-3 | Medium | 메커니즘 Verified | `src/executables/master.c:237-250` SIGTERM 핸들러가 `er_set` 후 `exit (1)` 호출 → 전역 `std::unique_ptr<server_monitor>` 소멸자가 mutex를 잡고 thread를 join (`master_server_monitor.cpp:53-75`) | cub_master 종료 시 deadlock, 또는 신호가 monitor 스레드에 떨어지면 `std::terminate` (`auto_restart_server=true`가 기본값) |
| 7 | C-6 | Medium | 코드로 확인 | `src/base/error_manager.c:1388` `er_event ()`를 `er_Log_file_mutex`(non-recursive `std::mutex`, `:144`)를 잡은 채 호출. pipe가 끊기면 `er_event` → `er_set` → 같은 mutex 재잠금 | 서버 self-deadlock. jmp_buf가 프로세스 전역 하나라 여러 스레드가 공유함 |
| 8 | C-4 | Medium | Verified | `src/transaction/boot_sr.c:1321` Ctrl-C 핸들러에서 `_longjmp` → `page_buffer.c:7064` `scope_exit`, `error_manager.c:1622` 로그 lock을 건너뛸 수 있음 | createdb 중 Ctrl-C로 self-deadlock 가능. Windows 분기는 이미 flag 방식 |
| 9 | A-2 | Medium | Verified | `src/compat/dbtype_function.i:1060-1080, 1686-1694` `#if __cplusplus` (`6f5ac7a9f9`, 2026-11-26) | 같은 함수가 C 빌드(export)와 C++ 빌드(static inline)에서 다르게 동작하고, 한 프로세스에 둘 다 존재함 (`db_make_numeric` 등) |
| 10 | C-5 | Medium | Verified | `src/parser/parse_tree.c:268` longjmp → `name_resolution.c:5195` (`std::unordered_map`), `semantic_check.c:11619` (`std::string`), `parser_support.c:8608` | parser OOM 시 C++ local 소멸자를 건너뜀 (malloc 실패 이후에만) |
| 11 | B-1 | Medium | Verified | `(void *)` 캐스트 20곳 (`lock_manager.c:1463`, `object_representation_sr.c:2356`, `query_executor.c:8033`, `log_page_buffer.c:1775`), `memory_cwrapper.h:201-205` `realloc→cub_realloc`, `scan_manager.h:534,549` pragma | 경고 sweep 결과 0건은 깨끗해서가 아니라 가려져서임. 캐스트를 빼면 5/5곳에서 경고가 다시 뜸 |
| 12 | D-5 | Medium | Verified | `CMakeLists.txt:236-251, 643-647`. `-Wmissing-declarations` pass → 58개 함수/30개 파일 | prototype 검사와 stack protector가 C++ TU에서 사라짐. storage 13, transaction 12, compat 10 |

---

## 4. 카테고리별 정량 요약

### 4.1 Scope 2 — non-trivial C++ 객체에 대한 C 메모리/제어 연산

| 항목 | 정량 결과 | 결론 |
|---|---|---|
| `-Wclass-memaccess` / `-Winvalid-offsetof` (GCC), clang memaccess / non-POD varargs | 1533 TU 모두 0건 | 경고가 가려진 상태 (B-1) |
| libclang 타입 trait 스캔 | non-trivial 타입 41개에서 191건: malloc 계열 할당 63곳(34 타입), mem* / qsort 27곳(그중 20곳은 `(void *)` 캐스트), free/realloc 88곳 | 대부분 우연히 동작함(Low). 위험 패턴은 아래 |
| realloc으로 live 객체 이동 | `lock_manager.c:1506` `lock_group`(pthread mutex/cond/atomic) | B-2: glibc에서는 Low, self-pointer mutex가 있는 플랫폼에서는 High |
| 생성자 우회 | lock-free hash 엔트리 6종의 구 경로(`new_lfhash=false`, B-3), `or_attribute` calloc 5곳(B-4), `std::atomic` 멤버를 얻은 C 구조체 5종(`css_conn_entry`, `OR_INDEX`, `DISK_CACHE`, `PGBUF_BCB`, `LOG_ZIP`, B-5), `AREA_BLOCK`의 `lockfree::bitmap`(B-8) | 현재 도달 불가이거나 C++17에서는 우연히 동작. C++20에서는 formal UB (추정). 이미 drift 발생: `xasl_cache.c:644` |
| `LOG_HEADER` memcpy | deleted assignment와 atomic LSA가 있는데 memcpy (B-6) | 설계는 의도적. 동시성 race 여부는 별도 확인 필요 |
| `qsort` on non-trivially-copyable | 45곳 확인, 0건 | Clean |
| 공유 메모리 타입 | broker shm 타입은 모두 trivial | Clean |
| placement new + 명시적 소멸자 | 정상 패턴 17 타입 (hash join, memoize, worker_manager, parallel scan) | 참고 모범 사례: `serial.c:3466` |
| setjmp/longjmp가 C++ 프레임을 넘음 | loaddb SA(C-1, 일반 경로), createdb Ctrl-C(C-4), parser OOM(C-5) | High 1, Medium 2. csql SIGPIPE와 optimizer는 C 프레임만 넘음 (C-8) |
| varargs로 C++ 객체 전달 | 0건 | Clean. `va_list` memcpy 1건(`error_manager.c:1543`, C-13) |
| `offsetof` on non-standard-layout | `scan_manager.h` scan ID union, pragma로 억제 (B-9) | Low, GCC 레이아웃에 의존 |

### 4.2 Scope 3 — 언어 의미, 링키지, 수명

| 항목 | 정량 결과 | 결론 |
|---|---|---|
| 정적 소멸자 등록 | 서버 288개 / 204개 파일 (93개가 `.c`) | 종료 순서 위험 (C-2, C-3). 정적 초기화 순서(SIOF)의 구체 사례는 0건 |
| `thread_local` + 소멸자 | `tde.c:1231`, `query_dump.c:3298` | detached 워커와 `exit()`가 겹칠 수 있음 (C-7, Suspected) |
| 신호 핸들러의 async-signal-unsafe 호출 | cub_master(C-3), boot_sr(C-4), loaddb 등 (C-9) | Medium~Low |
| `extern "C"` 누락 | 공개 헤더 2개(A-1), `cci_xa.h`(A-5, 서버가 `cci_xa_prepare`를 mangled 이름으로 호출), libcmstat가 libbrokeradmin의 mangled 함수 15개 사용 | `--no-undefined`가 없어 불일치는 런타임 로드 때 드러남 |
| dlsym / JNI | dlsym 대상은 모두 unmangled (`utility.h:1948-2069`의 `extern "C"` 블록에 의존, A-6). JNI 파일은 C | 새 유틸리티를 그 블록에 빠뜨리면 런타임에서 실패 |
| `inline` 의미 차이 | `chartype.h` `char_isspace`: C TU(grammar/lexer)가 C++ TU 23개의 weak COMDAT 복사본에 기대 링크됨 (A-3, Debug `-fno-inline`) | 우연한 링크 성공 |
| `const` 링키지 | 생성된 timezone/locale 라이브러리를 C++로 빌드하면 심볼 16개 중 1개만 export됨 (A-4) | C 유지가 필수인데 문서화되지 않음 |
| `bool` | 공개 헤더가 C 클라이언트에 `bool = char`를 줌. 구조체 레이아웃은 동일(공개 31, 내부 28 타입) (A-7) | 0/1 이외의 값이 라이브러리 `bool`로 들어올 수 있음 |
| union type punning / strict aliasing | 엄격 경고 172건/49개 파일, `OR_GET/PUT_INT` 바이트 캐스트 514곳. `-fno-strict-aliasing` 없음. 최소 재현 2건은 `-O2`에서 정상 코드 생성 | Low (C-10, C-11). punning은 dtoa에만 있음(GCC 지원) |
| out-of-range enum | `(DB_TYPE) -224` 등, `CHECK_CONNECT_ERROR`를 통해 192곳 (C-12) | C++17에서 formal UB, GCC는 악용하지 않음 |
| VLA | 23개, 모두 `numeric_opfunc.c`, 프레임당 최대 약 1KB (C-15) | Low |
| compound literal | `system_parameter.c:6021-6038` 테이블, g++/clang의 수명 연장에 의존 (C-14) | Low |
| goto + RAII | `goto`가 있는 `.c` 함수 2034개 중 28개가 C++ 객체를 가짐, 8개 확인, 결함 0 (C-18) | Low |
| 중복 심볼 | CCI와 엔진 양쪽의 `porting.c`에서 강한 심볼 22개 중복, CCI `stristr`가 NUL 대신 `'0'`과 비교 (A-11) | Low (C 버그 포함) |

### 4.3 Scope 4 — 정적 분석, 린트, IDE, 도구 체인

| 도구 | 언어 판정 방식 | CUBRID `.c`에 대한 영향 | 등급 |
|---|---|---|---|
| CI cppcheck 2.13 | 확장자 → C | 141개 파일 syntax error, 42개는 `#error`에서 중단 (16개는 `numeric_opfunc.h:54`), 모두 suppress됨 | High (D-1) |
| GNU indent (CI 포매터) | C 전용 | C++ 문법 훼손, 617블록 수작업 방어 | High (D-2) |
| CodeQL `--build-mode=none` (개인 suite) | 확장자 → C | 같은 소스가 `.c`면 extractor 오류 500건, `.cpp`면 0건 | Medium (D-3) |
| clangd / clang-tidy | 컴파일 DB에 엔트리가 있으면 `-x c++`, 없으면 C | DB에 없는 파일은 `unknown type name 'bool'`. `src/compat` 핵심 헤더 4개를 C로 해석(`dbtype_function.c` 플래그를 빌려 씀). `.clang-tidy` 없음 | Medium (D-4) |
| 컴파일러 경고 | CMake C/CXX 플래그 분리 | `-Wmissing-prototypes`, `-fstack-protector-strong`이 C++ TU에 적용 0건. 대체 플래그 없음 | Medium (D-5) |
| git diff / GitHub linguist | 확장자 | hunk 헤더에 망가진 줄이 표시됨, 언어 통계 C 40.4MB vs C++ 11.3MB | Low (D-6) |
| cubrid-static-check (개인 도구) | DB 기반 | 정상. 헤더는 include하는 파일을 통해서만 분석됨 | Info (D-9) |
| Windows VS | `.def`로 export, VS 프로젝트 파일은 추적되지 않음 | drift 없음 | Info |

- `.c` 안의 `__cplusplus` 조건: 3곳, 그중 dead branch 1곳 (`numeric_opfunc.c:45`). 헤더에는 400줄/181개 파일. 진짜 C TU 6개가 있어 헤더 쪽 guard는 여전히 필요함 (D-7).

---

## 5. 전체 발견 목록 (등급별 인덱스)

| 등급 | 건수 | ID |
|---|---|---|
| Critical | 0 | — |
| High | 5 | A-1, C-1, C-2, D-1, D-2 |
| Medium | 15 | A-2, A-3, A-4, A-5, A-6, B-1, C-3, C-4, C-5, C-6, D-3, D-4, D-5, A-7(Low-Med), C-7(Low-Med, Suspected) |
| Low | 25 | A-8, A-9, A-10, A-11, B-2 ~ B-9, C-8 ~ C-16, C-18, D-6, D-7, D-8 |
| Info | 6 | A-12, A-13, B-10, C-17, D-9, A-14(교차 참조) |

각 ID의 파일:라인 근거, 발췌, 수정안은 영역별 리포트에 있음.

---

## 6. 위험도 판정 기준

- **Critical**: 정상 운영 경로에서 데이터 손상, 복구 불가, 보안 영향이 확정됨. → 해당 없음
- **High**: 실제 사용 경로(일반 오류 경로, 공개 API, CI 게이트 포함)에서 UB나 기능 실패가 확인되었거나, 품질 게이트가 사실상 꺼져 있음
- **Medium**: 실재하는 메커니즘이지만 드문 경로(OOM, 신호, fatal 종료)이거나, 우연에 기대는 링크/동작
- **Low**: formal UB이지만 현재 컴파일러/플랫폼에서는 무해하거나, 현재 도달할 수 없는 경로

---

## 7. 권장 후속 조치 (Epic / 이슈 분할안)

JIRA 등록은 하지 않음 (사용자 승인 필요). 아래는 초안임.

**Epic: `.c` 파일의 C++ 컴파일에 따른 잠재 결함 정리 (C-as-C++ hygiene)**

| # | 하위 이슈 | 포함 ID | 우선순위 | 예상 규모 | 비고 |
|---|---|---|---|---|---|
| 1 | 공개 C API 헤더 `extern "C"` 복구, C 클라이언트 링크 테스트 추가 | A-1, A-7, A-5(`cci_xa.h`) | **P1** | S (헤더 2~3개 + ctest 1개) | 수정 범위가 작고 사용자 영향이 직접적. 공개 API 심볼 이름이 바뀌므로 호환성 검토 필요 (mangled 이름에 링크된 C++ 클라이언트) |
| 2 | loaddb SA `setjmp/longjmp`를 오류 반환/플래그 방식으로 교체 | C-1 (+C-5 parser OOM, C-4 boot Ctrl-C) | **P1** | M | exception Space와 범위 조율 필요 (A-14) |
| 3 | fatal 종료 경로 `exit()` → `_exit()`/`quick_exit()` 정리, 신호 핸들러 async-signal-safe화 | C-2, C-3, C-7, C-9, C-6(er_event 재진입) | **P1~P2** | M | 서버 fatal 경로와 cub_master SIGTERM을 우선 |
| 4 | CI 정적 분석 복구: cppcheck `--language=c++`, suppression 재검토, 의미 있는 511건 triage | D-1, D-3, D-4(`.clang-tidy` 추가) | **P1** | M | 실제 leak 1건(`master_heartbeat.c:1452`)부터 처리 |
| 5 | 경고 게이트 복구: `(void *)` 캐스트 20곳 정리, C++ TU에 `-Wmissing-declarations`, `-fstack-protector-strong` 적용, 58개 함수 static화/헤더 정리 | B-1, D-5, A-9, B-2~B-5, B-8 | P2 | M | realloc 매크로 경로의 경고 복원 방법도 검토 |
| 6 | 장기: C++ 코드가 있는 `.c` 213개를 `.cpp`로 rename하고 포매터를 astyle/clang-format으로 일원화. 진짜 C 6개 파일의 이유를 문서화(A-12) | D-2, A-2, A-3, A-4, A-8, D-6, D-7 | P3 | L (모듈 단위로 분할) | 새 `.c` 파일 추가를 막는 정책을 먼저 (2025년 이후 32개 신규). `git log --follow` 이력 단절 비용 고려 |

**바로 손댈 만한 quick win**: A-1 헤더 guard, `master_heartbeat.c:1452` realloc leak, `numeric_opfunc.c:45` dead branch, A-11 CCI `stristr`의 `'0'` 비교 버그.

---

## 8. 교차 참조 (cpp-exception-audit Space)

- `longjmp`가 C++ 프레임을 넘는 경로(C-1, C-4, C-5)는 exception 경로와 같은 "unwinding 누락" 축임. 수정 방식(오류 코드 vs exception)은 두 Space가 조율해야 함.
- C-3의 `std::terminate` 가능성은 소멸자/`noexcept` 축과 겹침.

---

## 9. 검증 및 무변경 확인

- 착수 시 baseline: `evidence/baseline-status.txt` (`git status --porcelain=v2` + HEAD `ee957d8b63`). 착수 전부터 있던 변경은 submodule `cubrid-cci`, `cubrid-jdbc`의 ` M`뿐임.
- 종료 시: `git status --porcelain=v2`가 baseline과 동일, HEAD와 branch(`develop`)도 동일. `find . -path ./.git -prune -o -newer baseline-status.txt -print` 결과 0건 (빌드 디렉터리와 ignored 파일 포함, 트리 안에 새로 쓰거나 수정된 파일 없음).
- Space Lead 직접 재확인:
  - A-1: `nm -D build_preset_debug_gcc/cs/libcubridcs.so.11.5` → `_Z17db_date_to_stringPciPj`, `_Z11db_elo_sizeP6db_elo`. 헤더에 `extern "C"`/`__cplusplus` 0건.
  - C-1: `load_sa_loader.cpp:6943`(setjmp), `:7174`(longjmp), `load_driver.cpp:93`(`parser parser (*this);`).
  - C-2/C-3: `log_page_buffer.c:12334`, `error_manager.c:1928`, `master.c:237-250`.
  - C-6: `error_manager.c:144`(`std::mutex er_Log_file_mutex`), `:1388`(`er_event ()`).
  - D-1: `check.yml:185`, `cppcheck-spr-list:1,5`, `master_heartbeat.c:1452`.

## 10. 근거 파일

- 영역별 리포트: [A-build-matrix-abi.md](evidence/A-build-matrix-abi.md), [B-memory-ops.md](evidence/B-memory-ops.md), [C-semantics-linkage.md](evidence/C-semantics-linkage.md), [D-tooling.md](evidence/D-tooling.md)
- 저장소에 넣은 보조 파일 (결론을 직접 뒷받침하는 것만):
  - [support/linktest.c](evidence/support/linktest.c): A-1(CBRD-29100) C 클라이언트 링크 실패 재현 소스
  - [support/cppcheck-compare-summary.txt](evidence/support/cppcheck-compare-summary.txt): D-1(CBRD-29111) C 모드와 C++ 모드 cppcheck 비교 수치
  - [support/missing-declarations.txt](evidence/support/missing-declarations.txt): D-5(CBRD-29112) `-Wmissing-declarations` 58개 함수 목록
  - [support/indent-damage-in-tree.txt](evidence/support/indent-damage-in-tree.txt): D-2(CBRD-29109) GNU indent가 망가뜨린 C++ 코드 예시
- raw 로그, 컴파일 job 목록, 심볼 덤프 등(약 126MB, 8,000여 파일)은 저장소 규칙에 따라 커밋하지 않았다. 작성자 로컬의 `~/.local/state/c-as-cpp-survey/evidence/{A,B,C-scratch,D-scratch}/`에 있다. 영역별 리포트가 가리키는 `A/`, `B/`, `C-scratch/`, `D-scratch/` 경로는 이 로컬 디렉터리 기준이다.
  - cppcheck 비교: `D-scratch/cppcheck/compare_summary.txt`, `sweep_c/`, `sweep_cxx/`
  - `-Wmissing-declarations`: `D-scratch/wmd/missing_declarations_in_c.txt`
  - indent 훼손: `D-scratch/indent_off_blocks_c.txt`, `indent_damage_in_tree.txt`
  - 메모리 연산 sweep: `B/` (경고 로그, libclang JSON)
  - static init/dtor 집계, 진단 pass: `C-scratch/`
  - C 클라이언트 링크 재현: `A/`

## 11. 한계

- Linux Debug GCC 빌드 하나만 기준으로 함. Release(`-O2 -Werror`), clang, Windows는 표본으로만 확인.
- B 영역은 파일마다 빌드 모드 하나만 스캔함(서버 우선). `#if !defined(SERVER_MODE)` 코드는 일부 빠짐. raw 메모리에서 잘라 쓰는 객체(`(T*)((char*)p + off)`)는 수동으로만 찾을 수 있음. clang-tidy가 `xasl_generation.c`에서 timeout.
- cppcheck는 로컬 2.22로 측정함(CI는 2.13). 건수는 달라질 수 있음.
- C-2, C-3, C-7은 메커니즘만 확인함. 실제 크래시를 재현하려면 서버 실행이 필요한데, 이번 서베이는 읽기 전용이라 하지 않음.

---

## 12. 정정 사항 (2026-12-17, JIRA 초안 작성 중 재검증)

초안 작성자들이 인용 지점을 소스에서 다시 확인하면서 서베이 내용을 다음과 같이 고쳤다. 초안(`my-cubrid-jira` 브랜치 `c-cpp-mismatch-drafts`)에는 정정된 내용이 반영되어 있다.

- **C-1**: 확인됨. 첫 번째 syntax-check pass에는 jmp_buf가 없고, 값 변환/제약 오류는 load pass에서 처음 드러나 `ldr_abort`가 longjmp한다. 관찰 가능한 영향은 leak이다.
- **C-2 범위 축소**: `error_manager.c:1928`/`:1715`의 exit는 숨은 파라미터 `inquire_on_exit`를 기본값에서 바꿨을 때만 실행된다. `dblink_2pc_daemon.c:728`는 boot 중에만 도달한다. 실제 런타임 경로는 Release 빌드의 `logpb_fatal_error(..., true)`(호출 지점 136곳)다. 288개 중 18개는 `std::ios_base::Init`이다.
- **C-3**: Linux에서는 SIGTERM/SIGINT만 등록된다(SIGABRT는 Windows 전용). `er_set`은 HA가 켜져 있을 때만 실행된다.
- **C-4 하향**: createdb는 SA 모드라 page-buffer unlock이 빈 매크로다. `scope_exit`를 건너뛰는 것은 형식상 UB일 뿐이고, 실제 위험은 `er_Log_file_mutex`의 `std::unique_lock`을 건너뛰는 것이다.
- **C-5**: parser는 클라이언트 라이브러리에만 있어 cub_server는 영향이 없다.
- **C-6 이력**: `er_Log_file_mutex`는 pthread mutex였던 적이 없다. `a7eed68853`(CBRD-21804, 2018) 전에는 재진입을 허용하는 CUBRID critical section이었고, `std::mutex`로 바꾸면서 재진입이 사라졌다. 이 부분이 C++ 전환 특유의 원인이다.
- **A-2**: 유효한 입력에서는 두 복사본의 결과가 같다. Correct Error가 아니라 Refactoring으로 분류했다.
- **C-13**: `error_manager.c:1544`(1543 아님)의 사본은 사용되지 않는다. 의미 있는 사본은 `:3311`, `:3698`(memcpy, `va_end` 없음)이다. `log_page_buffer.c`의 재사용은 `CUBRID_DEBUG`가 어디서도 정의되지 않아 컴파일되지 않는다.
- **D-7**: `numeric_opfunc.c:45`는 dead branch가 아니라 항상 참인 guard다.
- **realloc 누수**: 1곳에서 4곳으로 늘었다. `master_heartbeat.c:1452`, `:6415`, `parser_support.c:4703`, `name_resolution.c:334/352`.
- **A-9/D-5 신규**: `-fstack-protector-strong`은 `90779d5167`(CBRD-26698)에서 C++에도 적용되었다가 `c51fed13ef`에서 C 전용 debug 플래그로 옮겨지며 C++에서 빠졌다. 의도하지 않은 변경으로 보인다.
- **B-5**: C++20 위험은 서베이에 적은 것보다 불확실하다. 단순 aggregate는 implicit-lifetime으로 남을 수 있고, `LOG_ZIP`은 C++20에서 aggregate가 아니게 된다. 타입별 판정은 ANALYSIS 질문으로 넘겼다.

## 13. JIRA 등록 결과 (2026-12-17)

- Epic: [CBRD-29099](https://jira.cubrid.org/browse/CBRD-29099) `[Epic] .c 소스의 C++ 컴파일에 따른 C/C++ 불일치 정리`
- Sub-task (CBRD-29099 아래): 01 CBRD-29100, 02 CBRD-29101, 03 CBRD-29102, 04 CBRD-29103, 05 CBRD-29104, 06 CBRD-29105, 07 CBRD-29106, 08 CBRD-29107, 09 CBRD-29108, 12 CBRD-29109, 13 CBRD-29110
- 기존 Epic 아래: 10 CBRD-29111 (CBRD-28952, Relates CBRD-29001/CBRD-29099), 11 CBRD-29112 (CBRD-28961, Relates CBRD-29099)
- Relates CBRD-29093: CBRD-29101, CBRD-29103, CBRD-29104
- 이슈 원문: my-cubrid-jira `issues/CBRD-29099..29112-*.md` (main `85e1a93`)
- 헤더 후속 서베이로 추가: 14 CBRD-29138, 15 CBRD-29139 (CBRD-29099 아래), CBRD-29107·CBRD-29093 댓글. 상세는 [headers-survey.md](headers-survey.md)
- 2026-12-17 17:04, 01(CBRD-29100)은 팀 triage에서 독립 Correct Error 이슈로 전환되었다(담당 Joon Min)
