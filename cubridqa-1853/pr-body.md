https://jira.cubrid.org/browse/CUBRIDQA-1853

## Purpose

- `41_loaddb_compat_pkg_routine_name.sh`가 CI에서 간헐적으로 NOK가 되는 문제를 고칩니다. 엔진 결함이 아니라 TC 결함입니다.
- AS-IS: loaddb가 종료하면서 이미 닫힌 소켓에 쓰면 SIGPIPE(끊어진 연결에 쓸 때 오는 시그널)를 받습니다. 클라이언트 라이브러리가 처리하는 시그널이지만, gdb는 기본값으로 여기서 멈춥니다. TC는 gdb 출력의 `signal SIG`를 보고 판정 29(`[CS] case 3: got a signal`)를 NOK로 만듭니다.
- TO-BE: gdb가 SIGPIPE에서 멈추지 않고 loaddb에 넘깁니다. crash 시그널에서는 전처럼 멈춥니다.

## Implementation

- case 3과 case 8의 gdb 스크립트에 `handle SIGPIPE nostop noprint pass`를 한 줄씩 추가하고, 이유를 주석으로 적었습니다.
- 판정 42개는 그대로입니다.
- case 8은 `signal SIG`를 판정하지 않아 이 증상으로 실패하지는 않지만, 같은 방식으로 loaddb를 실행하므로 함께 바꿨습니다.

## Remarks

### Test Plan

- debug 빌드(CUBRID/cubrid#9423의 `fa58d2d`), 로컬 격리 환경:
  - 수정 전 TC 1회: OK 41, NOK 1. CI와 같이 판정 29만 실패했습니다.
  - 수정한 TC 4회: 매번 OK 42/42
- 원인 확인용 별도 스크립트로 loaddb를 반복 실행했습니다. 연결 종료 요청을 1초 늦추면 기존 설정은 5회 중 5회 SIGPIPE에서 멈췄고, 새 설정은 5회 중 0회였습니다. 지연이 없을 때는 각각 8회 중 6회와 0회였습니다.

### 검증하지 못한 부분

- release 빌드에서는 실행하지 않았습니다. 이 TC에 필요한 패키지 기능이 들어간 release 빌드가 로컬에 없었습니다.
- CI(`gha-ci`)에서는 실행하지 않았습니다.
- crash가 나는 엔진으로 case 3을 돌려 보지는 않았습니다. SIGSEGV와 SIGABRT에서 gdb가 계속 멈추는 것은 작은 C 프로그램으로만 확인했습니다.

### 범위 밖

- `15_compile_id_missing.sh`에도 같은 결함이 있습니다. [CUBRIDQA-1852](https://jira.cubrid.org/browse/CUBRIDQA-1852)에서 따로 다루므로 이 PR에서는 바꾸지 않았습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
