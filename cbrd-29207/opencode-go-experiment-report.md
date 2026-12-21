# OpenCode Go ($10/월) 기반 모델-하네스 분리 실험 결과 보고

- **분석 일자**: 2026-12-21 (Asia/Seoul)
- **상위 JIRA EPIC**: [CBRD-29207](https://jira.cubrid.org/browse/CBRD-29207)

## TL;DR

- **최종 결론**: **OpenCode Go($10/월) + `omp` 하네스 조합은 CUBRID C/C++ PR 보조 리뷰·이슈 재현·저장소 위생 자동화에 충분히 실전 투입 가능합니다.** 전체 실험(Track 1 16건 + 공정 비교 + `omp` 튜닝 A/B + Track 2·3)을 마치고도 **월간 구독 쿼터의 6%만 소모(잔여: 월간 94%, 주간 88%, 5시간 68%)**했습니다.
- **최적 모델**:
  - **기본/자동화 1순위 — `go-glm-fast` (`glm-5.3-flash`)**: 가장 빠르고(100~296초) 쿼터 소모가 최소이며, PR #9217의 Greptile·사람 핵심 지적(`query_executor.c:14486` stale 메모리 잔존)을 정확히 맞혔고 Track 2(재현 검증 100초)·Track 3(패치+테스트 115초)을 모두 완주했습니다.
  - **심층 추적 대안 — `go-qwen-fast` (`qwen3.8-flash`)**: 느리지만(476~485초) PR #9171 후속 커밋 2건과 PR #9208의 UAF/mutex 누수 경로까지 가장 깊게 짚어냈습니다.
  - **비추천 — `go-deepseek-pro` / `deepseek-v4.1-flash`**: `pro`는 건당 5시간 쿼터를 6~8% 소모(Flash 대비 약 20배)하면서도 30~53턴 과탐색 끝에 540초 타임아웃으로 완주하지 못했습니다.
- **경제성(기존 도구 대비 오프로드 효과)**: 월 $10 기준 실효 건당 비용이 약 `$0.01~0.03` 수준(12건 배치 = 월간 쿼터 1% 소모)으로, **Greptile($1+/크레딧)과 Claude Code(Max $100 / Ultra $200/월)를 대체하기보다 반복 자동화·PR 사전 점검을 저비용 계층으로 오프로드**해 고가 쿼터를 아끼는 데 가장 큰 가치가 있습니다.
- **남은 개선점 & 튜닝 실증**: `omp`에 하드 턴 상한 확장(`omp_turn_budget.ts`, `--max-turns 12`) + `--thinking low`를 적용한 결과 **PR #9208이 541.6초 타임아웃에서 171.3초 완주로 전환**되었습니다. 반면 단일 턴 응답이 긴 PR(#9210)은 턴 상한 후 최종 `yield` 합성 시간 확보(`--max-turns 8~10`)가 추가로 필요합니다.

---

## 1. 실험 내용

### 실험 환경 및 대상
- **구독 및 인증**: OpenCode Go ($10/월 정액 구독) API 키 및 CLI OAuth 세션
- **하네스(런타임)**: `omp` (v19.7.0, headless JSONL + `--output-schema` + 전용 `read`/`grep`/`glob`/`lsp`/`bash` 툴) 및 `opencode` (v2.5.1, `run --format json`)
- **평가 모델 프로필**:
  - `go-glm-fast`: `opencode-go/glm-5.3-flash`
  - `go-qwen-fast`: `opencode-go/qwen3.8-flash`
  - `go-two-stage`: Stage 1 `glm-5.3-flash` (탐색) → Stage 2 `kimi-k3.1-pro` (반증 검증)
  - `go-deepseek-fast`: `opencode-go/deepseek-v4.1-flash`
  - `go-deepseek-pro`: `opencode-go/deepseek-v4-pro`
  - 추가 가용성 프로브: `qwen4-max`, `glm-5.4`, `minimax-m3.1-flash`
- **보안 경계**: 사내 비공개 코드·비공개 TC·사내 JIRA 본문은 일절 제외하고, **공개 `CUBRID/cubrid` 저장소 PR과 개인 실험 저장소(`omp-start`)**만 입력으로 사용했으며, 모든 실행에서 `GH_TOKEN` 제거 및 읽기/토픽 브랜치 worktree 격리를 적용했습니다.

### 수행한 3개 트랙
1. **Track 1 — 공개 CUBRID PR 코드리뷰 벤치마크 (`03-pr-reviewer`)**
   - 과거 `CUBRID/cubrid` 공개 PR 5건([#9171](https://github.com/CUBRID/cubrid/pull/9171), [#9181](https://github.com/CUBRID/cubrid/pull/9181), [#9208](https://github.com/CUBRID/cubrid/pull/9208), [#9210](https://github.com/CUBRID/cubrid/pull/9210), [#9217](https://github.com/CUBRID/cubrid/pull/9217))의 1차 리뷰 시점 스냅샷을 detached worktree로 체크아웃해 리뷰를 수행하고, 실제 Greptile 코멘트·사람 리뷰어 인라인 코멘트·후속 커밋과 대조했습니다.
   - 초기 300초 파일럿(3건)에서 타임아웃 및 파서 결함을 확인해 프롬프트 탐색 예산·타임아웃(`540s`)·2-Stage 조건부 스킵을 보완한 뒤, 본 배치 및 `go-deepseek-pro` 비교까지 총 16건의 통합 벤치마크를 수행했습니다.
2. **Track 2 — 에러/이슈 자동 재현기 (`05-issue-reproducer`)**
   - 실제 파서 버그 리포트를 입력으로 주어 격리된 worktree에서 원인 파일·라인을 찾고, 최소 재현 스크립트를 작성·실행해 `reproduced: true/false`와 수정 방향을 JSON으로 산출하는지 검증했습니다(`go-glm-fast`).
3. **Track 3 — 개인 레포 야간 위생 관리자 (`04-repo-janitor`)**
   - 개인 저장소(`omp-start`)를 격리 토픽 브랜치 worktree에 열어 문서-코드 불일치·dead code·깨진 링크를 점검하고, 안전한 수정만 패치(`janitor.patch`)로 생성한 뒤 테스트·문법 검증까지 마치는지 확인했습니다(`go-glm-fast`).

---

## 2. 실험 목적

1. **모델과 하네스의 분리 검증**: 특정 벤더 CLI에 묶이지 않고 동일한 프롬프트·스키마·격리 러너 위에서 다양한 코딩 모델을 API/구독 단위로 교체해 쓸 수 있는지 확인합니다.
2. **정액 구독($10/월)의 실무 처리량 측정**: CUBRID C/C++ 엔진급 PR 리뷰, 버그 재현, 저장소 위생 자동화를 실제 돌렸을 때 5시간/주간/월간 롤링 쿼터가 얼마나 소모되는지 실측합니다.
3. **모델별 성향 및 2-Stage 파이프라인 효과 파악**: 단일 모델(`glm-5.3-flash`, `qwen3.8-flash`, `deepseek-v4.1-flash`, `deepseek-v4-pro`)과 2-Stage 검증(`Explorer → Devil's-Advocate Verifier`)의 정확도·오탐 억제·속도 트레이드오프를 정량·정성적으로 비교합니다.

---

## 3. 예상 결과

1. **모델별 성향**:
   - `deepseek-v4-pro`가 플래그십 추론 모델인 만큼 가장 높은 정확도를 보이고, `glm-5.3-flash`·`qwen3.8-flash`·`deepseek-v4.1-flash`는 빠른 탐색형 모델로 무난히 동작할 것이라 예상했습니다.
2. **하네스 비교**:
   - `omp`와 `opencode`가 유사한 시간 안에 동일한 구조화 리뷰 결과를 낼 것이라 예상했습니다.
3. **2-Stage 효과**:
   - Stage 1이 후보를 폭넓게 찾고 Stage 2(`kimi-k3.1-pro`)가 거짓양성을 걸러 내어, 단일 모델 대비 가장 높은 정밀도를 기록할 것이라 예상했습니다.
4. **구독 쿼터**:
   - $10 정액 구독이라 수십 건의 C/C++ 코드베이스 분석을 돌리면 5시간 롤링 제한에 빠르게 도달할 것이라 예상했습니다.

---

## 4. 실제 결과

![전체 실험 달성 성과 요약 (Track 1·2·3)](charts/01-achievement-scorecard.png)

### 4-1. 모델 가용성 및 하네스 차이 (`omp` vs `opencode`)
- **리전 정책 차이**: `glm-5.3-flash`, `glm-5.4`, `qwen3.8-flash`, `qwen4-max`, `kimi-k3.1-pro`, `minimax-m3.1-flash`, `deepseek-v4.1-flash`는 기본 EU/US 설정에서 즉시 동작했습니다. 반면 `deepseek-v4-pro`는 중국 호스팅 모델이라 워크스페이스 Privacy 설정(`Allow models hosted in China`)을 활성화해야 HTTP 400 없이 호출할 수 있었습니다.
- **하네스 공정 비교 (`omp` vs `opencode` @ 동일 모델 `go-glm-fast`, `--timeout 540`)**:
  - `opencode`는 CLI OAuth 세션만으로 바로 실행되며 PR #9171에서 `shell`로 직접 `-z ','` 검증 스크립트를 돌려 Greptile 핵심 결함을 포착하는 강점을 보였습니다.
  - 반면 `oh-my-opencode` 플러그인 로드 등으로 첫 턴 입력이 **`omp`(약 5K) 대비 약 20K~31K 토큰**으로 불어나고, `--max-time`/`--output-schema` 제어가 없어 대형 PR(#9217)에서는 타임아웃으로 종료되었습니다.

| PR | 하네스 (`go-glm-fast`) | 상태 | Findings | 소요 시간 | 환산 단가 | 비고 |
|---|---|---|---:|---:|---:|---|
| [#9171](https://github.com/CUBRID/cubrid/pull/9171) | `omp` | `ok` | 1 | **115.5s** | $0.0196 | `hpp` stale 주석 포착 |
| [#9171](https://github.com/CUBRID/cubrid/pull/9171) | `opencode` | `ok` | 2 | 363.0s | $0.0402 | **Greptile `-z ','` 빈 패키지 버그** + `hpp` 적중 (첫 턴 26.2K 토큰) |
| [#9217](https://github.com/CUBRID/cubrid/pull/9217) | `omp` | `ok` | 3 | **296.0s** | $0.0996 | **Greptile·사람 1/1 정확 적중** (`query_executor.c:14486`) |
| [#9217](https://github.com/CUBRID/cubrid/pull/9217) | `opencode` | `timeout` (`124`) | 0 | 570.1s | $0.0580 | 12스텝 탐색 중 강제 종료 (첫 턴 31.3K 토큰) |

### 4-2. Track 1: CUBRID PR 코드리뷰 벤치마크 (통합 16건, `omp`, `--timeout 540`)

| PR (특성) | 프로필 | 상태 | Findings | Greptile (File/Line) | Human (File/Line) | 소요 시간 | 환산 단가(구독 내) |
|---|---|---|---:|---:|---:|---:|---:|
| [#9171](https://github.com/CUBRID/cubrid/pull/9171) (`build.sh`, 5파일) | `go-glm-fast` | `ok` | 1 | 0/0 (of 3) | 0/0 (of 2) | **115.5s** | $0.0196 |
| [#9171](https://github.com/CUBRID/cubrid/pull/9171) | `go-qwen-fast` | `ok` | 3 | **1/0** (of 3) | **1/0** (of 2) | 476.54s | $0.0481 |
| [#9171](https://github.com/CUBRID/cubrid/pull/9171) | `go-two-stage` | `ok` | 0 (S2 3건 제거) | 0/0 (of 3) | 0/0 (of 2) | 155.37s | $0.1079 |
| [#9181](https://github.com/CUBRID/cubrid/pull/9181) (옵티마이저, 1파일) | `go-glm-fast` | `ok` | 0 | 0/0 (of 2) | 0/0 (of 4) | **178.08s** | $0.0257 |
| [#9181](https://github.com/CUBRID/cubrid/pull/9181) | `go-two-stage` | `ok` | 0 (S2 1건 제거) | 0/0 (of 2) | 0/0 (of 4) | 161.80s | $0.1646 |
| [#9181](https://github.com/CUBRID/cubrid/pull/9181) | `go-qwen-fast` | `err(1)` | 0 | 0/0 (of 2) | 0/0 (of 4) | 541.46s | $0.0672 |
| [#9181](https://github.com/CUBRID/cubrid/pull/9181) | `go-deepseek-pro` | `err(1)` | 0 | 0/0 (of 2) | 0/0 (of 4) | 541.44s | $0.1774 |
| [#9208](https://github.com/CUBRID/cubrid/pull/9208) (결과 캐시, 3파일) | `go-qwen-fast` | `ok` | 2 | **1/0** (of 1) | **1/0** (of 4) | 485.38s | $0.0439 |
| [#9208](https://github.com/CUBRID/cubrid/pull/9208) | `go-glm-fast` | `err(1)` | 0 | 0/0 (of 1) | 0/0 (of 4) | 541.56s | $0.0490 |
| [#9208](https://github.com/CUBRID/cubrid/pull/9208) | `go-two-stage` | `err(4)` | 0 | 0/0 (of 1) | 0/0 (of 4) | 645.27s | $0.1793 |
| [#9210](https://github.com/CUBRID/cubrid/pull/9210) (UNION, 4파일) | 4개 프로필 전부 | `err(1)` | 0 | 0/0 (of 1) | 0/0 (of 3) | ~541.5s | $0.048~$0.245 |
| [#9217](https://github.com/CUBRID/cubrid/pull/9217) (NL join, 9파일) | `go-glm-fast` | `ok` | 3 | **1/1** (of 1) | **1/1** (of 13) | **296.01s** | $0.0996 |
| [#9217](https://github.com/CUBRID/cubrid/pull/9217) | `go-deepseek-fast` | `err(1)` | 0 | 0/0 (of 1) | 0/0 (of 13) | 541.38s | $0.0205 |

#### 정성적 주요 발견
- **`go-glm-fast` (`glm-5.3-flash`)의 핵심 적중**:
  - **PR #9217** (`296s`): Greptile과 사람 리뷰어가 함께 지적한 `src/query/query_executor.c:14486`의 **`qexec_nl_batch_reset()` 실행 후 `batch->saved` 미정리(stale `DB_VALUE` 메모리 잔존)** 버그를 파일·라인까지 정확히 일치(±15라인 매칭)시켰고, `pgbuf_io_read_cnt` lock-wait 오인 증가 등 구조적 이슈도 짚었습니다.
  - **PR #9171** (`115.5s`): 실제 후속 커밋에서 수정된 `lockfree_transaction_reclaimable.hpp:98`의 stale 주석을 찾아냈습니다.
- **`go-qwen-fast` (`qwen3.8-flash`)의 심층 추적력**:
  - **PR #9171** (`476.5s`): 실제 후속 커밋(`51ce40e6d`)에 반영된 수정 사항 **2건**(`lockfree_transaction_reclaimable.hpp:98` 주석 불일치, `docs/build.md:14`의 옵션 검사 범위 과장)과 미사용 변수 `configure_dir`까지 포착했습니다.
  - **PR #9208** (`485.4s`): Greptile의 성능 코멘트와는 별개로, `query_manager.c:714` 미등록 트랜잭션의 UAF 위험 경로와 인접 함수 `qmgr_delete_query_entry`의 `tran_entry_p->mutex` 미해제 반환 결함을 추적했습니다.
- **`go-two-stage` (Stage 1 `glm-5.3-flash` → Stage 2 `kimi-k3.1-pro`)**:
  - **PR #9171**(3→0건), **PR #9181**(1→0건)에서 Stage 1의 오탐 후보를 Stage 2가 코드 근거로 반증해 제거했습니다. 다만 **PR #9208**에서는 Stage 2 출력이 스키마 검증(`exit_code: 4`)에서 탈락했습니다.
- **예상과 달랐던 점 (`deepseek` 계열의 과탐색 & 타임아웃)**:
  - `deepseek-v4-pro`는 `#9181`(30턴, 46회 툴 호출)과 `#9210`(53턴, 80회 툴 호출) 모두 결론(`yield`)을 내지 않고 계속 탐색하다 540초 제한에 걸렸습니다. `deepseek-v4.1-flash` 역시 `#9217`에서 300초·540초 모두 타임아웃(및 일시적 `503` 2회)이 발생했습니다.
  - 이는 API 장애가 아니라 `thinking: high` + `omp`에 하드 턴 상한이 없어 큰 C/C++ 코드베이스에서 끝없이 호출자를 파고드는 특성 때문입니다(`#9210`에서는 4개 프로필 전부 19~53턴 탐색 후 540초 초과).

### 4-3. Track 2 & Track 3 Live 검증 (`go-glm-fast`)

| 트랙 | 대상 | 상태 | 소요 시간 | 환산 단가 | 핵심 결과 |
|---|---|---|---:|---:|---|
| **Track 2** (`05-issue-reproducer`) | `score_reviews.py` 타임아웃 오인 파싱 버그 | `ok` (`exit 0`) | **100.62s** | $0.0120 | **`reproduced: true`** — `parse_stage_record()`의 `exit_code` 미검증 및 `agent_end` 내 유저 프롬프트 예시 JSON 역추적 원인을 정확히 찾고, 임시 재현 스크립트를 작성·실행해 `exit=42` 재현 출력과 수정 방향까지 도출 |
| **Track 3** (`04-repo-janitor`) | `omp-start` 저장소 위생 점검 | `ok` (`exit 0`) | **114.78s** | $0.0217 | **`has_patch: true`** — `04-repo-janitor/README.md`의 허용 툴 목록에 `lsp`가 누락된 문서-코드 불일치를 수정해 패치 생성 후 `py_compile` + `--self-test` 검증 완료. 인터페이스 변경 성격의 2건은 임의 수정하지 않고 `proposed_only`로 분리 보고 |

### 4-4. OpenCode Go ($10/월) 쿼터 실측

| 구간 | 5 Hour 사용량 | Weekly 사용량 | Monthly 사용량 | 비고 |
|---|---:|---:|---:|---|
| 배치 시작 전 (파일럿 4건+스모크 이후) | `12.0%` | `4.0%` | `2.0%` | 기준선 |
| Step 2 배치 12건 후 (`glm`/`qwen`/`two-stage`) | `16.0%` (`+4.0%p`) | `6.0%` (`+2.0%p`) | `3.0%` (`+1.0%p`) | **12건 전체에 월간 1%p만 소모** |
| `go-deepseek-pro` 2건 후 (`#9181`, `#9210`) | `30.0%` (`+14.0%p`) | `12.0%` (`+6.0%p`) | `6.0%` (`+3.0%p`) | 건당 5h 6~8% 소모 (2연속 타임아웃으로 조기 중단) |
| Track 2·3 완료 후 | `31.0%` (`+1.0%p`) | `12.0%` (`+0.0%p`) | `6.0%` (`+0.0%p`) | `go-glm-fast` 2건 |
| **`opencode` 비교 + `omp` 튜닝 A/B (5건) 후 (최종)** | **`32.0%`** (`+1.0%p`) | **`12.0%`** (`+0.0%p`) | **`6.0%`** (`+0.0%p`) | **잔여: 5h 68% / Weekly 88% / Monthly 94%** |

![OpenCode Go 누적 쿼터 소모 및 모델별 효율 비교](charts/02-quota-burn.png)

### 4-5. `omp` 튜닝 A/B 검증 (하드 턴 상한 `--max-turns 12` + `thinking` 조정)

기존 540초 타임아웃이 발생했던 PR × 프로필 조합 3건을 대상으로, `omp` 전용 확장(`omp_turn_budget.ts` — 12턴 도달 시 `read`/`grep`/`glob` 호출을 차단하고 `yield`만 허용)과 `--thinking low/medium`, `--timeout 300`을 적용해 A/B 비교했습니다.

| 대상 PR | 프로필 | Before (`thinking=high`, 540s) | After (`--max-turns 12`, 300s) | 턴 상한 확장 작동 | 변화 요약 |
|---|---|---|---|---|---|
| [#9208](https://github.com/CUBRID/cubrid/pull/9208) | `go-glm-fast` | `err(1)` · 541.6s (30턴) | **`ok` · 171.3s** (`thinking=low`, 13턴) | **작동 (12턴 차단 → 13턴 `yield`)** | **타임아웃 → 171초 완주 전환 (-68% 시간)** |
| [#9210](https://github.com/CUBRID/cubrid/pull/9210) | `go-glm-fast` | `err(1)` · 541.4s (22턴) | `err(1)` · 302.4s (`thinking=low`, 13턴) | **작동 (12턴 차단)** | 13턴 최종 `yield` 합성 중 300s 마감 초과 |
| [#9210](https://github.com/CUBRID/cubrid/pull/9210) | `go-qwen-fast` | `err(1)` · 541.7s (19턴) | `err(1)` · 301.7s (`thinking=medium`, 7턴) | 미도달 (7턴) | `qwen` 턴당 지연(~43s/턴)으로 12턴 전 시간 초과 |

- **검증된 효과**: `omp_turn_budget.ts` 확장은 실제로 탐색 턴을 12턴에서 끊고 `yield`로 전환시켰으며, **PR #9208에서는 541초 타임아웃을 171초 완주**로 바꿨습니다.
- **튜닝 시사점**: `300s` 예산에서 `--max-turns 12`는 마지막 합성 턴 여유가 빠듯하므로(`#9210`), `--timeout 420~540`을 유지한 채 **`--max-turns 8~10`**으로 줄이면 턴 상한 후 최종 `yield` 합성 시간을 안정적으로 확보할 수 있습니다.

---

## 5. 결과 의의

1. **구독 경제성 입증 ($10/월로 수백 회 이상 자동화 가능)**
   - `glm-5.3-flash`·`qwen3.8-flash`·`kimi-k3.1-pro` 조합은 12건의 CUBRID C/C++ PR 분석에 월간 쿼터의 1%만 소모했습니다. 반면 `deepseek-v4-pro`는 동일 작업에서 약 20배 가까이 쿼터를 소모하므로, **정액제 환경에서는 플래그십 1종을 무제한 탐색에 쓰기보다 빠르고 정밀한 탐색 모델을 고르는 것이 훨씬 유리**함을 데이터로 확인했습니다.
2. **하네스-모델 분리의 실효성 확보**
   - `core/omp_runner.py` 기반의 공통 러너와 JSON 스키마 규격 덕분에, 1줄 프로필 변경만으로 GLM·Qwen·Kimi·DeepSeek을 동일한 worktree 격리·보안 경계(`GH_TOKEN` 차단) 안에서 비교·교체할 수 있었습니다.
3. **엔진 C/C++ 코드베이스에서의 실질적 결함 탐지 및 도구 활용 능력 확인**
   - Track 1에서 실제 사람/Greptile 리뷰어 및 후속 커밋이 고친 버그와 문서 불일치를 실제로 잡아냈고, Track 2·Track 3에서는 읽기 전용 리뷰를 넘어 **재현 스크립트 작성·실행 검증(100초)**과 **안전한 위생 패치 + 테스트 검증(115초)**까지 자동 완주했습니다.
4. **병목의 정확한 규명(API 한계가 아닌 턴/예산 제어 문제)**
   - 타임아웃 실패는 모델 지능이나 API 속도보다 **`thinking: high` + 하드 턴 상한 부재**로 인해 모델이 확신을 가질 때까지 20~50턴 이상 탐색을 계속하는 구조에서 기인했습니다.

### 비용·경제성 비교 (Greptile · Claude CLI 대비, 공개 요금 기준 추정)

| 항목 | OpenCode Go (`omp` + `glm`/`qwen`) | Greptile | Claude CLI (Claude Code) |
|---|---|---|---|
| **공개 요금 기준** | **$10/월 정액** | **크레딧당 $1** (구 시트형 기준 월 ~$30/인) | **Pro $20 / Max $100 / Ultra $200/월** (API 종량 시 활성 개발자 평균 월 $150~$250) |
| **실효 건당 비용 (추정)** | **~$0.01~0.03/건** (12건 배치 = 월간 1% 소모 기준, 월 수백~1,000건 수준) | **$1+/PR** (리뷰 깊이에 따라 다중 크레딧) | 5시간·주간 롤링 쿼터 공유 (배치 자동화에 쓰면 대화형 한도 잠식) |
| **강점** | 압도적 가성비, 모델 자유 교체, 재현·위생 배치 무부담 | GitHub PR 자동 연동·인라인 스레드·재리뷰 대화·무관리 운영 | 복잡한 C/C++ 설계 판단·대규모 구현·대화형 디버깅 최상위 품질 |
| **한계** | 턴 상한 튜닝·GitHub 연동 직접 관리 필요 | PR 리뷰 전용, 반복 재실행·교차 검증 시 크레딧 누적 | 고비용($100~$200/월), 단순 반복 자동화에 쓰기엔 비용 비효율 |

![기존 도구 대비 비용 및 역할 계층 비교](charts/03-cost-comparison.png)

- **Greptile 대비 (사전 점검 · 보완 계층)**: 단순 건당 리뷰 원가는 약 20~100배 저렴하지만, Greptile이 제공하는 GitHub 인라인 스레드·재리뷰 자동화 UX를 즉시 대체하기보다는 **PR 등록 전 로컬 사전 점검이나 다중 모델 교차 검증으로 불필요한 Greptile 재리뷰 크레딧 소모를 줄이는 역할**이 가장 현실적입니다.
- **Claude CLI 대비 (반복 작업 오프로드 계층)**: Claude Max($100/월)의 1/10, Ultra($200/월)의 1/20 비용으로 **이슈 로그 자동 재현(Track 2), 야간 저장소 위생 패치(Track 3), 1차 PR 스캔** 같은 백그라운드 배치를 처리해, 비싼 Claude 쿼터를 고난도 아키텍처 설계·구현·최종 리뷰에 온전히 보존할 수 있습니다.

> *주: Greptile 및 Claude Code 요금은 공식 공개 요금 기준의 보수적 추정치이며, 실제 팀/기업 계약 단가에 따라 달라질 수 있습니다.*

---

## 6. 결론

### 실무 프로필 추천 매트릭스

| 용도 | 추천 프로필 (모델) | 선정 근거 |
|---|---|---|
| **기본 자동화 / PR 1차 리뷰 / Track 2·3** | **`go-glm-fast`** (`glm-5.3-flash`) | 가장 빠름(100~296s), 쿼터 소모 최소, PR #9217 핵심 결함(Greptile/사람 일치) 적중, Track 2·3 모두 100초대 완주 |
| **복잡한 C/C++ 심층 추적 / 대안 교차 점검** | **`go-qwen-fast`** (`qwen3.8-flash`) | 476~485s로 느리지만 호출자/문서-코드 불일치 추적 깊이가 가장 뛰어남(#9171 후속 커밋 2건, #9208 UAF/mutex 누수 포착) |
| **거짓양성 필터링이 필요한 리뷰** | **`go-two-stage`** (`glm-5.3-flash` → `kimi-k3.1-pro`) | Stage 2 반증 검증으로 오탐 억제에 효과적. 단, Stage 2 스키마 검증 실패(`exit 4`) 방지 보완 필요 |
| **장기 무제한 턴 탐색 비추천** | `go-deepseek-pro`, `go-deepseek-fast` | 540s 타임아웃 빈발 및 `pro`의 높은 쿼터 소모(건당 5h 6~8%) |

### 다음 개선 및 확장 제안
1. **턴 상한 & `thinking` 튜닝 고도화**: 구현한 `omp_turn_budget.ts` (`--max-turns`)와 `--thinking` 조합을 실전 적용할 때는 `--timeout 420~540` 유지 상태에서 **`--max-turns 8~10`**으로 설정해 마지막 `yield` 합성 시간을 넉넉히 남기는 것이 안정적입니다.
2. **Track 2 · Track 3 실전 도입**: Track 2(테스트/CI 로그 재현기)와 Track 3(개인 CLI/문서 저장소 야간 위생 패치)는 `go-glm-fast` 기준으로 2분 이내, 쿼터 부담 0%p대에 안정적으로 동작하므로 즉시 실사용 단계로 올릴 수 있습니다.
