https://jira.cubrid.org/browse/CBRD-28064

## Purpose

**AS-IS:**
- `heap_attrinfo_read_dbvalues()`에서 OOS(Out-of-Row Overflow Storage) 컬럼을 읽을 때 매 행(row), 매 값마다 `RECDES` payload 버퍼를 새로 할당·해제하고 `DB_VALUE` 디코드 과정에서 2차 `memmove` 복사와 `pr_clear_value()` 호출이 반복됩니다.
- 다중 OOS 속성 grouped read(`heap_oos_read_grouped_payloads`, `oos_read_many`)가 매 호출마다 `std::vector` 힙 할당과 variable offset table 재조회를 수행하며, 단일 속성 스캔 경로에도 OOS grouped read용 스택/분기 비용이 유입되었습니다.

**TO-BE:**
- `HEAP_ATTRVALUE`가 스캔 수명 동안 재사용 가능한 `oos_buf`를 보유하고, scalar/grouped OOS read 모두 `copy_raw = false`로 `DB_VALUE`를 직접 디코드해 행당 동적 메모리 할당·2차 복사·불필요한 `pr_clear_value()`를 제거합니다.
- grouped OOS decoder 및 `oos_read_many()`의 일반적인 소규모 배치 경로(`<= 16` 속성 / `<= 8` 요청)를 스택 기반으로 처리하고 단일 pass offset table 파싱 및 non-OOS 조기 분기 분리를 적용해 10만 행 기준 OOS 다중 컬럼 스캔(`q5`) CPU instruction을 **-3.356%**(warm) / **-3.329%**(restart-only) 절감하고 일반 `q1`~`q4` 성능도 함께 개선합니다. (남은 `disk_is_page_sector_reserved_with_debug_crash` 비용은 `CBRD-28187`에서 별도로 다룹니다.)

## Implementation

1. **`HEAP_ATTRVALUE` 단위 OOS 버퍼 재사용 및 zero-copy 디코드**
   - [`src/query/heap_attrinfo.h`](src/query/heap_attrinfo.h), [`src/storage/heap_file.h`](src/storage/heap_file.h), [`src/storage/heap_file.c`](src/storage/heap_file.c): `HEAP_ATTRVALUE`에 `oos_buf`/`oos_buf_cap`을 추가해 `heap_attrinfo_start*`에서 초기화하고 `heap_attrinfo_end`에서 해제합니다.
   - `heap_attrvalue_ensure_oos_buf()`로 버퍼 용량이 부족할 때만 재할당해 `heap_attrvalue_read_oos()`와 grouped OOS read가 동일 버퍼를 재사용하며 `copy_raw = false`로 디코드합니다.
   - `heap_attr_readval_varbit()` 인라인/직접 디코드 커널과 `heap_attrvalue_can_skip_clear()`를 추가해 read-only primitive 슬롯 재사용 시 2차 복사와 `pr_clear_value()`를 생략합니다.

2. **Grouped OOS read 스택 fast path 및 단일 pass offset 디코딩**
   - [`src/storage/heap_oos.hpp`](src/storage/heap_oos.hpp), [`src/storage/heap_oos.cpp`](src/storage/heap_oos.cpp), [`src/storage/heap_oos_value_ref.hpp`](src/storage/heap_oos_value_ref.hpp): 임시 `std::vector<RECDES>`와 `heap_oos_free_grouped_payloads()`를 제거하고 `heap_oos_grouped_decoder`가 단일 offset-table pass로 각 `HEAP_ATTRVALUE::oos_buf`에 직접 적재합니다(`<= 16` OOS 속성은 스택 배열, 초과는 `read_large` fallback).
   - [`src/storage/oos_file.cpp`](src/storage/oos_file.cpp): `oos_read_many_impl` 템플릿으로 `<= 8` 요청 경로는 스택 bitmask/continuation 배열을 사용하고 초과 요청은 `oos_read_many_large`로 분리했습니다.

3. **단일 속성/비-OOS 스캔 핫패스 정리 및 단위 테스트 추가**
   - [`src/storage/heap_file.c`](src/storage/heap_file.c): `heap_attrinfo_read_dbvalues_with_oos_prefetch()`에서 `num_values < 2`를 먼저 판정하고 grouped OOS dispatch(`heap_attrinfo_read_dbvalues_oos_grouped`, >32 속성은 `..._large`)를 out-of-line으로 분리했습니다.
   - [`unit_tests/oos/sql/test_oos_sql_crud.cpp`](unit_tests/oos/sql/test_oos_sql_crud.cpp): >16 OOS / >32 속성 grouped read, `BIT VARYING`/`VARCHAR`/`CHAR`/`SEQUENCE`/`JSON` 크기·NULL·인라인/아웃라인 전환 재사용, OOS read 실패 후 버퍼 정리 테스트를 추가했습니다.

## Remarks

- Release(`RelWithDebInfo`, 100,000행) 기준 `warm/overflow/q5` `-3.356%`(`24.82B` → `23.99B` `instructions:u`), `restart-only/overflow/q5` `-3.329%`(`24.85B` → `24.02B`), `warm/heap/q5` `-3.297%` 감소 및 `q1`~`q4` 전 구간 개선(`-4.380%` ~ `-1.732%`)을 확인했습니다.
- Debug OOS 단위 테스트 `73/73` 통과(`test_oos_sql_crud` 신규 3건 포함 `18/18` 통과; `origin/develop`의 `9506a1b8e2` 변경으로 미컴파일 상태인 `test_oos_vacuum_server`/`test_oos_real_vacuum_server` 2개 타깃 제외) 및 수정 파일 재검증 `5/5` 통과를 확인했습니다.
- [성능 측정 및 프로파일 상세 리포트](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28064/perf-report.md)
