https://jira.cubrid.org/browse/CBRD-28869

## Purpose

- shell TC `_enhance_csql03`의 4번 검사가 간헐적으로 NOK가 되는 문제를 고칩니다.
- AS-IS: 다른 csql을 백그라운드로 띄운 직후 `;k 2`를 실행합니다. 그 csql이 아직 로그인 중이면 2번은 서버가 비밀번호 확인용으로 잠깐 빌린 트랜잭션 인덱스일 수 있습니다. 서버는 이 인덱스의 종료를 거부합니다. 이어서 로그인을 마친 csql이 2번을 받으면 `2(`가 세 번 출력되어 NOK가 됩니다.
- TO-BE: 로그인이 끝난 csql을 PID로 찾아 종료하고, 마지막 목록에서 사라졌는지 확인합니다.

## Implementation

- `a.sh`의 `sleep`은 로그인 뒤에만 실행되므로, 이 프로세스가 뜰 때까지 `wait_until`로 기다립니다.
- `;k` 목록에서 그 csql의 PID가 있는 행의 인덱스를 얻어 `;k <인덱스>`를 실행합니다.
- 줄 수 대신 "어느 목록에 그 PID가 있는가"로 판정합니다. 종료하지 않았거나 없는 인덱스를 종료하면 NOK입니다.
- `pkill sleep` 대신 이 TC가 띄운 프로세스만 종료합니다.
- 3번과 5번 검사는 실패할 때 `output.log`를 남깁니다. 판정은 그대로입니다.

## Remarks

- 결과: release OK 7/7, debug OK 7/7
- 4번 검사만 반복: 64회 모두 OK. 일부러 종료하지 않거나 없는 인덱스를 종료한 52회는 모두 NOK
- 디버거로 로그인을 3초 멈춘 상태에서도 4번 검사는 OK입니다.
- CI: 같은 TC 내용을 [CUBRID/cubrid#9422](https://github.com/CUBRID/cubrid/pull/9422)의 `gha-ci`에서 돌렸습니다([실행 51097118923](https://github.com/CUBRID/cubrid/actions/runs/51097118923)). `_enhance_csql03`은 통과했지만, `test_shell` job은 다른 TC 2건(`cbrd_27594`, `cbrd_29127`) 때문에 실패했습니다. 두 TC는 [같은 기준 커밋의 develop 실행](https://github.com/CUBRID/cubrid/actions/runs/51095204274)에서도 실패합니다.
- 과거 CI 실패의 `output4.log`가 남아 있지 않아, CI에서도 같은 원인이었다는 것은 로컬 재현과 소요 시간으로 추론한 것입니다.
- 빌린 인덱스가 목록에 빈 행으로 나오는 문제는 [CBRD-29236](https://jira.cubrid.org/browse/CBRD-29236)에서 다룹니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
