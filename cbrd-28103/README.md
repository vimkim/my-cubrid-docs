# CBRD-28103 — `compactdb` `S_ERROR` 및 삭제 참조 오류 상태 처리

[CBRD-28103](https://jira.cubrid.org/browse/CBRD-28103) 관련 분석 및 PR 리뷰 문서.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8748.md](code-review-pr8748.md) | `CUBRID/cubrid#8748` 코드 리뷰 보고서 (`8815efd22b` 기준, `COMPACTDB_REPR_KEEP` 다중 배치 `-d` 검증, SA/CS `gdb` 주입 검증 및 정적 분석 포함) | 2026-11-27 | 2026-11-27 | PR #8748 검토 결과와 확인된 결함(`er_clear` 누락) 및 `-d` 다중 배치 수정 검증을 기록 |
| [code-review-pr8748-rereview.md](code-review-pr8748-rereview.md) | `CUBRID/cubrid#8748` 재검토 보고서 (`849c516b56` 기준: F1·F2 해결 확인, `gdb` 주입 재현, 기존 결함 `PRE7` 재현) | 2026-11-30 | 2026-11-30 | CHANGES_REQUESTED 이후 수정 커밋의 F1·F2 해결 여부와 새 `er_clear()`의 안전성 검증 |
