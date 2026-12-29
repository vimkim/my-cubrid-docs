https://jira.cubrid.org/browse/CBRD-28818

## Purpose

- Release 빌드는 경고를 오류로 처리합니다(`-Werror`). #9436에서 GCC 8, 11, 14의 빌드 실패를 고쳤지만, 그 PR의 CI가 끝난 뒤 #7566(CBRD-26072)에서 새 경고가 하나 들어왔습니다.
- AS-IS: GCC 14.2 Release 빌드가 `src/sp/pl_executor.cpp`에서 `-Wpessimizing-move` 오류로 멈춥니다.
- TO-BE: GCC 14.2 Release 빌드가 단위 테스트까지 통과합니다.

## Implementation

- `executor::callback_change_exec_rights ()`: `std::move (pack_data_block (error))`에서 `std::move`를 뺐습니다.
- `pack_data_block ()`이 돌려주는 값은 이미 임시 객체라 `std::move`가 필요 없습니다. 오히려 컴파일러가 이동 자체를 생략하지 못하게 막습니다. 같은 파일의 다른 호출은 모두 `std::move` 없이 씁니다.

## Remarks

- 동작은 바뀌지 않습니다.
- 검증: 이 PR의 소스로 GCC 11.5와 14.2 Release 빌드(bison 3.0.5)가 단위 테스트까지 오류와 GCC 경고 없이 통과했습니다. 두 빌드에서 `test_json_builder`와 `test_eval_prop`도 통과했습니다.
- CI([run 52461343481](https://github.com/CUBRID/cubrid/actions/runs/52461343481)): 빌드와 medium 975개, SQL 18,426개, SQL(CCI) 18,426개가 모두 통과했습니다. shell은 실행한 4,119개 중 `cbrd_28634.sh` 1개만 실패했습니다.
- 이 실패는 이 PR과 관계가 없다고 봅니다. 이 PR이 없는 `develop`([run 52325377805](https://github.com/CUBRID/cubrid/actions/runs/52325377805))에서도 같은 판정이 실패했습니다. 실패한 테스트만 같은 커밋에서 다시 실행한 [run 52492288419](https://github.com/CUBRID/cubrid/actions/runs/52492288419)는 통과했습니다.
- 새 테스트케이스는 없습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
