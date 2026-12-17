# JIRA 중복 검사 결과 — C++ exception 전수조사 Epic

- 실행: 2026-12-17 (Asia/Seoul), `cubrid-jira-dup candidate-find --json --no-recency`
- 인덱스: 9071 issues, `index.synced_at` = `index.last_sync_attempt` = 2026-12-17T04:12:41Z, `index.complete` = true, `complete` = true, errors 없음, exit 0 (4개 쿼리 모두)
- 쿼리 (요청/반환 후보 각 20/20):
  - q1: Epic 초안 텍스트 (dup/q1.md)
  - q2: "std::bad_alloc exception not caught, server aborts with std::terminate"
  - q3: "noexcept 경계와 C++ 예외 처리 정책 수립"
  - q4: "terminate called after throwing an instance of std::bad_alloc"
- 원본 JSON: /tmp/cpp-exception-audit/dup/q{1..4}.json, 정독한 이슈 원문: /tmp/cpp-exception-audit/dup/CBRD-*.json

## 결론

중복(같은 문제·같은 요청) 없음. 관련 이슈 4건은 새 Epic 본문에 링크한다.

| 이슈 | 요약 | 상태 | 판정 | 비교 |
|---|---|---|---|---|
| [CBRD-21803](https://jira.cubrid.org/browse/CBRD-21803) | Memory failure management | Open (2018, Refactoring) | Related | NULL 검사 방식을 버리고 C++ 예외 + 태스크 진입점 try/catch 로 메모리 실패를 다루자는 제안. 실행 없이 7년째 Open. 새 Epic 은 현 정책(에러코드 경계)을 유지하면서 예외가 경계를 넘지 않게 전수조사·차단하는 일이므로 방향이 다르다. Epic 분석 단계에서 이 이슈를 대체/종결할지 함께 결정하도록 링크한다. |
| [CBRD-25692](https://jira.cubrid.org/browse/CBRD-25692) | memory_wrapper.hpp 추가 시 new (std::nothrow) 컴파일 에러 | Closed/Done | Related | 서버의 `new` 매크로를 noexcept(NULL 반환)로 만든 결정. "CUBRID 는 동적 할당에서 예외를 다루지 않고 NULL 을 검사한다"는 현 정책의 근거. STL 컨테이너가 쓰는 전역 operator new 는 여전히 throw 한다는 점이 이번 Epic 의 출발점. |
| [CBRD-26412](https://jira.cubrid.org/browse/CBRD-26412) | 메모리 할당 시 null guard 및 에러 반환 (Sub-task of CBRD-26177) | Closed/Fixed | Related | 코멘트: "codebase 자체가 STL 을 활용하고 있으므로 바깥에서 예외를 위한 처리를 하지 않는 한 내부적으로 방지하는 것이 어렵습니다" — 같은 문제의식을 worker pool 범위에서만 다룸. |
| [CBRD-28399](https://jira.cubrid.org/browse/CBRD-28399) | 서버가 레코드 버퍼를 할당하지 못하면 NULL 에 레코드를 쓰다 비정상 종료된다 | Closed/Fixed | Related | storage(heap_pending_record) 의 OOM 처리에서 noexcept new(NULL) 와 catch(bad_alloc) 두 모델이 어긋나 SIGSEGV 가 난 실제 결함. 이번 Epic 이 해결할 "두 실패 모델 혼재"의 대표 사례. |

참고만 한 후보 (Unrelated 로 판정, 표에서 제외): CBRD-23165 (std::thread 가 예외 스택을 가린다, Not a bug), CBRD-27346 (병렬 정렬 실패 경로 자원 정리, 예외 아님), CBRD-25971 (C++23 빌드 지원), CBRD-26382 (scope_exit 리팩토링), CBRD-28080 (PL/CSQL client std::logic_error — 클라이언트 단일 결함; 2차 확대 시 참고).

검색은 중복을 놓칠 수 있다. 초안 저장 후 draft 파일로 한 번 더 candidate-find 를 돌린다.

## 초안 저장 후 재검사 (2026-12-17)

- `candidate-find issues/cpp-exception-epic.md` / `issues/cpp-exception-storage-subtask.md` (`--no-recency`): 둘 다 exit 0, complete true, errors 없음, synced_at 2026-12-17T04:27Z.
- 새 중복 없음. 새로 보인 관련 후보: CBRD-27539 (main AGENTS.md 갱신, Closed) — 현재 "C 경계에서 catch" 규칙을 만든 이슈로 배경 참고. 나머지(CBRD-27193 page buffer EPIC, 래치 교착/vacuum 이슈들)는 주제가 달라 Unrelated.
