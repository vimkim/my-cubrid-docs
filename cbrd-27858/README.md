# CBRD-27858 relocation vacuum undo overwrites a reused forward slot

Related work is the R5 review on [PR 7990](https://github.com/CUBRID/cubrid/pull/7990#discussion_r4409499688) and [CBRD-27858](https://jira.cubrid.org/browse/CBRD-27858). The company PR is [8348](https://github.com/CUBRID/cubrid/pull/8348). Source revision is `628857607265880ef7bbdda4973b1b6f06e8b797`. Reproduction and verification details are in the [shared checklist](../cbrd-26357/PR-7990-hornetmj-review-checklist_20261029_codex.md#r5-relocation-undo가-재사용-슬롯을-덮어씀).

Last modified: 2026-12-11, Asia/Seoul.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [CBRD-27858-oos-relocation-forward-slot-pr-body_6288576_claude.md](CBRD-27858-oos-relocation-forward-slot-pr-body_6288576_claude.md) | 회사 PR의 목적, 최소 수정, 수정 전후 재현, CTest와 미검증 범위 | 2026-10-30 | 2026-10-30 | 팀 리뷰 전 게시 내용을 검토하도록 보존 |
| [CBRD-27858-oos-relocation-forward-slot-pr-context_6288576_claude.md](CBRD-27858-oos-relocation-forward-slot-pr-context_6288576_claude.md) | 티켓 생성 기록, source/base, 게시 대상, 제안 작업과 승인 범위 | 2026-10-30 | 2026-10-30 | 중복 PR과 승인 범위 확장을 방지하고 게시 결과를 기록 |
| [ci_analysis_report_6288576_claude.md](ci_analysis_report_6288576_claude.md) | PR 8348 gha-ci 41050496911의 검증한 medium·shell 결과와 shell 실패 조건. SQL 수집 무결성 오류로 회귀 결론을 허용하지 않는 경고 보고서 | 2026-10-30 | 2026-10-30 | CI 증거의 범위와 한계를 보존 |
| [CBRD-27858-enhance-10010-shell-failure_6288576_claude.md](CBRD-27858-enhance-10010-shell-failure_6288576_claude.md) | `_enhance_10010` 4번 검사 실패의 과거 이력, 로컬 반복 실행, R5 변경 범위와의 관계 판단 | 2026-10-30 | 2026-10-30 | shell 실패를 R5와 연결할지 판단할 근거를 보존 |
| [code-review.md](code-review.md) | PR 8348 independent five-specialist review, source arguments, formal checks, CTest results and limits | 2026-11-03 | 2026-11-03 | Record the fixed-revision review and separate new findings from baseline risks |
| [ci-analysis-00b421e.md](ci-analysis-00b421e.md) | 리뷰 반영 head `00b421e` gha-ci 42578641410 분석. shell `bug_bts_5492` 1건(PR 관련 낮음), sql_by_cci 57건(알려진 이슈), test_sql 수집 오류로 경고 보고서 | 2026-11-10 | 2026-11-10 | 리뷰 반영 후 CI 실패가 PR 때문인지 판단 근거를 보존 |
| [ci-analysis-2253759.md](ci-analysis-2253759.md) | feature 최신 merge 후 head `2253759` gha-ci 42788743110 분석. shell 4건과 sql_by_cci 38건은 merge-base 공통, sql shard 09는 lock manager crash 1번과 그 여파 10건(PR 관련 낮음). test_sql 수집 오류로 경고 보고서. 재실행 42850100191에서 crash 재발 없음, head만의 실패 없음 | 2026-11-11 | 2026-11-11 | merge 후 CI 실패가 PR 때문인지 판단 근거를 보존 |
| [tc-reason-comment.md](tc-reason-comment.md) | CBRD-28817 TC 공백 보강: CTP TC를 추가하지 않는 사유 JIRA 댓글(QA 멘션) | 2026-12-11 | 2026-12-11 | QA 요청에 따라 TC 불필요 사유를 검토 후 게시 |
| [tla-recheck-20261211.md](tla-recheck-20261211.md) | 수정 전·수정 커밋·현재 develop의 vacuum slot-undo TLA+ 모델 재실행 결과 | 2026-12-11 | 2026-12-11 | 사유 댓글의 모델 검증 근거를 공개 링크로 남김 |
