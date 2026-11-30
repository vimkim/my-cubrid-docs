# CBRD-27791 PR #8848 CI 실패 경고 보고서

> [!WARNING]
> **제한된 경고 보고서 (`mode: warning`, `regression_conclusions_allowed: false`, `comparison_scope: none`)**
> `cubrid-ci collect` 실행 결과 `test_sql`에서 무결성 불일치(`COLLECT_EXIT=4`, `VERIFY_EXIT=3`)가 발생해 관측 상태가 `incomplete`로 판정되었고, `report_mode.py`가 `warning` 모드를 반환했습니다. 따라서 본 문서는 **회귀 단정이나 최종 근본 원인 판정을 내리지 않으며**, 검증된 범위의 관측 사실, 수동/환경 불일치 정황, 미확인 영역 및 후속 조치만 기록합니다.

## 1. 요약 및 결론의 한계

- **핵심 관측**: [PR #8848](https://github.com/CUBRID/cubrid/pull/8848) (`2f355d66ec6a00f7b84163051b5c53d4b815b4b1`)은 실행 시점 기준 `CUBRID/cubrid:develop` 대비 **엔진 베이스(`3d9a7b4ea8`)가 63커밋 뒤처져 있고(`mergeability: CONFLICTING`)**, 반면 테스트케이스 브랜치(`tc/pr-8848`)는 최신 `develop`에서 분기되었습니다.
- **검증된 스위트 결과**: `test_medium`은 `975/975` 전부 통과했으나, `test_shell`(실패 `56`, 에러 `3`)과 `test_sql_by_cci`(실패 `62`)는 다수 실패했고 `test_sql`은 샤드 01 JUnit 누락으로 요약 검증이 실패(`collection_failed`)했습니다.
- **한계**: `observation=incomplete` 및 63커밋 엔진-TC 버전 불일치로 인해 `collect-base`, `cubrid-tcc` 이력 조회, `cubrid-tcr` 기록을 생략했습니다. 검증된 `test_shell`/`test_sql_by_cci` 실패 로그에서 이번 PR 고유 심볼(`oos_read_ahead`, `heap_oos`, `scan_heap_oos`, `scan_manager`)은 관측되지 않았으나, **`develop` 리베이스 후 재실행 전까지는 PR #8848 자체 결함 가능성을 배제할 수 없습니다.**

## 2. 식별자 및 수집 메타데이터

| 항목 | 값 |
| --- | --- |
| PR | [CUBRID/cubrid#8848](https://github.com/CUBRID/cubrid/pull/8848) (`OPEN`, `draft: true`, `mergeability: CONFLICTING`) |
| 제목 | `[CBRD-27791] Add zero-copy OOS read-ahead for serial heap scans` |
| 검증 대상 Engine SHA | `2f355d66ec6a00f7b84163051b5c53d4b815b4b1` (로컬 베이스 `3d9a7b4ea8`, `develop` 대비 63커밋 뒤처짐) |
| Actions Run / Attempt | [`46430814766#1`](https://github.com/CUBRID/cubrid/actions/runs/46430814766) (`/run all`, receipt: [comment-7280192807](https://github.com/CUBRID/cubrid/pull/8848#issuecomment-7280192807)) |
| 수집기 / 종료 코드 | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`, `COLLECT_EXIT=4`, `VERIFY_EXIT=3` |
| 관측 시각 | `2026-11-30T20:00:33.927770365Z` (KST `2026-12-01 05:00:33`) |
| `assessment` (`verify.json`) | `identity: established`, `observation: incomplete`, `manifest: validated`, `requested_summaries: partial`, `result_matches_observation: true`, `requested_suites_reconciled: true`, `baseline: not_assessed` |
| `observation_dir` | `observations/20261130T195925.092686622Z-2513182-0` (커밋 번들 루트 하위) |

## 3. 스위트별 상태 및 게이트 구분

| 스위트 | 수집/검증 상태 | Actions 결과 | 샤드 | 계획/실행 | 통과 | 실패 | 에러 | 스킵 | TC 브랜치 / SHA |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `test_medium` | `completed` / `validated` | `SUCCESS` | 1 | 975 / 975 | 975 | 0 | 0 | 0 | `tc/pr-8848` (`b03ad16584d00bfe22b611efd94b8c8f97b8b339`) |
| `test_shell` | `completed` / `validated` | `FAILURE` | 50 | 3,735 / 3,705 | 3,646 | 56 | 3 | 30 | `tc/pr-8848` (`48610bea03c56a0cf15e59c055093309210b15d4`) |
| `test_sql` | `collection_failed` / `absent` | `FAILURE` | 10 (`retained`) | — | — | — | — | — | 무결성 불일치로 검증 요약 없음 |
| `test_sql_by_cci` | `completed` / `validated` | `FAILURE` | 10 | 17,943 / 17,943 | 17,881 | 62 | 0 | 0 | `tc/pr-8848` (`b03ad16584d00bfe22b611efd94b8c8f97b8b339`) |

- **격리/보조 게이트 별도 표기**:
  - `TC Merge Gate / Check TC PRs` (`FAILURE`): Draft 상태의 TC PR([cubrid-testcases#4587](https://github.com/CUBRID/cubrid-testcases/pull/4587), [cubrid-testcases-private-ex#5287](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5287))이 아직 `develop`에 병합되지 않았을 때 의도대로 머지를 차단하는 격리 게이트이며 회귀 실패와 무관합니다.
  - `continuous-integration/appveyor/pr` (`FAILURE`): 세부 URL 없이 실패로 보고된 별도 Windows/AppVeyor 체크입니다.
  - `gha-ci: build (debug)`, `gha-ci: build (release)`: 모두 `SUCCESS`로 보고되었습니다.

## 4. 수집 원장(Acquisition Ledger) 및 바이너리 예산

- **바이너리 예산 (`binary_budget`)**: `configured_bytes: 536870912` (512 MiB), `consumed_bytes: 0`, `remaining_bytes: 536870912`, `artifacts: []`.
- **샤드 보존 상태**: `test_medium` 1개, `test_shell` 50개, `test_sql` 10개, `test_sql_by_cci` 10개 모두 `state: "retained"`입니다.
- **`test_sql` 수집 실패 진단 (`kind: "integrity"`, `diagnostic: "identity_or_integrity"`)**:
  - 사유: 샤드 `01`의 JUnit 결과(`3538/0/0`, passed/failed/skipped)가 `summary_info`(`3557/0/0`)에서 보고한 PL/CSQL 테스트케이스 **19건**을 누락했습니다.
  - 누락 목록 (19건):
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27500/cases/cbrd_27500.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27556/cases/33_static_sql_group_by_having_alias.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27556/cases/33_static_sql_group_by_having_alias_error.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27556/cases/34_static_sql_index_hint.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27556/cases/35_static_sql_deferred_name_in_derived_table_cte.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27556/cases/36_derived_table_cte_group_by_having_alias.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27584/cases/34_static_sql_text_edit.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27584/cases/35_static_sql_parameters.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27633/cases/01_index_hint_in_subquery_general_and_static_sql.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27633/cases/02_index_hint_in_subquery_of_having_order_by.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27633/cases/03_static_sql_host_var_order_with_derived_table_cte.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27633/cases/04_index_hint_in_subquery_correlated_view_insert.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27633/cases/05_derived_table_order_by_alias_and_union_group_by_alias.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27633/cases/07_index_hint_list_in_subquery_general_and_static_sql.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27634/cases/34_static_sql_into_in_set_operand.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27634/cases/34_static_sql_into_in_set_operand_error.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27742/cases/cbrd_27742.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27742/cases/cbrd_27742_02.sql`
    - `sql/_05_plcsql/_01_testspec/_05_bug_fix/cbrd-27927/cases/cbrd_27927.sql`

## 5. 검증된 스위트 관측 정황 (엔진-TC 버전 괴리)

검증된 `test_shell` 및 `test_sql_by_cci` 번들 전체에서 PR #8848 변경 심볼(`oos_read_ahead`, `heap_oos`, `scan_heap_oos`, `scan_manager`)이 포함된 실패 메시지/스택/차이는 **0건**이었습니다. 반면 최신 `develop` TC와 63커밋 뒤처진 엔진 베이스(`3d9a7b4ea8`) 사이의 불일치 징후가 다수 관측되었습니다.

- **`test_shell` (`cubrid-testcases-private-ex` `48610bea03c56a0cf15e59c055093309210b15d4`)**:
  - `shell/_40_guava/cbrd_26111/cases/cbrd_26111.sh`: 정답지(`sc2_both_-S.answer` 등)가 `3d9a7b4ea8` 이후 `develop`에 반영된 `enable_account_policy`, `oos_trigger_threshold` (`CBRD-28062`, `#8632`) 파라미터 출력을 기대해 diff 실패했습니다. (본 PR이 추가한 `oos_read_ahead_pages`는 hidden 파라미터이므로 출력 차이에 나타나지 않았습니다.)
  - `shell/_06_issues/_26_2h/cbrd_28401/cases/cbrd_28401.sh`: `sm_downcase_name` assertion(`src/object/schema_manager.c:2210`)으로 `csql`/`loaddb` 클라이언트 크래시 발생.
  - `shell/_06_issues/_26_2h/cbrd_28257/cases/cbrd_28257.sh`, `shell/_06_issues/_26_2h/cbrd_24777/cases/cbrd_24777.sh`, `shell/_06_issues/_26_2h/cbrd_28364/cases/cbrd_28364.sh` 등 `develop` 선행 수정사항을 전제로 한 `_26_2h`/`_40_guava` 케이스 다수 포함.
- **`test_sql_by_cci` (`cubrid-testcases` `b03ad16584d00bfe22b611efd94b8c8f97b8b339`)**:
  - OOS/read-ahead 관련 이름을 포함한 2건(`sql/_36_guava/cbrd_26722/cases/cbrd_26722_index_overflow.sql`, `sql/_36_guava/cbrd_28031/cases/cbrd_28031_read_ahead.sql`)도 확인 결과 본 PR의 OOS read-ahead 실패가 아니라, `3d9a7b4ea8` 이후 `develop`에 반영된 `SCAN (bitmap heap lookup: ...)` `show trace` 포맷 변경으로 인한 diff 불일치였습니다.
  - 그 외 `sql/_13_issues/_26_2h/` 및 `sql/_36_guava/` 계열 다수 케이스(`cbrd_27483_*`, `cbrd_28032_*`, `cbrd_282xx`, `cbrd_283xx`, `cbrd_28471` 등)가 포함되어 있습니다.

## 6. 미확인 사항 및 제한점

- **`test_sql` 미검증**: 샤드 01 JUnit 누락으로 `test_sql` 전체 실패 목록과 개수가 검증되지 않았습니다.
- **기준선 및 이력 미수행**: `report_mode.py`의 `warning` 모드(`comparison_scope: none`)와 63커밋 베이스 괴리를 고려해 `collect-base`, `cubrid-tcc`, `cubrid-tcr` 조회/기록은 수행하지 않았습니다.
- **PR 회귀 배제 불가**: `test_medium`(`975/975`)만 완전히 통과했고 `test_sql`이 미검증인 데다 `test_shell`/`test_sql_by_cci` 역시 최신 `develop` 기준 테스트가 아니므로, 리베이스 후 재검증이 필요합니다.

## 7. 우선순위 후속 조치

1. **엔진 브랜치 리베이스 및 충돌 해소**: `CBRD-27791`을 최신 `CUBRID/cubrid:develop` 위로 rebase해 `CONFLICTING` 상태와 `3d9a7b4ea8..develop` 63커밋 격차를 해소하고, 로컬 빌드(`RelWithDebInfo -Werror` / `Debug`) 및 `test_oos_sql_read_ahead`를 재검증한 뒤 push합니다. (현재 OOS 파라미터 변경으로 `CBRD-28062`의 `oos_trigger_threshold`와 인접할 수 있으므로 `src/base/system_parameter.*` 충돌 여부를 함께 확인합니다.)
2. **새 `/run all` 실행**: 리베이스 push 및 `tc/pr-8848` 최신화 후 `/run all`을 다시 실행해 PR #8848 자체 영향 여부를 판정합니다.
3. **`test_sql` 샤드 01 JUnit 불일치 재발 확인**: 다음 `/run all`에서도 `test_sql` PL/CSQL 19건 JUnit 누락(`summary_info` vs `JUnit`)이 재발하는지 확인합니다.
