# CBRD-28096

[CBRD-28096](https://jira.cubrid.org/browse/CBRD-28096): 저장 프로시저나 메서드 호출 질의를 XASL로 직렬화할 때 `xts_save_packable_object()`가 팩 버퍼 끝을 넘어 읽고 쓴다. Related PR: [CUBRID/cubrid#9065](https://github.com/CUBRID/cubrid/pull/9065) (author `beyondykk9`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr9065-ff4ad23/report.md](code-review-pr9065-ff4ad23/report.md) | Korean code review of PR #9065 at head `ff4ad23`: no confirmed findings; base 4 → head 0 valgrind Invalid reads, unpack-range/alignment safety verified by two independent reviewers and SA/CS runs | 2026-12-09 | 2026-12-09 | Assigned PR review (cubrid-review-intake) |
| [code-review-pr9065-ff4ad23/coverage.md](code-review-pr9065-ff4ad23/coverage.md) | Per-path and per-invariant coverage of that review | 2026-12-09 | 2026-12-09 | Show what each reviewer checked and with which evidence |
