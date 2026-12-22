# CBRD-28850: 빌드 성능 개선 (3rdparty 장벽 제거와 레시피 축소)

- JIRA: [CBRD-28850](https://jira.cubrid.org/browse/CBRD-28850)
- PR: [CUBRID/cubrid#9423](https://github.com/CUBRID/cubrid/pull/9423)
- PoC 브랜치: [`vimkim/cubrid` `CBRD-28850-poc`](https://github.com/vimkim/cubrid/tree/CBRD-28850-poc), 커밋 `7324d3a7aa`
- 관련 이슈: [CBRD-27712](../CBRD-27712/README.md), [CBRD-27711](../CBRD-27711/)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [fedora-desktop-build-benchmark.md](fedora-desktop-build-benchmark.md) | 24코어 데스크톱 PC에서 CI 빌드 이미지로 측정한 변경 전/PoC 클린 빌드 시간(24코어·CPU 8개 × ccache 적중·없음, 각 3회), ninja 타임라인 분석, 개발 서버에서 같은 이미지로 잰 CPU 8개 측정과 코어당 속도 비교(6절) | 2026-12-15 | 2026-12-15 | 80코어 개발 서버 밖의 하드웨어와 CI 컴파일러로 PoC 효과를 확인하기 위해 |
| [pr-body.md](pr-body.md) | PR #9423 본문 | 2026-12-22 | 2026-12-22 | 게시 전에 검토하기 위해 |
| [pr-context.md](pr-context.md) | PR의 소스 커밋, 게시 작업 목록, 로컬 검증 결과와 한계, 게시 결과 | 2026-12-22 | 2026-12-23 | 다른 세션에서도 PR 게시를 이어 가기 위해 |
| [code-review-pr9423-c3ca152a9c.md](code-review-pr9423-c3ca152a9c.md) | PR #9423 코드 리뷰(head `c3ca152a9c`): P2 1건(`cubridmanager`가 있으면 새 ctest 실패), P3 4건, 변경 전후 산출물 비교 | 2026-12-23 | 2026-12-23 | 병합 전 결함 확인과 재검토를 위해 |
| [code-review-pr9423-6fd4b1780e.md](code-review-pr9423-6fd4b1780e.md) | PR #9423 재검토(head `6fd4b1780e`): 이전 P2 수정 확인, 차단 결함 없음, P3 2건 | 2026-12-23 | 2026-12-23 | 수정 확인과 병합 전 판단을 위해 |
| [code-review-pr9423-17c457d980.md](code-review-pr9423-17c457d980.md) | PR #9423 사소한 수정 확인(head `17c457d980`): 남은 지적 사항 없음, `build.sh` 설치 단계 검증 | 2026-12-23 | 2026-12-23 | 비차단 항목과 Greptile 의견의 수정 확인을 위해 |
| [ci-analysis.md](ci-analysis.md) | PR #9423 CI 분석(head `17c457d980`, run 51105180450): 실패 4건이 모두 develop의 TC 기대값 불일치로 보임, `test_sql` 증거 미검증 | 2026-12-23 | 2026-12-23 | CI 실패가 PR과 관련 있는지와 재실행 여부를 판단하기 위해 |
