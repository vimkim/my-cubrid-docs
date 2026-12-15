# CUBRID `src/` 정적 분석 도구 서베이 및 파일럿 평가

- **작성일**: 2026-12-15 (`Asia/Seoul`)
- **대상 독자**: CUBRID 엔진 개발자 및 정적 분석 트리아지 담당자
- **기준 저장소 및 커밋**: `CUBRID/CUBRID` `develop` (`dd84074ab8`, 2026-12-10)
- **파일럿 대상 범위**: `src/transaction/` 39개 번역 단위(TU) — `compile_commands.json` 기준 (`SERVER_MODE` 33, `CS_MODE` 3, `SA_MODE` 3)
- **성격 구분**: 본 문서의 파일럿 수치·코드 위치·도구 동작은 `dd84074ab8` 기준 실측 사실이며, Phase 2 채택안과 JIRA 워크플로는 실측을 바탕으로 한 실행 설계다.

---

## 요약 (Principal Finding)

단일 정적 분석 도구만으로는 CUBRID 엔진(`src/`)의 메모리·자원 누수·타입 절단·포맷·로직 결함을 충분히 커버할 수 없다. `src/transaction/` 39개 TU 파일럿 실측에서 **CodeQL(`cubrid-bugs.qls`)**, **Clang Static Analyzer(Clang-SA)**, **Clang-Tidy(`bugprone-*`)**가 서로 **중복 없이 직교(orthogonal)**하는 실제 버그 7건을 검출했다.

1. **CodeQL 2.27.4 (traced DB + `cubrid-bugs.qls` 59개 쿼리)**: 4건 검출 중 4건 모두 실제 버그(정밀도 100%) — `er_set()` 가변인자 개수 인자 누락 3건, 48비트 `LOG_PAGEID`의 32비트 `int` 절단 1건.
2. **Clang Static Analyzer 23.1.5**: `deadcode.DeadStores`(157건)를 제외한 44건의 경로 민감 경고에서 `fopen` 핸들 누수, `consume(tmp)` NULL 역참조, `lockset`/`lockhint` 및 `pk_attr_index` 할당 누수 등 5건의 실제 결함을 포착했다. 반면 CUBRID `memory_wrapper.hpp`의 전역 `operator new[]` 오버라이드로 인해 `unix.MismatchedDeallocator` 오탐 5건이 발생했다.
3. **Clang-Tidy 23.1.5**: `cert-*` 룰을 켜면 1,898건 중 1,828건(96.3%)이 규칙 노이즈였으나, 선별 `bugprone-*` 룰(49건)만 남기면 `realloc` 포인터 덮어쓰기 후 즉시 NULL 역참조하는 실제 결함(`log_applier.c:2942-2943`)과 `realloc` 누수를 정확히 잡아냈다.
4. **Cppcheck 2.22.0**: 컴파일러 매크로(`-D__GNUC__=11` 등)를 별도로 주지 않으면 헤더 `#error` 가드로 전 TU를 조용히 건너뛰며, SARIF 출력 시 `warning`을 `level: "error"`로 매핑하는 역전 현상이 확인되었다. 필터 후 `src/transaction/` 잔여 4건 중 실제 Tier 1/2 버그는 없었다.
5. **GCC 11.5 `-fanalyzer`**: CUBRID가 `.c` 파일도 `g++ -x c++ -std=c++17`로 컴파일하므로, GCC 11의 C++ 미지원으로 39개 TU에서 0건이 출력되었다(보류).

따라서 Phase 2 `src/` 전체 스캔은 **CodeQL + Clang-SA + 선별 Clang-Tidy + 필터링 Cppcheck** 4종 조합을 채택하고, 모든 결과를 SARIF 2.1.0으로 정규화한 뒤 **4단계 트리아지 깔때기**를 거쳐 검증된 결함만 `[Bug][<module>]` Sub-task로 이슈화한다.

---

## 1. 분석 대상 범위와 빌드 모드 커버리지

### 1.1 `src/` 대상 및 제외 기준

`CUBRID/CUBRID` `develop` (`dd84074ab8`) 기준 `src/` 하위에는 24개 서브디렉터리, 총 1,227개 `.c/.cpp/.h/.hpp` 파일이 있다.

- **1차 포함**: `src/` 하위 C/C++ 엔진 소스 570개, 헤더 608개
- **1차 제외**:
  - `src/heaplayers/` (서드파티 할당자; 소스 12개 중 포함되는 영역)
  - `src/win_tools/` (Windows 전용)
  - 자동 생성 parser/lexer 출력물 및 `3rdparty/`

### 1.2 컴파일 DB(`compile_commands.json`) 빌드 모드 편차

CUBRID는 동일 소스를 `SERVER_MODE`, `CS_MODE`, `SA_MODE` 세 모드로 컴파일한다. `dd84074ab8`에서 두 컴파일 DB를 비교한 결과는 다음과 같다.

| 컴파일 DB | `src/` 엔트리 수 | 고유 파일 수 | `SERVER_MODE` | `CS_MODE` | `SA_MODE` | `OTHER` | 비고 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 루트 `.lsp/debug_gcc/.../compile_commands.json` | 577 | 577 | 330 | 16 | 128 | 103 | 파일당 1개 모드(주로 `SERVER_MODE`) |
| `build_preset_debug_gcc/compile_commands.json` | 1,534 | 577 | 338 | 548 | 390 | 258 | 3개 모드 전수 포함 |
| 파일럿 부분집합 (`src/transaction/`) | 39 | 39 | 33 | 3 | 3 | 0 | `build` 기준 전체는 94엔트리(SA 35, CS 26, SERVER 33) |

**시사점**: 1차 스캔은 루트 컴파일 DB(577 엔트리)로 빠르게 전 모듈을 훑고, `#ifdef CS_MODE`·`#ifdef SA_MODE` 전용 경로(`log_applier.c` 등)를 놓치지 않으려면 핵심 모듈에 한해 `build_preset_*/compile_commands.json`의 모드별 엔트리까지 보완 실행할 수 있다. 또한 `cmake --preset` 직후에는 `3rdparty` 헤더(`re2/re2.h`, `tbb` 등)가 아직 내려받지 않은 상태일 수 있으므로 정적 분석 전에 최소 1회 빌드가 완료되어야 한다.

---

## 2. 로컬 5종 도구 파일럿 벤치마크 (`src/transaction/`)

파일럿 환경: Rocky Linux 9.6 x86_64, Xeon Gold 5218R (80 cores), 251 GiB RAM, `src/transaction/` 39개 TU (`SERVER_MODE` 33, `CS_MODE` 3, `SA_MODE` 3).

| 도구 / 버전 | 실행 시간 | TU 성공 | Raw 경고 수 | 필터 후 (`tx` 내) | SARIF 지원 및 특이사항 | 샘플 검증 정밀도 | Phase 2 판정 |
| --- | --- | --- | ---: | ---: | --- | --- | --- |
| **CodeQL `2.27.4`** (`cubrid-bugs.qls`, traced) | DB 5m58s + 분석 44.4s | 39 / 39 | 4 | 4 | 네이티브 SARIF 2.1.0; 기본 대규모 스위트는 전수 트리에서 OOM/크래시 | **4 / 4 (100%)** | **채택 (핵심)** |
| **Clang Static Analyzer `23.1.5`** (`clang++ --analyze`) | 95.76s (16w) | 39 / 39 | 201 | 44 (`DeadStores` 157 제외) | 파일별 네이티브 SARIF; `memory_wrapper.hpp` `new[]`로 `MismatchedDeallocator` 오탐 | 비-DeadStores 샘플 중 5건 실제 결함 | **채택 (핵심)** |
| **Clang-Tidy `23.1.5`** | 15.48s (16w) | 39 / 39 | 1,898 | 49 (`cert-*`, static-init 제외) | 텍스트 출력(CodeChecker/변환기 필요); `cert-*`가 96.3% 노이즈 | `bugprone-*` 샘플에서 3건 `realloc`/역참조 결함 | **채택 (선별 룰)** |
| **Cppcheck `2.22.0`** (`--enable=warning,performance,portability`) | 9.34s (`-j16`) | 39 / 39 | 421 | 20 (전체) / 4 (`tx` 내) | 네이티브 SARIF 지원하나 `warning`→`error` 레벨 역전; `CPPCHECK_DEFINES` 필수 | `tx` 내 0건(나머지는 3rdparty·`base` 헤더) | **조건부 채택** |
| **GCC `11.5.0` `-fanalyzer`** | 16.14s (16w) | 39 / 39 | 0 | 0 | GCC 11은 SARIF 미지원; `-x c++`에서 분석기 사실상 미동작 | 해당 없음 | **보류** |

### 도구별 핵심 관찰

1. **CodeQL (traced vs `--build-mode=none`)**:
   - 기존 `my-cubrid/static-analysis/codeql/` 베이스라인(2026-11-13, `e64a04a79a`, `--build-mode=none` 전체 `src/`)에서는 `cpp-code-scanning`이 3시간 17분 실행 후 OOM, `cpp-security-and-quality`는 transitive closure 크래시로 실패했고, 59개 고신뢰 쿼리만 추린 `cubrid-bugs.qls`가 약 6분(피크 RSS 35.6 GiB)에 완주해 30건 중 19건의 실제 결함을 찾았다.
   - 이번 파일럿에서 실제 컴파일 플래그로 traced DB를 구축하자 39개 TU에서 4건의 `cpp/implicit-bitfield-downcast`가 검출되었고 4건 모두 실제 버그였다. Phase 2에서는 `src/` 전체 `cubrid-bugs.qls`를 1차 실행하되, 가능하면 traced DB(전체 빌드 랩핑)로 정확도를 끌어올린다.
2. **Clang Static Analyzer**:
   - `deadcode.DeadStores`(157건)만 분리하면 44건의 고밀도 경로 분석 경고가 남는다.
   - `clang++ --analyze`로 `compile_commands.json`의 `g++` 명령을 리플레이할 때 `-Wno-unknown-warning-option -Wno-error`와 중복 입력 파일 제거가 필요하다.
   - **CUBRID 특유 오탐**: `src/base/memory_wrapper.hpp`가 `operator new[]`를 인라인 `malloc()` 래퍼로 정의하므로, `new LOG_TDES[n]` + `delete[] area->tdesarea` (`log_tran_table.c:237,356..408`)를 `unix.MismatchedDeallocator`로 오탐한다. `free_and_init()` 매크로 역시 일부 경로에서 `unix.Malloc` UAF 오탐을 유발한다.
3. **Clang-Tidy**:
   - `cert-dcl37-c`, `cert-err33-c`, `cert-dcl03-c`, `cert-int09-c` 4종이 전체 1,898건 중 1,824건(96.1%)을 차지한다. Phase 2에서는 `cert-*`를 일괄 제외하고 `bugprone-*` 선별 룰(`bugprone-suspicious-realloc-usage`, `bugprone-not-null-terminated-result`, `bugprone-suspicious-string-compare`, `bugprone-branch-clone`, `bugprone-unchecked-string-to-number-conversion`, `bugprone-signed-char-misuse` 등)만 사용한다.
4. **Cppcheck 2.22.0**:
   - `--project=compile_commands.json`만 주면 컴파일러 기본 매크로(`__GNUC__`, `__x86_64__`, `__SIZEOF_INT128__` 등)가 비어 헤더 가드에 막혀 0.3초 만에 빈 결과(`402B` SARIF)를 낸다. 반드시 `-D__GNUC__=11 -D__GNUC_MINOR__=5 -D__SIZEOF_INT128__=16 -D__x86_64__=1 -D__LP64__=1 -D__linux__=1 -D__unix__=1`을 전달해야 한다.
   - `tx.xml`(421건 중 `error: 1, warning: 417, performance: 2, portability: 1`)과 달리 `--output-format=sarif`는 `warning`을 SARIF `level: "error"`(`418`)로 잘못 기록한다. 따라서 XML 파싱 또는 ruleId 화이트리스트 정규화가 필요하다.
   - `uninitMemberVarNoCtor`/`uninitMemberVar*`(316건), `dangerousTypeCast`(53건), `assertWithSideEffect`(32건)이 전체의 95.2%를 차지한다.
5. **기존 보완 자산 연계**:
   - `format-attr` (`CBRD-28094`): 로깅 함수에 `__attribute__((format(printf, ...)))`를 부여해 포맷 불일치를 컴파일러로 잡는 기법.
   - `clone-drift`: PMD CPD + 동명 함수 쌍으로 한쪽에만 수정이 빠진 복사본 결함을 찾는 기법.

---

## 3. 소스 검증된 파일럿 샘플 판정표 (`dd84074ab8`)

파일럿에서 검출된 주요 고위험 경고를 `src/transaction/` 및 관련 헤더 소스에서 직접 대조한 결과는 다음과 같다.

| 도구 | 룰 ID | 위치 | 판정 | 근거 요약 |
| --- | --- | --- | --- | --- |
| CodeQL | `cpp/implicit-bitfield-downcast` | `src/transaction/log_manager.c:16362, 16368, 16402` | **Confirmed Bug (Tier 1)** | `er_set(ER_ERROR_SEVERITY, ARG_FILE_LINE, ER_CDC_INVALID_LOG_LSA, LSA_AS_ARGS(lsa))`에서 인자 개수 `2`가 누락되어 64비트 `pageid`가 `int num_args`로 절단되고 가변인자 목록이 어긋남 (`flashback.c:958`은 `2`를 전달). |
| CodeQL | `cpp/implicit-bitfield-downcast` | `src/transaction/log_recovery.c:2741, 2912` | **Confirmed Bug (Tier 1/2)** | `int last_checked_page_id` (32비트)에 48비트 `log_lsa.pageid`를 대입·비교하여 `INT32_MAX` 초과 시 절단. |
| Clang-Tidy | `bugprone-suspicious-realloc-usage` | `src/transaction/log_applier.c:2942-2943` | **Confirmed Bug (Tier 1)** | `act_log->hdr_page = realloc(act_log->hdr_page, ...)` 직후 NULL 검사 없이 `act_log->hdr_page->area`를 역참조(기존 버퍼 누수 + OOM 시 즉시 크래시). |
| Clang-Tidy | `bugprone-suspicious-realloc-usage` | `src/transaction/log_applier.c:3045, 9649` | **Confirmed Bug (Tier 2)** | `realloc` 실패 시 원본 포인터(`la_Info.repl_lists`, `filter->list`) 덮어쓰기로 메모리 누수(`3045`는 `repl_cnt` 선증가 포함). |
| Clang-SA | `unix.Stream` | `src/transaction/log_page_buffer.c:8554-8560` | **Confirmed Bug (Tier 1/2)** | `access(log_Name_bkupinfo, W_OK) != 0` 분기 후 `fopen(..., "r")`이 성공해도 `if (error_code != NO_ERROR \|\| ...)`에서 `fclose()` 없이 `goto error`. |
| Clang-SA | `core.NullDereference` | `src/transaction/log_manager.c:17057-17067` | **Confirmed Bug (Tier 1)** | `cdc_Gl.loginfo_queue->consume(tmp)` 직후 `if (tmp->log_info != NULL)`로 먼저 역참조한 뒤 아래 `if (tmp != NULL)`로 늦게 검사. |
| Clang-SA | `unix.Malloc` | `src/transaction/locator.c:1030, 1702` | **Confirmed Bug (Tier 2)** | `locator_initialize_lockset`/`lockhint` 실패 시 방금 `malloc`한 `lockset`/`lockhint`를 해제하지 않고 `return NULL`. |
| Clang-SA | `unix.Malloc` | `src/transaction/log_manager.c:13901, 13911` | **Confirmed Bug (Tier 2)** | `cdc_find_primary_key`가 할당한 `pk_attr_index`를 `goto exit` 경로(`exit:` 블록)에서 해제하지 않음. |
| Clang-SA | `unix.MismatchedDeallocator` | `src/transaction/log_tran_table.c:356, 371, 381, 391, 408` | **False Positive** | `new LOG_TDES[n]` + `delete[]` 쌍이지만 `memory_wrapper.hpp`의 인라인 `operator new[]` 내부 `malloc`을 추적해 오탐. |
| Clang-SA | `core.UndefinedBinaryOperatorResult` | `src/transaction/mvcc_active_tran.cpp:219` | **False Positive** | `highest_completed_bit_area >= m_bit_area` 조건이 성립하면 루프 내 `break`로 `highest_bit_position`이 반드시 초기화되나 경로 상관관계 미추론. |
| Cppcheck | `identicalInnerCondition` | `src/transaction/mvcc_table.cpp:764` | **False Positive** | `m_ov_lock_count`가 atomic 변수이며 `std::lock_guard` 획득 전후로 재검사하는 double-checked locking 패턴. |
| Cppcheck | `error: memsetClass` | `src/base/object_representation_sr.h:138` | **Low-priority UB note** | `memset(this, 0, offsetof(OR_ATTRIBUTE, auto_increment))`는 `std::atomic`을 직접 덮어쓰진 않으나, non-standard-layout에 대한 `offsetof` 사용 주의 대상. |
| Clang-Tidy | `bugprone-assert-side-effect` | `src/transaction/log_recovery_redo_parallel.cpp:852` | **False Positive** | `assert` 내부 검증용 즉시 실행 람다(`[this]() { ... assert(...); return true; }()`)로 실제 상태 변경 없음. |

---

## 4. 미설치 후보 도구 데스크 서베이

| 도구 | 환경/설치 가용성 | 강점 | 제약 및 CUBRID 적합성 | Phase 2 판정 |
| --- | --- | --- | --- | --- |
| **CodeChecker `6.29.3`** | PyPI (`uv`/`pip`) 설치 가능 | Clang-SA + Clang-Tidy + Cppcheck 통합 실행, 위치 기반 중복 제거, Baseline Diff, SARIF/HTML 통합 | 서버/CLI 도입 비용이 작아 Phase 2 결과 취합·재스캔 관리에 유용 | **Phase 2b 보조 오케스트레이터 권장** |
| **Semgrep `1.189.0`** | Homebrew (`semgrep`) / PyPI 설치 가능 | 빠른 AST 패턴 매칭(YAML 룰), 네이티브 SARIF | 경로 민감 데이터플로우보다 CUBRID 고유 불변식(`er_set` 인자 개수 누락, `pgbuf_fix`/`pgbuf_unfix` 비대칭, `realloc` 대입 패턴) 전수 검색에 최적 | **Phase 2b 커스텀 룰 채택 권장** |
| **Meta Infer** | Homebrew 공식 포뮬러 없음 (직접 빌드/바이너리 필요) | C/C++ interprocedural null/leak/동시성(RacerD) | Rocky Linux 9.6 + 대형 CMake/C++17 레거시 매크로 캡처 비용이 높고 Clang-SA/CodeQL과 영역이 겹침 | **보류** |
| **Coverity Scan / PVS-Studio** | 외부 업로드 또는 상용 라이선스 필요 | 대규모 C/C++ 레거시 깊은 경로 분석 | Coverity Scan은 외부 클라우드 소스/빌드 업로드 정책 및 주기 제한, PVS-Studio는 라이선스 요건으로 사내/로컬 표준 파이프라인에 부적합 | **보류 (참고용)** |

---

## 5. Phase 2 실행 절차 및 4단계 트리아지 파이프라인

### 5.1 재현 가능한 공식 실행 커맨드 (Phase 2)

1. **사전 빌드 및 컴파일 DB 준비** (분석 전용 워크트리에서 1회 빌드):
   ```sh
   cmake --preset debug_gcc
   cmake --build --preset debug_gcc
   ```
2. **CodeQL `src/` 스캔** (`cubrid-bugs.qls` 59개 쿼리, `src/` 전용 DB):
   ```sh
   codeql database create "$OUT/codeql-db" --language=cpp --build-mode=none \
     --source-root="$CUBRID_ROOT/src" --threads=40
   codeql database analyze "$OUT/codeql-db" cubrid-bugs.qls \
     --format=sarif-latest --output="$OUT/codeql.sarif" --threads=40 --ram=64000 --timeout=300
   ```
   *(가능한 경우 `cmake --build` 전체 빌드를 `--command=`로 감싼 traced DB와 비교한다.)*
3. **Clang Static Analyzer `src/` 스캔** (`compile_commands.json` 엔트리 리플레이):
   - 각 TU에 대해 `clang++ --analyze -Xanalyzer -analyzer-output=sarif -Wno-unknown-warning-option -Wno-error ... -o "$OUT/clang-sa/<tu>.sarif"` 실행
   - 1차 트리아지에서 `deadcode.DeadStores`와 `memory_wrapper.hpp` 유래 `unix.MismatchedDeallocator`를 분리
4. **Clang-Tidy `src/` 선별 스캔**:
   ```sh
   clang-tidy -p "$BUILD_DIR" \
     -checks='-*,bugprone-*,-bugprone-signed-bitwise,-bugprone-narrowing-conversions,-bugprone-implicit-widening-of-multiplication-result,-bugprone-easily-swappable-parameters,-bugprone-macro-parentheses,-bugprone-reserved-identifier,-bugprone-multi-level-implicit-pointer-conversion,-bugprone-assignment-in-if-condition,-bugprone-throwing-static-initialization' \
     --extra-arg=-Wno-unknown-warning-option --extra-arg=-Wno-error <file>
   ```
5. **Cppcheck `src/` 필터 스캔**:
   ```sh
   cppcheck --project="$COMPILE_DB" \
     -D__GNUC__=11 -D__GNUC_MINOR__=5 -D__SIZEOF_INT128__=16 \
     -D__x86_64__=1 -D__LP64__=1 -D__linux__=1 -D__unix__=1 \
     --enable=warning,performance,portability --inline-suppr \
     --suppressions-list=.github/workflows/cppcheck-spr-list \
     -i src/heaplayers -i src/win_tools -j16 --xml --xml-version=2 2> "$OUT/cppcheck.xml"
   ```

### 5.2 4단계 트리아지 및 JIRA 이슈화 규약

1. **자동 노이즈 컷**: `src/heaplayers/`, `src/win_tools/`, `3rdparty/`, 고노이즈 룰(`uninitMemberVar*`, `deadcode.DeadStores`, `cert-*`, `memory_wrapper.hpp` `MismatchedDeallocator`) 분리.
2. **SARIF 정규화 및 Cross-tool 통합**: `(normalized_path, startLine, defect_class)` 기준으로 병합하고, 여러 도구가 동시에 지적한 항목에 우선순위를 가산한다.
3. **소스 컨텍스트 검증**: 호출 경로, `assert`, 매크로 확장, 락/원자 변수 여부를 소스에서 직접 확인해 `Confirmed Bug / Suspicious / False Positive`로 판정한다.
4. **직속 `Sub-task` 이슈화**:
   - 독립 `[EPIC] CUBRID Static Analysis` 아래 모든 조사·스캔·결함을 1단계 직속 `Sub-task`로 연결한다.
   - **Tier 1** (크래시·UAF·OOB·NULL 역참조·자원 누수·가변인자 손상 등): 1 결함 = 1 `[Bug][<module>]` Sub-task (`Affects Version/s` 포함)
   - **Tier 2** (`realloc` 패턴 누락·포맷 불일치 등): 모듈·패턴 단위로 묶어 `[Bug][<module>]` Sub-task 등록
   - **Tier 3**: 스타일·저신뢰 경고는 JIRA 이슈로 등록하지 않는다.
