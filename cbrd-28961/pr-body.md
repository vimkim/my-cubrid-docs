https://jira.cubrid.org/browse/CBRD-28961

## Purpose

- Linux 빌드 설정(`CMakeLists.txt` 등)과 `build.sh` 에 남아 있는 불필요한 `-Wno-*` 경고 억제와 미사용 헤더를 제거해 잠재 결함을 조기에 드러내고, 최신 GCC/Clang에서도 `-Werror` 로 깨끗하게 빌드되게 하는 PoC PR입니다.
- AS-IS: `-Wno-unused`, `-Wno-unused-result`, `-Wno-cast-qual`, `-Wno-unknown-pragmas` 와 `build.sh` Clang 억제 4종이 실결함과 최신 컴파일러 경고를 가리고, GCC 16 환경에서는 `3rdparty` 빌드와 신규 경고가 실패합니다.
- TO-BE: 의도적 예외(`-Wno-unused-parameter`, Clang `-Wno-vla-cxx-extension`, 외부/Bison 생성 코드 국소 억제)만 남기고 Wave 1~4 전체 경고를 해소해 CI 전체 통과 가능성을 검증합니다.

## Implementation

- **빌드·CI·헤더 정리**:
  - `CMakeLists.txt`, `build.sh` 에서 `-Wno-cast-qual`, `-Wno-unused-result`, `-Wno-unused`, `-Wno-unused-variable`, `-Wno-unused-but-set-variable`, `-Wno-unused-function` 및 Clang 4종 억제를 제거했습니다.
  - `cs/CMakeLists.txt`, `sa/CMakeLists.txt`, `cubrid/CMakeLists.txt`, `unit_tests/json_builder/CMakeLists.txt` 에서 `${EP_INCLUDES}` 를 `SYSTEM` 으로 지정해 `-Wno-unknown-pragmas` 억제를 제거하고, `lea_heap.c`, `load_grammar.cpp`, `load_lexer.cpp`, `cubrid-cci` 에만 좁은 타겟/소스 억제를 유지했습니다.
  - `3rdparty/CMakeLists.txt` 에서 `libedit` 에 `-std=gnu17`, `libtbb` 에 `-DTBB_STRICT=OFF` 를 지정해 GCC 16 빌드를 열었습니다.
  - 미사용 `src/debugging/strict_warnings_on.hpp`, `strict_warnings_off.hpp` 와 `.github/workflows/check.yml`, `src/AGENTS.md` 의 예외를 제거했습니다.
- **경고·생성 코드·실결함 수정**:
  - `src/` 및 `unit_tests/oos/` 의 고신호 경고(`-Wmaybe-uninitialized`, `-Wstringop-truncation`, `-Wformat-truncation`, `-Watomic-alignment`, GCC 16 `-Wdangling-pointer`/`-Wenum-int-mismatch`/`-Wcalloc-transposed-args` 등), `-Wunused-value`/`label`/`private-field`/`const-variable`/`but-set-global`, `-Wunused-function` (`csql_lexer.l`, `csql_grammar.y` 포함), `-Wunused-variable`/`but-set-variable` 을 정리했습니다.
  - 정리 중 드러난 실제 결함 5건을 수정했습니다 (`src/storage/page_buffer.c` `pgbuf_rv_dealloc_undo_compensate()`, `src/transaction/log_recovery.c` `log_startof_nxrec()`, `src/query/query_executor.c` `qexec_schema_get_type_desc()`, `src/query/query_manager.c` `qmgr_free_list_temp_file()`, `src/broker/cas_network.c` `net_write_header()`).

## Remarks

- 본 Draft PR은 전체 범위의 GitHub Actions CI 검증용 PoC이며, CI 확인 후 연관 단위(실결함 Bugfix 및 Wave 1~4)별 `CBRD-28961` 하위 Sub-task PR로 분할 반영할 예정입니다.

### Test Plan

- RHEL 9 (`GCC 11.5.0`, `Clang 23.1.5`) 및 Fedora 44 (`GCC 16.2.1`, `Clang 22.1.8`) 에서 `RelWithDebInfo` (`-Werror`) / `Debug` 빌드를 모두 경고·오류 0건으로 확인했습니다 (`./build.sh -C clang ... configure` 포함).
- 단위 테스트 빌드에서 `ctest --no-tests=error -R '^test_json_builder$'` 통과를 확인했습니다.
- GitHub Actions `gha-ci` 및 `Check Code` 워크플로 통과 여부를 확인합니다.
