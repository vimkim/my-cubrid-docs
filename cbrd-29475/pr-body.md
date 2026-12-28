https://jira.cubrid.org/browse/CBRD-29475

## Purpose

- GCC 8 기반 제품 빌드를 유지하면서도 GitHub Actions PR 단계에서 전체 빌드 없이 최신 Clang 진단과 `clang-tidy-diff` 검사를 빠르게 수행하기 위함입니다.
- AS-IS: `.github/workflows/check.yml`의 `cppcheck`는 컴파일 DB 없이 동작하며, 최신 Clang 컴파일러 경고나 `clang-tidy`의 diff 기반 검사는 PR 게이트에 없습니다.
- TO-BE: 전체 바이너리를 빌드하지 않고 `compile_commands.json`과 생성 헤더만 준비한 뒤, PR에서 변경된 C/C++ 파일과 라인만 최신 `clang++ -fsyntax-only` 및 `clang-tidy-diff`로 차단 검사합니다.

## Implementation

- `.github/workflows/clang-check.yml`: `pull_request`(`develop`, `feature/**`) 및 `workflow_dispatch`에서 C/C++ 변경이 없으면 조기 종료하고, `cubrid-cci` 서브모듈과 `actions/cache@v4` 기반 `3rdparty` 헤더, CMake `compile_commands.json`, 파서·렉서·버전 생성 헤더만 준비한 뒤 `.github/scripts/clang_check.py`를 차단 게이트(`--fail-on-warning`)로 실행합니다.
- `.github/scripts/clang_check.py`: GCC CMake 컴파일 옵션을 Clang 호환 플래그로 변환해 변경된 소스 및 변경된 헤더의 대표 TU를 `clang++ -fsyntax-only`로 병렬 검사하고, `clang-tidy-diff.py`로 `git diff -U0` 변경 라인에만 선별된 규칙(`clang-diagnostic-*`, `bugprone-*` 중 노이즈 규칙 제외)을 실행합니다. `src/heaplayers/`는 제외하며 GitHub Annotations 출력을 지원합니다.

## Remarks

- 이 PR 자체는 `.github/` 파일만 변경하므로 PR 트리거에서는 `has_cxx=false`로 조기 종료되며, `workflow_dispatch`로 수동 실행할 수 있습니다.
- 확인된 예외적 오탐은 해당 줄에 `// NOLINT(<check-name>)`를 추가해 억제할 수 있습니다.

### Test Plan

- `.github/workflows/clang-check.yml` YAML 문법 검증 완료 (`ruby -ryaml`).
- 로컬 Clang 23.1.5로 `develop` 최근 10개 커밋(`fb9d2bc10d..418ad73eb6`, C/C++ 47개 파일, 54 TU)을 빌드 없이 검증: CMake configure 8.71s, 생성 헤더 1.39s, `-fsyntax-only` 6.48s (에러 0, 변경 라인 경고 0), `clang-tidy-diff` 13.32s (오탐 0건, exit 0).
- 의도적 경고 커밋에 대한 네거티브 테스트에서 `-fsyntax-only`(1.46s)와 `clang-tidy-diff`(3.09s) 모두 경고를 검출해 `exit 1`로 차단함을 확인했습니다.
