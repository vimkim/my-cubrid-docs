# CBRD-27791: OOS batch read

이 안내 갱신: 2026-12-01, Asia/Seoul.

OOS는 큰 값을 행 본문 밖에 저장하고, 조회에 필요한 값만 따로 읽는 방식이다. 작은 컬럼만 조회할 때는 읽는 양을 줄일 수 있지만, 큰 값의 내용을 조회할 때는 따로 저장된 위치를 따라가며 읽는 비용이 생긴다. 이 문서 묶음은 그 비용을 확인하고, 여러 읽기 요청을 제한된 범위에서 모아 처리하는 batch read를 검토하기 위해 만들었다.

이번 실험을 처음 접한다면 [읽기 순서 원인 분석](CBRD-27791-read-order-cause_dcbf09e_codex.md)의 문서 세 개 예시와 결과부터 읽는다. 상세 측정값과 재현 명령은 그 보고서의 부록에 있다. 기존 SQL 측정의 전체 조건은 상세 분석·재측정 보고서에, 후속 작업은 구현·검증 계획에 있다. 문제의 사용자 영향과 분석을 배정할 이유는 별도 저장소의 [JIRA 본문 초안](https://github.com/vimkim/my-cubrid-jira/blob/main/issues/CBRD-27791-oos-batch-read_dcbf09e_codex.md)에서 확인한다.

현재 결과는 기존 엔진을 그대로 실행한 SQL 측정과, 읽기 요청만 엔진 밖에서 다시 실행한 실험이다. batch read를 엔진에 적용했을 때의 SQL 성능과 비용은 후속 구현에서 확인해야 한다. 앞선 문장 개정에서는 기존 측정의 수치와 조건을 유지하면서 설명을 고쳐 썼다.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [상세 분석·재측정](CBRD-27791-oos-batch-read-analysis_dcbf09e_codex.md) | 작은 컬럼 조회의 이득과 큰 값 조회의 비용, 두 실험의 차이와 결과의 한계 | 2026-10-28 | 2026-10-28 | 엔진에서 검토할 batch 범위와 근거를 확인한다. |
| [구현·검증 계획](CBRD-27791-oos-batch-read-plan_dcbf09e_codex.md) | 무엇부터 바꾸고 검증할지, 각 단계의 이유와 중단 기준, 아직 결정할 사항 | 2026-10-28 | 2026-10-28 | 후속 구현을 검토 가능한 단계로 나눈다. |
| [읽기 순서 원인 분석](CBRD-27791-read-order-cause_dcbf09e_codex.md) | 문서 세 개의 예시로 읽기 순서와 실험 결과를 설명하고, 측정 수치와 재현 방법은 부록에 모았다. | 2026-10-28 | 2026-10-28 | 읽기 순서 변경이 빨라진 이유를 더 검증한다. |
| [PoC 배치 읽기 평가](CBRD-27791-oos-batch-read-poc-eval_3d9a7b4.md) | `3d9a7b4` 기준 OOS 배치 읽기 PoC 측정 결과와 병목 분석 | 2026-11-30 | 2026-11-30 | 엔진 내 초기 PoC 효과를 확인한다. |
| [read-ahead 실측 평가](CBRD-27791-oos-read-ahead-eval_3d9a7b4.md) | 슬라이딩 윈도우 OOS read-ahead 적용 후 실측 결과와 조건별 비교 | 2026-11-30 | 2026-11-30 | 정식 PR 검증과 효과 근거를 남긴다. |
| [PR 본문 초안](pr-body.md) | `CUBRID/cubrid` Draft PR에 올릴 국문 설명과 테스트 계획 | 2026-11-30 | 2026-11-30 | PR 생성 전 검토용 본문을 준비한다. |
| [PR 생성 컨텍스트](pr-context.md) | 대상 브랜치, `SOURCE_COMMIT`, 사전 검증 결과 및 보류된 게시 명령 | 2026-11-30 | 2026-12-01 | PR 생성 상태와 검증 이력을 추적한다. |
| [CI 실패 경고 보고서](ci-analysis.md) | PR #8848 (`46430814766#1`) CI 실패 관측 요약, 63커밋 베이스 괴리 정황 및 `test_sql` 무결성 경고 | 2026-12-01 | 2026-12-01 | `warning` 모드 범위에서 CI 실패 원인과 후속 조치를 기록한다. |
| [test_shell 실패 분석 (run 46506186435)](ci-analysis-run46506186435.md) | PR #8848 head `372a66a978`, run `46506186435#1`의 `test_shell` 실패 2건. `cbrd_25619`는 OOS read-ahead의 heap header fix로 인한 PR 직접 원인, `bug_xdbms_sus1468`은 기존 TC 결함 | 2026-12-02 | 2026-12-02 | rerun 가능 여부를 판정하고 PR 원인을 근거와 함께 남긴다. |
| [test_shell 실패 분석 (run 46894093266)](ci-analysis-run46894093266.md) | PR #8848 head `7200b0ef7a`, run `46894093266#1`의 `test_shell` 실패 2건(`cbrd_27139`, `cbrd_28270`)은 develop 공통 깨짐. 이전 실패(`cbrd_25619`, `bug_xdbms_sus1468`)는 PASS | 2026-12-02 | 2026-12-02 | `blocked_on_develop_tc` 판정과 근거를 남긴다. |

수치의 근거 자료와 실험 입력·재생 도구는 분석 보고서에서 연결한다. 원시 로그와 읽기 요청 기록은 Git에 넣지 않고 기존 근거 위치에 보존한다.

관련 이슈는 [CBRD-27791](https://jira.cubrid.org/browse/CBRD-27791), 상위 이슈는 [CBRD-26978](https://jira.cubrid.org/browse/CBRD-26978)이며, OOS 변경은 [PR #7990](https://github.com/CUBRID/cubrid/pull/7990)과 관련된다. 위의 JIRA 본문 초안과 실제 이슈 본문은 별도로 관리한다.
