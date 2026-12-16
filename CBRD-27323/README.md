# CBRD-27323 documentation

Last modified: 2026-12-16 (Asia/Seoul).

관련 이슈: [CBRD-27323](http://jira.cubrid.org/browse/CBRD-27323) (11.4 debug 서버가 `pgbuf_timed_sleep` 의 `assert (0)` 에서 멈춤). 관련 PR: 없음 (엔진 수정 없이 정리). 참고 PR: [CUBRID/cubrid#7353](https://github.com/CUBRID/cubrid/pull/7353) (develop bestspace 재설계), [#8611](https://github.com/CUBRID/cubrid/pull/8611) (CBRD-27739), [#8854](https://github.com/CUBRID/cubrid/pull/8854) (CBRD-28191 11.4 backport).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [원인 분석](root-cause-analysis.md) | heap header convoy 메커니즘, release/11.4 debug 재현과 코어 분석, CBRD-26325/27739/28191 과의 관계, 수정 선택지와 결정 | 2026-12-16 | 2026-12-16 | 이슈 종결 판단과 JIRA 코멘트(2026-12-16)의 근거를 남긴다. |
| [repro/run_rounds_gate.sh](repro/run_rounds_gate.sh) | N개 csql INSERT 를 FIFO 로 동시에 출발시키는 재현 드라이버 | 2026-12-16 | 2026-12-16 | 원인 분석의 재현 표를 다시 돌릴 때 필요하다 (보조 파일). |
