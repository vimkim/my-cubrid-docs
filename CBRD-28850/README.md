# CBRD-28850: 빌드 성능 개선 (3rdparty 장벽 제거와 레시피 축소)

- JIRA: [CBRD-28850](https://jira.cubrid.org/browse/CBRD-28850)
- PoC 브랜치: [`vimkim/cubrid` `CBRD-28850`](https://github.com/vimkim/cubrid/tree/CBRD-28850). PoC 커밋은 `7324d3a7aa`이다. 2026-12-22 기준 CUBRID PR은 없고, 본문 초안이 검토를 기다린다.
- 관련 이슈: [CBRD-27712](../CBRD-27712/README.md), [CBRD-27711](../CBRD-27711/)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [fedora-desktop-build-benchmark.md](fedora-desktop-build-benchmark.md) | 24코어 데스크톱 PC에서 CI 빌드 이미지로 측정한 변경 전/PoC 클린 빌드 시간(24코어·CPU 8개 × ccache 적중·없음, 각 3회), ninja 타임라인 분석, 개발 서버에서 같은 이미지로 잰 CPU 8개 측정과 코어당 속도 비교(6절) | 2026-12-15 | 2026-12-15 | 80코어 개발 서버 밖의 하드웨어와 CI 컴파일러로 PoC 효과를 확인하기 위해 |
| [pr-body.md](pr-body.md) | 엔진 Draft PR 본문 초안 | 2026-12-22 | 2026-12-22 | 게시 전에 검토하기 위해 |
| [pr-context.md](pr-context.md) | PR의 소스 커밋, 게시 작업 목록, 로컬 검증 결과와 한계 | 2026-12-22 | 2026-12-22 | 다른 세션에서도 PR 게시를 이어 가기 위해 |
