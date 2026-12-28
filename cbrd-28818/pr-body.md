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
- `ux_internal_lob_read ()`: `develop`의 #9308에서 들어온 코드가 GCC 14.2 Release 빌드를 멈춥니다. GCC가 locator 배열 두 개를 초기화되지 않았다고 잘못 판단하므로, `malloc ()` 대신 0으로 채우는 `calloc ()`으로 할당합니다. 값은 원래처럼 읽기 전에 모두 채워지므로 동작은 같습니다.
- 그 밖에 변수 초기화, 버퍼 크기, 이름 잘림 확인, `calloc ()` 인자 순서, Catch2 설정을 고쳤습니다.

## Remarks

- 빌드 조건: GCC 11.5 Release 빌드에는 `docs/install_build_requirements.md`가 안내하는 bison 3.0.5가 필요합니다.
- 이 PR에서 고치지 않는 문제: RHEL 9 기본 bison 3.7.4를 쓰면, 생성된 `csql_grammar.c`에서 `-Wmaybe-uninitialized` 오탐이 나서 GCC 11.5 Release 빌드가 멈춥니다. `develop`에서도 똑같이 실패하며, 후속 작업으로 남깁니다. CBRD-29049의 완료 조건(GCC 11.5 `-Werror` 빌드 통과)에 해당하지만, 그 이슈에 bison은 아직 적혀 있지 않습니다.
- 리뷰할 부분: `src/base/porting.h`의 두 매크로는 120곳이 넘는 데서 쓰이므로 가장 주의해서 봐 주세요. 크기만큼 `strncpy ()`를 직접 부르던 곳도 이 매크로로 바꿔, 긴 문자열도 항상 0으로 끝납니다.
- 디스크, 로그, 통신 형식은 바뀌지 않습니다.
- 검증(head `d246195406`): GCC 11.5와 14.2 Release 빌드가 단위 테스트까지 오류와 GCC 경고 없이 통과했고, 두 빌드에서 `test_eval_prop`도 통과했습니다. 외부 라이브러리까지 새로 빌드한 뒤, 마지막 커밋(`calloc ()` 수정)은 이어서 빌드했습니다.
- 회귀 테스트([run 52229560987](https://github.com/CUBRID/cubrid/actions/runs/52229560987), 같은 head를 `develop` `418ad73eb6`과 병합해 테스트): shell, SQL, medium, SQL(CCI)이 모두 통과했습니다. shell은 4,075건 중 4,045건이 통과했고 30건은 건너뛰었습니다. 이전 run에서 실패한 `_06_partition_extend`도 테스트 수정(CUBRIDQA-1821) 뒤 통과했습니다.
- 같은 head의 GCC 8.5 Release 빌드(bison 3.0.4)도 단위 테스트까지 경고 없이 통과했습니다.
- `ctest`(142개): Debug(GCC 11.5)는 141개 통과, 1개 실패이고, Release(GCC 14.2)는 137개 통과, 3개 건너뜀, 2개 실패입니다. Debug에서 통과한 5개는 처음에 시간 제한을 넘겨 다시 실행했습니다.
  - `test_oos_vacuum_server`(Debug, Release): CBRD-29089의 기존 결함이며, 이 head 이후 `develop`에 #9389로 수정이 들어갔습니다.
  - `test_oos_reference_errors`의 `GrowthFailureDiscardsPartialOutput`(Release): 수정 전 테스트 코드로도 똑같이 실패합니다.
- HA 회귀 테스트와 Windows 빌드는 아직 확인하지 않았습니다. 새 테스트케이스는 없습니다.
- CBRD-28961의 PoC(#9266)와 고친 곳이 겹칩니다. 이 PR이 먼저 반영되면 PoC를 rebase해야 합니다.

[no-auto-merge]
<!-- no-auto-merge -->
