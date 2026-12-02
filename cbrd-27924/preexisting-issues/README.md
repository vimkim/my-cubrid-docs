# CBRD-27924 리뷰에서 나온 기존 결함: JIRA 등록용 초안

PR [CUBRID/cubrid#8845](https://github.com/CUBRID/cubrid/pull/8845) 자체 리뷰([495191f](../code-review-pr8845-495191f/report.md), [57c6925](../code-review-pr8845-57c6925/report.md))에서 PR 범위 밖 기존 결함으로 분류한 PE1, PE3, PE5를 CBRD JIRA에 등록하기 위한 한국어 본문이다. 2026-12-03 사용자 승인 후 CBRD에 Correct Error / Major / Affects Version `guava`로 등록했다(Affects Later Versions 미체크, 관련 이슈는 링크하지 않고 본문 언급만 둠): PE1 [CBRD-28599](https://jira.cubrid.org/browse/CBRD-28599), PE3 [CBRD-28600](https://jira.cubrid.org/browse/CBRD-28600), PE5 [CBRD-28601](https://jira.cubrid.org/browse/CBRD-28601). JIRA 설명은 각 초안 파일을 변환한 것과 같다.

재현 기준: develop `09a34bf50ca317cba348ee11144a18094b6ddddf` release 빌드(11.5.0.3197-09a34bf)와 develop `7249e2e4b4f41bb097d56529e5eadab95ef66cdd` debug 빌드(11.5.0.3186-7249e2e). 관련 소스(`compactdb.c`, `catalog_class.c`, `transform_cl.c`)는 두 커밋 사이에 바뀌지 않았다. 실행일 2026-12-03 KST.

| 초안 | JIRA | 유형 / 우선순위 / Affects Version | 중복 확인 결과 | 증거 |
|---|---|---|---|---|
| [PE1: SHARED·CLASS ATTRIBUTE 참조](pe1-shared-attribute-ref.md) | [CBRD-28599](https://jira.cubrid.org/browse/CBRD-28599) | Correct Error / Major / `guava` (10.2 이후 소스상 동일, 미실행) | 중복 없음. 관련: CBRD-27090, CBRD-28103, CBRD-28285 | [release](evidence/pe1-shared-ref-release-09a34bf.txt), [debug](evidence/pe1-shared-ref-debug-7249e2e.txt), [script](evidence/repro-pe1-shared-ref.sh) |
| [PE3: catalog_class.c:3375 assert](pe3-catalog-offset-assert.md) | [CBRD-28600](https://jira.cubrid.org/browse/CBRD-28600) | Correct Error / Major / `guava` (초안 제안은 Minor; debug 전용, release 증상 없음) | 중복 없음. 관련: CBRD-24505 | [debug](evidence/pe3-drop-domain-debug-7249e2e.txt), [release](evidence/pe3-drop-domain-release-09a34bf.txt), [gdb](evidence/pe3-gdb-debug-7249e2e.txt), [script](evidence/repro-pe3-drop-domain.sh) |
| [PE5: page_reclaim_only SIGSEGV](pe5-page-reclaim-only-segv.md) | [CBRD-28601](https://jira.cubrid.org/browse/CBRD-28601) | Correct Error / Major / `guava` (10.2~11.4 소스상 동일, 미실행) | 중복 없음. 관련: CBRD-24426, CBRD-27965 | [release](evidence/pe5-page-reclaim-only-release-09a34bf.txt), [debug](evidence/pe5-page-reclaim-only-debug-7249e2e.txt), [backtrace](../code-review-pr8845-57c6925/evidence/r1-pe5-base-mode12.txt), [script](evidence/repro-pe5-page-reclaim-only.sh) |

중복 확인: `cubrid-jira-dup candidate-find <draft> --json --no-recency`, 각 20개 후보, `complete=true`, 오류 없음, 색인 동기화 2026-12-02T19:46Z(UTC). 상위 후보와 관련 후보는 JIRA 원문(설명·댓글)을 읽고 판정했다. 세 결함 모두 OOS와 무관하므로 CBRD-26978/CBRD-28508 하위 Sub-task 규칙은 적용하지 않는다.
