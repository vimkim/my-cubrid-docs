https://jira.cubrid.org/browse/CBRD-28818

## Purpose

- Release 빌드는 경고를 오류로 처리합니다(`-Werror`). 그래서 GCC 11 이상에서 경고가 하나라도 나면 빌드가 멈춥니다.
- AS-IS: `develop`의 Release 빌드가 GCC 11.5와 14.2에서 실패합니다. GCC 8.5에서는 OOS 단위 테스트 3개가 컴파일되지 않습니다.
- TO-BE: GCC 11.5와 14.2에서 단위 테스트를 포함한 Release 빌드가 끝까지 통과합니다(bison 3.0.5 기준). GCC 8.5에서도 해당 테스트가 컴파일됩니다.

## Implementation

경고를 따라가며 찾은 실제 결함을 고쳤습니다.

- `cfg_create_host_list ()`: 유효한 호스트가 없을 때 버퍼 바로 앞 1바이트를 읽지 않습니다.
- `admin_getid_cmd ()`: 최대 4095바이트인 이름을 2048바이트 버퍼에 쓰지 않고 바로 출력합니다.
- `process_pl ()`: 메모리 할당에 실패했는지 확인한 뒤 복사합니다.
- heap 삽입·삭제·갱신: 시간 측정 변수를 `heap_operation_context` 안에 두어, 함수가 끝난 뒤 지역 변수 주소가 남지 않게 합니다.
- `test_extensible_array.cpp`: `new[]`로 잡은 메모리를 `delete []`로 해제합니다.

나머지는 잘못된 경고이거나 컴파일러가 알 수 없는 조건입니다.

- `or_pack_hfid ()`: 값을 쓰는 버퍼를 `const char *`가 아니라 `char *`로 받습니다.
- `strncpy_bufsize`, `strncpy_size`: `strncpy ()` 대신 `memcpy ()`와 `memset ()`을 씁니다. 자르기, 끝의 0, 남는 칸을 0으로 채우는 결과는 같습니다.
- 번들 oneTBB: GCC 13 이상의 잘못된 경고로 멈추지 않도록 `TBB_STRICT`를 껐습니다. CBRD-25839와 같은 문제입니다.
- 그 밖에 변수 초기화, 버퍼 크기, 이름 잘림 확인, `calloc ()` 인자 순서, Catch2 설정을 고쳤습니다.

## Remarks

- 빌드 조건: GCC 11.5 Release 빌드에는 `docs/install_build_requirements.md`가 안내하는 bison 3.0.5가 필요합니다.
- 이 PR에서 고치지 않는 문제: RHEL 9 기본 bison 3.7.4를 쓰면, 생성된 `csql_grammar.c`에서 `-Wmaybe-uninitialized` 오탐이 나서 GCC 11.5 Release 빌드가 멈춥니다. `develop`에서도 똑같이 실패하며, 후속 작업으로 남깁니다. CBRD-29049의 완료 조건(GCC 11.5 `-Werror` 빌드 통과)에 해당하지만, 그 이슈에 bison은 아직 적혀 있지 않습니다.
- 리뷰할 부분: `src/base/porting.h`의 두 매크로는 116곳에서 쓰이므로 가장 주의해서 봐 주세요. 크기만큼 `strncpy ()`를 직접 부르던 곳도 이 매크로로 바꿔, 긴 문자열도 항상 0으로 끝납니다.
- 디스크, 로그, 통신 형식은 바뀌지 않습니다.
- 검증: GCC 11.5와 14.2는 외부 라이브러리까지 새로 빌드했고, GCC 8.5는 관련 오브젝트 321개의 컴파일만 확인했습니다.
- Debug `ctest`는 101개 중 100개가 통과했습니다. 실패한 `test_oos_vacuum_server`는 CBRD-29089에서 다루는 기존 결함이며, Release에서도 실패합니다.
- Release에서는 `test_oos_reference_errors`의 `GrowthFailureDiscardsPartialOutput`도 실패합니다. 수정 전 테스트 코드로도 똑같이 실패합니다.
- 회귀 테스트([run 51294795185](https://github.com/CUBRID/cubrid/actions/runs/51294795185), head `f7e87e51d0`): SQL은 통과했고, shell은 4,022건 중 2건이 실패했습니다. 이 PR은 두 실패와 관련된 세션 분배 코드나 broker 포트를 여는 코드를 바꾸지 않았으므로, PR과 무관한 실패로 추정합니다.
  - `cbrd_28270`: 세션 하나가 다른 worker로 옮겨져 worker별 세션 수가 기대값과 달라졌습니다. CBRD-29295에서 다루는 간헐 실패와 증상이 같습니다.
  - `bug_bts_12003`: broker 포트 55512가 이미 사용 중(`Address already in use`)이라 broker가 뜨지 않았습니다. 다른 연결이 이 포트를 잠시 쓴 것으로 추정하며, 어떤 프로세스가 썼는지는 확인하지 못했습니다.
- HA 회귀 테스트와 Windows 빌드는 아직 확인하지 않았습니다. 새 테스트케이스는 없습니다.
- CBRD-28961의 PoC(#9266)와 고친 곳이 겹칩니다. 이 PR이 먼저 반영되면 PoC를 rebase해야 합니다.

[no-auto-merge]
<!-- no-auto-merge -->
