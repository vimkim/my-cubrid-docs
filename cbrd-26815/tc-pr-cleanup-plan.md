# CBRD-26815 draft TC PR 정리 계획

CBRD-28817(guava OOS TC 공백 보강)에서 QA가 CBRD-26815를 "5. TC PR 머지 대기"로 분류했다. 확인해 보니 머지할 TC가 없다. 이 문서는 정리 작업과 그 근거를 기록한다. 확인 시각은 2026-12-11 (KST)이다.

## 확인한 사실

| PR | 상태 | 브랜치 | develop 대비 | 바뀐 파일 |
|---|---|---|---|---|
| [cubrid-testcases#2779](https://github.com/CUBRID/cubrid-testcases/pull/2779) | open, draft, 봇 생성 | `tc/pr-7193` | 앞 1(봇 초기화 커밋), 뒤 699 | 0 |
| [cubrid-testcases#2785](https://github.com/CUBRID/cubrid-testcases/pull/2785) | open, draft, 봇 생성 | `tc/pr-7195` | 앞 1, 뒤 699 | 0 |
| [cubrid-testcases-private-ex#3329](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/3329) | open, draft, 봇 생성 | `tc/pr-7193` | 앞 1, 뒤 771 | 0 |
| [cubrid-testcases-private-ex#3335](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/3335) | open, draft, 봇 생성 | `tc/pr-7195` | 앞 1, 뒤 771 | 0 |
| [cubrid#7193](https://github.com/CUBRID/cubrid/pull/7193) | open, draft, base `develop`, 작성자 vimkim | `vk/cbrd-26815-oos-json-deserialize` | | 엔진 수정 3커밋 |
| [cubrid#7195](https://github.com/CUBRID/cubrid/pull/7195) | 2026-07-01 미머지 close | | | |

- 결함 수정은 [cubrid#7392](https://github.com/CUBRID/cubrid/pull/7392)(`bceac0ddc7`, CBRD-26814, 2026-07-03 feat/oos 머지)이다. JIRA 댓글 4775293("bceac0ddc7 에서 자동 수정")과 같다. feat/oos는 [cubrid#7990](https://github.com/CUBRID/cubrid/pull/7990)(`68a9c7766f`, 2026-11-20)으로 develop에 들어갔다.
- 결함을 발견한 TC는 cubrid-testcases-private-ex `shell/_35_cherry/issue_21654_server_side_loaddb/bigPageSize/cases/bigPageSize.sh`다. JSON 컬럼 `j`를 포함한 행을 `unloaddb` → `loaddb -C`로 옮기고 두 DB의 조회 결과를 비교한다. OOS 머지 때 바뀐 것은 `ORDER BY 1 desc` → `ORDER BY 1 desc, id` 한 줄이다(private-ex #5015, `ccaa8b60d`).
- 이 TC는 2026-12-10 develop 대상 PR 8건(#9105, #9077, #9034, #8544, #9106, #8528, #9031, #9040)의 gha-ci `test_shell`에서 모두 PASS다. 이 실행들의 `test_shell` 상태는 다른 TC 실패로 FAILURE이므로, 링크 대신 TC 단위 결과로 적는다.

## 정리 작업 (승인 후 실행)

순서가 중요하다. 엔진 PR을 닫으면 `TC Branch Finalize`가 연결된 TC PR을 닫고 `tc/pr-<N>` 브랜치를 지운다.

1. cubrid#7193을 아래 댓글과 함께 머지하지 않고 닫는다. 이어서 Finalize가 #2779와 #3329를 닫는지 확인한다. 닫히지 않으면 2번과 같은 방식으로 직접 닫는다.
2. 엔진 PR이 이미 닫힌 #2785와 #3335는 아래 댓글과 함께 직접 닫는다. 남은 `tc/pr-7195` 브랜치는 지우지 않는다(원격 브랜치 삭제는 별도 승인).
3. 네 PR이 모두 닫힌 뒤 CBRD-26815에 `tc-reason-comment.md` 댓글을 게시한다.
4. CBRD-28817 표와 개인 schedule 표의 CBRD-26815 행을 `사유 남김`으로 갱신한다.

### 엔진 PR 닫기 댓글 (cubrid#7193)

Closing without merging. The fix for CBRD-26815 reached develop through #7392 (bceac0ddc7) on feat/oos and the OOS merge #7990. The existing shell testcase shell/_35_cherry/issue_21654_server_side_loaddb/bigPageSize (cubrid-testcases-private-ex), which found this regression, passes on develop.

### TC PR 닫기 댓글 (#2779, #2785, ex#3329, ex#3335)

Closing without merging. This branch has only the bot's initialization commit and no testcase change. CBRD-26815 is covered by the existing shell testcase shell/_35_cherry/issue_21654_server_side_loaddb/bigPageSize in cubrid-testcases-private-ex, which passes on develop.
