# Coverage — CUBRID/cubrid#9065 @ `ff4ad237b3a8` (merge base `5719a3b2f0a4`)

| 경로 / 불변식 | 1차 담당 | 2차 | 검증 | 결과 | 남은 작업 |
|---|---|---|---|---|---|
| `src/query/xasl_to_stream.c` `xts_save_packable_object`: 복사는 `eb`(L 바이트) 안에서 끝난다 | systems (opus) | coordinator | 소스 + 프로브 + valgrind (base 4건 → head 0건) | 통과 (수준 5) | 없음 |
| 같은 함수: 쓰기는 예약 영역 `xasl_stream_make_align(4+L)` 안에서 끝난다 | serialization (sonnet) | systems | 산술 + sentinel 프로브 (old 14,315/14,315 초과 → new 0) | 통과 (수준 4) | 없음 |
| `stx_build_pl_sig` / `stx_build_pl_sig_array`: 언팩은 길이 머리보다 많이 읽지 않는다 (절대 주소 정렬) **[공동 검증 질문]** | systems (opus) | serialization (sonnet) | 요소별 정렬 열거, 프로브 (12,046건 / 28,040건), 실제 DB의 SA + CS(debug assert) 실행 | 통과, 두 리뷰어 독립적으로 같은 결론 (수준 4–5) | 없음 |
| 길이 머리 값을 쓰는 다른 소비자 (walker, cache, 크기 계산, PL 서버, 병렬 재언팩) | systems | serialization | 전체 grep, 쓰는 곳 2곳과 읽는 곳 2곳 열거 | 의존하는 곳 없음 (수준 2–3) | 없음 |
| 버전이 섞인 조합 (이전/새 클라이언트와 서버) | systems | serialization | `rel_get_net_compatible`, OLD 형식 스트림 읽기 프로브 | 양방향 안전 (수준 3–4) | 없음 |
| HA / 디스크 호환성 | systems | — | xcache는 메모리 전용, HA는 로그와 문장 텍스트 복제, 저장되는 predicate 스트림은 PL 시그니처를 담지 못함 | 해당 없음 (수준 2) | 없음 |
| 동시성 / 복구 | systems | — | `xts_*`는 클라이언트 file-static, 영속 상태 없음 | 해당 없음 (수준 2) | 없음 |
| 성능 | serialization | — | 코드 기준 | 의미 있는 변화 없음 (측정 안 함) | 없음 |
| 표준 (GNU indent, diff 범위, 주석) | coordinator | — | `git diff --check`, `indent -l120 -lc120`, `cubrid-static-check` | 통과 | 없음 |
| 연계 TC PR (#4867, #5604) | coordinator | — | `changedFiles` | 둘 다 0, 검증 대상 없음 | 없음 |

- 공동 검증 질문의 리뷰어: Opus (xhigh), Sonnet (xhigh). 결과: 결함 없음 / 결함 없음.
- 리뷰어별 폐기 후보: systems 0건 (가설 6개 반증), serialization 0건 (가설 a–d 반증).
- 확인하지 않은 구성: ASan 전체 빌드, release 빌드 실행, base의 CS 모드.
