# CBRD-27518 (`cub_volmap`)

CUBRID 볼륨 파일의 섹터·페이지·슬롯 레이아웃을 서버 접속(`cub_server`) 없이 읽기 전용(`O_RDONLY`)으로 시각화·진단하는 유틸리티(`cub_volmap`) 검토 기록입니다.

## 관련 링크

- **JIRA**: [CBRD-27518](http://jira.cubrid.org/browse/CBRD-27518)
- **이전 PR (Closed 기준선)**: [CUBRID/cubrid-contrib#6](https://github.com/CUBRID/cubrid-contrib/pull/6)
- **현재 PR (Open)**: [CUBRID/cubrid-contrib#9](https://github.com/CUBRID/cubrid-contrib/pull/9) (`cub_volmap`, 검토 기준 커밋 `0be1cbad8a797654c4442febb82e84f0bc848b89`)
- **참고 PR (`cub_top`, Open)**: [CUBRID/cubrid-contrib#7](https://github.com/CUBRID/cubrid-contrib/pull/7)

## 문서 목록

- [pr-9-review.md](pr-9-review.md) — PR #9 종합 코드 리뷰 및 실측 검증 보고서 (PR #6 회귀 추적, 온디스크·스토리지·TUI·CLI/CI 정독, 121건 ASan+UBSan 퍼징 결과 포함, 판정: `REQUEST_CHANGES`)
- [pr-9-github-comment-draft.md](pr-9-github-comment-draft.md) — GitHub PR #9 게시용 한국어 리뷰 코멘트 초안
