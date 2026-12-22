https://jira.cubrid.org/browse/CBRD-28850

## Purpose

- 함께 빌드하는 외부 라이브러리(3rdparty) 8개가 엔진 컴파일을 막지 않게 하여 Linux 클린 빌드 시간을 줄입니다.
- AS-IS: 엔진 오브젝트가 라이브러리 8개가 모두 끝날 때까지 컴파일을 시작하지 못합니다. 그동안 CUBRID가 쓰지 않는 파일까지 만들고, 여러 라이브러리를 `-j` 없는 `make`로 빌드합니다.
- TO-BE: 엔진 오브젝트는 필요한 헤더만 기다립니다. 3rdparty는 CUBRID가 쓰는 파일만 병렬로 빌드합니다.

## Implementation

- `3rdparty/CMakeLists.txt`
  - `EP_TARGETS`와 `TBB_TARGETS`가 라이브러리 전체 대신 헤더가 준비되는 단계를 가리킵니다. 링크는 필요한 `.a` 파일을 기다립니다.
  - expat, libedit, OpenSSL의 공개 헤더는 `<빌드 디렉터리>/3rdparty/headers`에 복사합니다. 기존 `3rdparty/include`에는 예전 빌드가 설치한 헤더가 남아 있어 새 소스보다 먼저 잡힐 수 있습니다.
  - 쓰지 않는 도구, 예제, 공유 라이브러리를 빌드에서 뺐습니다. 버전과 최적화 수준은 그대로입니다.
- `broker/CMakeLists.txt`: unixODBC 전체는 ODBC를 쓰는 gateway 타깃 2개만 기다립니다.
- `build.sh`: `-g make`를 없앴습니다. 3rdparty 빌드에 Ninja가 필요하므로, 디렉터리를 지우기 전에 오류로 멈춥니다.
- `cmake/check_3rdparty_order_deps.py`: 빌드가 끝난 뒤 의존 관계를 검사합니다. 헤더를 기다리지 않는 오브젝트, 라이브러리 전체를 기다리는 오브젝트, 검사하지 못한 오브젝트가 있으면 실패합니다. `ctest`에 등록했고(`UNIT_TEST_3RDPARTY_ORDER_DEPS`), 지킬 규칙은 `3rdparty/README.md`에 적었습니다.

## Remarks

- 엔진 소스는 바꾸지 않았습니다. SQL/shell TC 변경도 없습니다.
- PoC로 측정한 단축률은 24코어 PC에서 ccache가 적중하면 46~52%, ccache가 없으면 10~20%입니다(조건마다 3회). CI 러너에서는 아직 측정하지 않았습니다.
- 헤더 의존을 빠뜨리면 증분 빌드는 통과하고 클린 빌드만 가끔 실패합니다. CI는 `ctest`를 실행하지 않으므로, 지금은 이 검사를 로컬에서 돌려야 합니다. Python 3.7 이상이 필요합니다.
- Windows 분기는 기존 타깃 이름을 유지하도록 했지만 빌드로 확인하지는 못했습니다.

### Test Plan

- GCC 8.5 release: `build.sh -m release -z tarball,shell,cci`로 빌드, 설치, 패키징까지 성공했습니다. 의존 검사는 오브젝트 1,596개에서 위반이 없습니다.
- GCC 8.5 debug, `UNIT_TESTS=ON`: 빌드가 성공했고, 의존 검사는 오브젝트 1,736개에서 위반이 없습니다. 새 `ctest` 2개도 통과했습니다.
- GCC 11.5 debug: 같은 검사를 변경 전 빌드에 실행하면 라이브러리 전체를 기다리는 관계 273건을 찾아 실패하고, 변경 후에는 0건입니다.
- 변경 전후 비교(debug): 설치 파일 378개의 목록과 권한, ELF 파일 136개가 요구하는 공유 라이브러리, 3rdparty 정적 라이브러리 7개의 심볼이 같습니다.
- 변경 전 빌드 디렉터리에서 이어서 빌드해도 성공하고, 예전 oneTBB 헤더를 읽는 오브젝트가 없습니다.
- GCC 11.5 debug, OOS 단위 시험 포함 `ctest`: 103개 중 102개가 통과했습니다. 실패한 `test_oos_vacuum_server`는 `develop`에 이미 있는 문제입니다([CBRD-29089](https://jira.cubrid.org/browse/CBRD-29089)).
