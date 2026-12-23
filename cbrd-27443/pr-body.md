https://jira.cubrid.org/browse/CBRD-27443

## Purpose

`cubrid server start testdb | cat`에서 시작 명령이 끝나도 출력 수집이 끝나지 않는 문제를 해결합니다.

- AS-IS: 백그라운드 서비스가 호출자의 출력 파이프와 잠금 파일을 물려받아 계속 보유합니다.
- TO-BE: 시작 진단을 전달한 뒤 호출자의 연결을 해제하고, 이후 출력은 전용 로그에 기록합니다.

## Implementation

- `background_process`가 자식에게 필요한 표준 입출력만 전달하고 나머지 FD(열린 파일·연결 번호)를 정리하며, 콘솔 로그 경로를 control 파이프로 전달합니다.
- `cub_console`이 출력을 수집해 로그마다 최대 1 MiB 활성 파일 1개와 0600 보관 파일 3개를 유지하고, `reuse` 채널의 중복 초기화 생략 및 5초 상한 `flock` 백오프를 적용합니다.
- master·서버·PL(저장 프로시저 실행)·HA(고가용성)·broker의 시작·재시작에 적용하고, `server_monitor`의 동기 `execv` 실패 및 HA `hb_resource_job_proc_start`의 동기 기동 실패(`pid < 0`)도 재시도 한도와 마스터 강등 정책에 포함합니다.
- broker는 최대 세 출력 목적지를 공유해 시작 FD 비례 증가를 막고, 샤드 CAS 초기 상태 초기화·음수 PID(`-1`) 정규화 및 `pid > 0` 가드·호출자 파이프 조기 종료(`SIGPIPE`/`SIGXFSZ`) 보호(`write_stream`/`broker_process_perror`)를 추가합니다.
- `admin_add_cmd`와 `admin_restart_cmd`에서 `group.finish(0)` 실패 시 슬롯 상태(`SERVICE_OFF`)·PID·카운트·`SHM_MUTEX_ADMIN`·SHM(공유 메모리)을 안전하게 롤백합니다.

## Remarks

- 검증 상태: 엔진 `49ab681296`, 테스트 `CUBRID/cubrid-testcases-private-ex#4306`(`tc/pr-8094` `f900c494c3`), Linux debug 빌드·설치 및 `-O2 -DNDEBUG -Wall -Wextra` 구문 검사 통과.
- 재현 검증: broker 음수 PID 정규화, 호출자 파이프 조기 종료 롤백(잔여 프로세스·SHM 누수 없음), `flock` 경합 대기 및 5초 상한 타임아웃, `admin_add_cmd` 실패 롤백, HA 동기 기동 실패 시 재시도 한도 초과·복구, `cbrd_27443` 쉘 테스트(`logging.sh`, `broker.sh`, `ha.sh`) 통과.
- 기존 제한 사항 유지: Windows·비 Linux·외부 gateway는 미검증이며, `UNIT_TESTS=OFF`이고 저장 장애 중 출력은 유실될 수 있습니다. 전체 QA·외부 CI 완료를 주장하지 않습니다.
- 자세한 설명(초기 `0809a48` 아키텍처 기준): https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27443/CBRD-27443-background-fd-lifecycle_0809a48_codex.md
