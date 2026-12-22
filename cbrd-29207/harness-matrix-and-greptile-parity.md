# 4-하네스 성능 매트릭스 (`codex`·`pi`·`omp`·`opencode`) 및 Greptile·Claude (5.5/5.6) 동등성 심층 벤치마크

- **작성 일자**: 2026-12-22 (Asia/Seoul)
- **상위 JIRA EPIC**: [CBRD-29207](https://jira.cubrid.org/browse/CBRD-29207)
- **경영진 요약서**: [cto-brief-opencode-go-roi.md](cto-brief-opencode-go-roi.md)
- **이전 보고서**: [opencode-go-experiment-report.md](opencode-go-experiment-report.md) · [opencode-vs-omp-survey.md](opencode-vs-omp-survey.md) · [opencode-go-harness-candidates.md](opencode-go-harness-candidates.md)

---

## TL;DR

1. **4-하네스 성능 매트릭스 1위 — `pi` (`1.11.0`)**: 동일 모델(`glm-5.3-flash`) · 동일 조건(`thinking=low`, `max_turns=10`)으로 공개 `CUBRID/cubrid` PR 5건을 리뷰한 결과, **`pi`가 5/5 완주(100%), 평균 100.31초(중앙값 87.24초), 1턴 입력 1,496토큰(프로브 기준, `omp`의 1/3.3), 리스트 단가 `$0.0107/PR`, Greptile 의미 적중 3.5/6**으로 4개 하네스 중 종합 1위를 차지했습니다.
2. **`codex` (`0.179.0`)의 결정적 실전 제약**: 네이티브 Rust 부팅(`18.47 ms`)은 가장 빠르지만, OpenCode Go 경유 시 **`--output-schema`를 켜면 첫 턴에 도구 호출 0회로 즉시 JSON을 뱉고 종료**하는 비호환이 확인됐습니다. `--no-schema`로 우회해도 네이티브 턴 상한이 없어 `#9205`에서 390초 타임아웃이 발생했습니다.
3. **Greptile · Claude Code (5.5 vs 5.6) · OpenCode Go 정밀 결함 탐지력**:
   - **Claude 5.5 → 5.6 세대 도약**: 동일 조건에서 **Claude 5.5**는 탐색 턴 부족(`1~15턴`)으로 `Opus 5.5` **1.0/6**(`$0.731/PR`), `Sonnet 5.5` **0.5/6**(`$0.109/PR`)에 그쳤으나, **Claude 5.6**은 심층 탐색(`144~195턴`)을 수행하며 **`Sonnet 5.6` 5.0/6 (`$0.899/PR`) · `Opus 5.6` 4.0/6 (`$1.551/PR`)**으로 Greptile(`6.0/6`)에 근접하는 정밀도를 실증했습니다.
   - **OpenCode Go 포지션**: **`pi + Union(glm-5.3-flash + glm-5.4)` 조합은 `$0.176/PR` 리스트 단가(Go 정액 `$10/월` 내 추가금 `$0`)로 `4.5/6`**을 기록해 `Opus 5.6`(`4.0/6`)과 대등하고 `Sonnet 5.6`(`5.0/6`) 바로 아래에 위치했습니다. **`pi + glm-5.3-flash`** 단일 실행은 **`$0.011/PR`로 `3.5/6`**입니다.
   - **쿼터 격차**: 플래그십(`glm-5.4`, `qwen4-max`)은 PR 5건당 5시간 쿼터의 **27~29%p**(월간 **5~6%p**)를 소모하는 반면, `glm-5.3-flash`는 PR 20건 + JIRA 90건에 **5시간 쿼터 14%p**(월간 **3%p**)만 소모해 처리량 격차가 약 8배 큽니다.
4. **단순·반복 작업 (공개 CBRD JIRA 중복 이슈 판별 30건 실측 — 5.5·5.6·Go 전원 비교)**:
   - **`glm-5.3-flash`**가 **정확도 0.733 · F1 0.692 · 텍스트 판별 가능 중복 9/9(100%) · 중앙 지연 2.67초 · 1,000건당 `$0.29`**로 **`claude-opus-5-6`(F1 0.696, `$42.18/1k`, 7/9)·`claude-sonnet-5-6`(F1 0.636, `$25.60/1k`, 7/9)·`claude-sonnet-5-5`(F1 0.609, `$21.09/1k`, 7/9) 대비 73~145배 저렴하면서 F1 동급·우위**를 유지했습니다. **`glm-5.4`**는 오탐 0건(**Precision 1.000**, Acc 0.767, F1 0.696, `$8.36/1k`)으로 `Opus 5.6`과 정확도·F1이 동률이며 비용은 약 5배 저렴합니다.

---

## 1. 실험 설계 및 격리 원칙

- **대상 공개 PR 5건** (`CUBRID/cubrid` 머지 완료 PR, 1차 리뷰 스냅샷 `review_round1_sha` 기준 detached worktree, `GH_TOKEN`/`GITHUB_TOKEN` 제거):
  - [#9179](https://github.com/CUBRID/cubrid/pull/9179): HA `restoreslave` 복사 로그 경로 검증 (`util_sa.c`, Greptile P1 1건 + Human 3건)
  - [#9181](https://github.com/CUBRID/cubrid/pull/9181): 옵티마이저 `orderby_num()` 리라이트 (`query_rewrite_select.c`, Greptile P1 1위치/2코멘트 + Human 4건)
  - [#9193](https://github.com/CUBRID/cubrid/pull/9193): `DISK_SIZE()` 외부 조인 및 인덱스 가시성 (`semantic_check.c` P1 + `query_graph.c` P2, Greptile 2건 + Human 8건)
  - [#9205](https://github.com/CUBRID/cubrid/pull/9205): 경합 락 소유자 동시성 슬롯 우회 (`lock_manager.c`, Greptile P1 1건 + Human 5건)
  - [#9217](https://github.com/CUBRID/cubrid/pull/9217): 배치 NL 조인 (`query_executor.c`, Greptile P2 1건 + Human 13건)
- **4개 실험 트랙**:
  - **Experiment A (4-하네스 매트릭스, 20건)**: `codex 0.179.0` · `pi 1.11.0` · `omp 19.7.0` · `opencode v2.5.1` (`glm-5.3-flash`, `--thinking low`, `max_turns=10`, 읽기 전용) + 부팅 지연 + 2-파일 제어 프로브.
  - **Experiment B (Greptile 동등성 심층 탐색, `pi` 기준 20건)**: Lever 1 플래그십(`glm-5.4`, `qwen4-max`, `thinking=high`) + Lever 2 심층 감사 프롬프트(`stage1_deep_audit.md`) 적용 (`glm-5.3-flash`, `glm-5.4`). *(5시간 쿼터가 75% 안전 가드(실측 98.0%)에 도달해 Lever 3 `kimi-k3.1-pro` Stage 2 실행은 생략하고 `flash + glm-5.4` 합집합으로 분석 평가함.)*
  - **Experiment C (20건: Claude 5.5 10건 + Claude 5.6 10건)**: Claude Code `2.1.354` (`claude-sonnet-5-5`, `claude-opus-5-5`, `claude-sonnet-5-6`, `claude-opus-5-6`, `--tools Read,Grep,Glob --strict-mcp-config`, 동일 5 PR).
  - **Experiment D (180호출: Go/5.5 120호출 + Claude 5.6 60호출)**: 공개 `jira.cubrid.org` CBRD 30건(`duplicate_link` 15건 + `cubrid-jira-dup` Hard Negative 15건) 대상 `glm-5.3-flash`, `qwen3.8-flash`, `glm-5.4`, `claude-sonnet-5-5`, `claude-sonnet-5-6`, `claude-opus-5-6` 비교.

---

## 2. Experiment A — 4-하네스 성능 매트릭스 (`codex` / `pi` / `omp` / `opencode`)

![4-하네스 성능 매트릭스: 부팅 · 토큰 · 프로브 · CUBRID PR 리뷰 속도](charts/07-4harness-overhead-and-speed.png)

### 2-1. 무비용 부팅 & 2-파일 제어 프로브 (`glm-5.3-flash`, `--thinking low`)

| 하네스 (버전 · 런타임) | 부팅 중앙값 (`--version`) | 프로브 시간 | 프로브 턴 | 1턴 입력 토큰 | 미캐시 입력 | 캐시 읽기 | 캐시 적중률 | 출력 토큰 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **`pi` (`1.11.0`, Node.js)** | 391.95 ms | 8.33s | 3 | **1,496** | **6,112** | 4,480 | 42.3% | 620 |
| **`opencode` (`v2.5.1` clean, ELF)** | 136.15 ms | **7.47s** | 2 | 2,104 | 6,736 | 1,120 | 14.3% | **48** |
| **`omp` (`19.7.0` clean, Bun)** | 1,620.21 ms | 14.85s | 3 | 4,961 | 9,393 | 10,080 | 51.8% | 679 |
| **`codex` (`0.179.0`, Rust)** | **18.47 ms** | 2.25s* | 1* | 8,088 | 8,088 | 0 | 0.0% | 17 |

- **`pi` vs `omp` 오버헤드 원인 규명**: `omp`가 `pi`의 포크임에도 1턴 입력 토큰이 **4,961 vs 1,496(3.3배)**, 콜드 부트가 **1,620ms vs 392ms(4.1배)** 더 무거웠습니다. 즉, `omp`의 오버헤드는 `pi` 코어가 아니라 `omp`의 확장 시스템 프롬프트·Bun 번들·`yield` 스키마 검증 계층에서 발생함이 입증됐습니다.
- **`codex` + `--output-schema` 호환 결함**: `*` 프로브 및 PR #9179 실전 테스트에서 `codex`에 `--output-schema`(`wire_api = "responses"`)를 켜면 `glm-5.3-flash`가 **도구를 단 1회도 호출하지 않고(`0 command_executions`, `7.58s`) 1턴 만에 빈 JSON을 반환**했습니다. 따라서 본 매트릭스의 `codex` 5-PR 측정은 `--no-schema` 모드로 수행했습니다.

### 2-2. Track 1 CUBRID 5개 PR 매트릭스 (`glm-5.3-flash`, `thinking=low`, `max_turns=10`)

| 하네스 | 완주 / 타임아웃 | 평균 시간 | 중앙값 | 총 시간 | 평균 1턴 입력 | 총 Findings | 문법 Greptile (파일/라인 PR) | **의미 Greptile 적중 (`X/6`)** | 리스트 단가 (`$/PR`) |
|---|---|---:|---:|---:|---:|---:|---|---|---:|
| **`pi` (`1.11.0`)** | **5 / 5** (`0`) | **100.31s** | **87.24s** | **501.56s** | **6,300** | 17 | 5/5 · 5/5 | **3.5 / 6** (3정확+1부분) | **$0.0107** |
| **`omp` (`19.7.0`)** | **5 / 5** (`0`) | 116.03s | 93.62s | 580.13s | 10,694 | 12 | 5/5 · 4/5 | 3.0 / 6 (3정확) | $0.0139 |
| **`opencode` (`v2.5.1` clean)** | **5 / 5** (`0`) | 135.94s | 88.64s | 679.68s | 7,530 | 11 | 3/5 · 2/5 | 2.0 / 6 (2정확) | Go $0 |
| **`codex` (`0.179.0` no-schema)** | 4 / 5 (`1`) | 235.43s | 194.83s | 1,177.16s | *누적 1.96M** | 5 | 1/5 · 0/5 | 1.0 / 6 (1정확) | Go $0 |

> *주: `codex exec --json`은 여러 번의 셸 도구 호출(`20~59회`)을 단일 `turn.completed` 이벤트로 합산 보고하므로, 5개 PR 중 완주 4건의 세션 누적 입력 토큰(960K~4.54M)이 1턴 항목에 집계됩니다. 또한 `codex`는 전용 `read`/`grep`/`glob` 툴 대신 셸 명령에만 의존하고 네이티브 턴 상한이 없어 `#9205`에서 `390.06s` 타임아웃이 발생했습니다.*

---

## 3. Experiment B & C — Greptile · Claude Code (5.5 / 5.6) 동등성 심층 감사

![Greptile · Claude Code (5.5/5.6) · OpenCode Go 정밀 결함 탐지력 vs 비용](charts/08-greptile-claude-opencode-parity.png)

### 3-1. 왜 단순 라인 매칭(`±15L`)이 아니라 의미 기반 감사(Semantic Audit)가 필요한가?
Experiment C(`exp_c_claude/notes.md`, `exp_c_claude56/notes.md`)와 Experiment A 검증 과정에서 `score_reviews.py`의 `±15L` 일치만으로는 두 가지 왜곡이 발생함을 확인했습니다.
1. **좌표 이동으로 인한 과소평가**: 예컨대 `#9193`에서 `*checked = s`는 round-1 스냅샷 기준 `17336`행인데, Greptile 코멘트는 최종 HEAD 기준 `17468`행에 매핑돼 있어 정확히 같은 버그를 잡아도 `±15L`이 0으로 집계됩니다. (Opus 5.5 `7792`행, `pi` `17334`행, Claude 5.6 `17333`행)
2. **인접 오탐/다른 버그로 인한 과대평가**: `#9179`에서 `pi`/`omp`/`opencode`는 `util_sa.c:4690~4707`에서 `er_set` 누락 등을 지적했는데, 라인상 `4699`와 가까워 `±15L`이 1로 잡혔지만 실제로는 Greptile이 지적한 "`realpath()`가 일반 파일에도 성공해 디렉터리 검사를 우회하는 버그"와 다른 이슈였습니다. 반대로 **`Claude Sonnet 5.6`만이 `util_sa.c:4698`에서 `realpath()` 일반 파일 우회 메커니즘을 정확히 포착**했습니다.

따라서 아래 표와 히트맵은 **실제 지적 내용과 코드 원인을 1건씩 대조한 의미 기반 판정**입니다.

![Greptile P1/P2 6대 결함 × 13개 구성 정밀 적중 히트맵](charts/09-greptile-bug-heatmap.png)

### 3-2. 전체 구성별 정량·의미 비교표 (5개 PR, Greptile P1/P2 6건 기준)

| 구성 (하네스 · 모델 · 프롬프트) | 완주 | 평균 시간 | Findings 수 | 의미 Greptile (`X/6`) | PR당 리스트 단가 | 5h 쿼터 소모 (5PR) | 비고 |
|---|---:|---:|---:|---:|---:|---:|---|
| **Greptile (기준선)** | 5/5 | - | 7 | **6.0 / 6** | **$1.00+** | - | 사람 후속 수정까지 이끈 6대 핵심 결함 |
| **`Claude Sonnet 5.6`** (`Read,Grep,Glob`) | 5/5 | 201.0s | 12 | **5.0 / 6** (5정확) | $0.8985 | - | **`#9179`·`#9205` 최초 정확 적중** + `#9217` Human 지적(`sq->b.skip`) 포착 (`195턴`) |
| **`pi` + Union(`flash` + `glm-5.4`)** | 5/5 | - | 26 (합집합) | **4.5 / 6** (4정확+1부분) | $0.1757 | ~32.5%p | 최저가 고성능 조합 (`#9181`, `#9193-1/2`, `#9217` + `#9205`부분) |
| **`Claude Opus 5.6`** (`Read,Grep,Glob`) | 5/5 | 110.3s | 8 | **4.0 / 6** (4정확) | $1.5511 | - | `#9181`, `#9193-1/2`, `#9205` 정확 + `#9217` Human(`sq->b.skip`), `#9179` 0건 (`144턴`) |
| **`pi` + `glm-5.3-flash` (std, low)** | 5/5 | 100.3s | 17 | **3.5 / 6** (3정확+1부분) | **$0.0107** | **~3.5%p** | **가성비 1위** (`#9181`, `#9193-1`, `#9217` 정확 + `#9205` 부분) |
| **`omp` + `glm-5.3-flash` (std, low)** | 5/5 | 116.0s | 12 | 3.0 / 6 (3정확) | $0.0139 | ~3.5%p | `--output-schema` 덕에 `pi`보다 노이즈 적음(12 vs 17) |
| **`opencode` clean + `glm-5.3-flash`** | 5/5 | 135.9s | 11 | 2.0 / 6 (2정확) | Go $0 | ~3.5%p | `#9193`, `#9205` 미탐 |
| **`pi` + `glm-5.4` (std, high)** | 5/5 | 201.7s | 9 | 2.0 / 6 (2정확) | $0.1650 | **+29.0%p** | **`#9193-G1` 및 `G2`(함수인덱스 이중차감) 동시 적중** |
| **`pi` + `glm-5.4` (deep_audit, high)** | 5/5 | 199.3s | **6** | 1.5 / 6 (1정확+1부분) | $0.1618 | **+27.0%p** | 노이즈 최저(6건), `#9181 WITH ROLLUP`·`#9205:5133` 등 고신호 |
| **`pi` + `qwen4-max` (std, high)** | 5/5 | 231.6s | 8 | 1.0 / 6 (1정확) | $0.1649 | +27.0%p | `glm-5.4` 대비 속도 느리고 적중 낮음 |
| **`codex` + `glm-5.3-flash` (no-schema)** | 4/5 | 235.4s | 5 | 1.0 / 6 (1정확) | Go $0 | ~3.5%p | `#9205` 타임아웃, `#9179`/`#9181` 0건 |
| **`Claude Opus 5.5`** (`Read,Grep,Glob`) | 5/5 | 91.8s | 5 | 1.0 / 6 (1정확) | $0.7309 | - | `#9193-G1`만 정확, `#9217` 35턴($1.54) 소모 후 0건 |
| **`Claude Sonnet 5.5`** (`Read,Grep,Glob`) | 5/5 | **16.4s** | 4 | 0.5 / 6 (1부분) | $0.1091 | - | `#9217` 부분(`14470` "risk"), `#9181`/`#9193` 미탐 (`15턴`) |
| **`pi` + `glm-5.3-flash` (`deep_audit`)** | 3/5 | 327.6s | 4 | 0.0 / 6 | $0.0218 | +1.0%p | 무거운 체크리스트로 `#9181`·`#9217` 450s 타임아웃 |

### 3-3. 심층 분석에서 드러난 핵심 인사이트 4가지
1. **Claude 5.5 → 5.6의 정밀도 도약과 비용 구조**: `Claude Opus 5.5`(`1.0/6`)·`Sonnet 5.5`(`0.5/6`)는 1회 패스에서 탐색 턴이 짧아(`15~82턴`) 핵심 결함을 대거 놓쳤으나, **Claude 5.6은 호출 스캐닝 깊이가 대폭 증가(`Sonnet 5.6` 195턴 / `Opus 5.6` 144턴)**하면서 **`Sonnet 5.6` `5.0/6` (`$0.899/PR`), `Opus 5.6` `4.0/6` (`$1.551/PR`)**을 기록해 Greptile(`6.0/6`) 턱밑까지 도달했습니다. 특히 `#9217`에서는 두 모델 모두 Human 리뷰어가 지적한 `sq->b.skip` 데드코드(`16313`/`16676`)까지 정확히 짚어냈습니다(단, Greptile이 지적한 `14486` `saved` 메모리 잔존은 `seen` 해시 문제로 빗겨가 미탐).
2. **Greptile과의 잔여 격차 및 도메인 엣지 케이스 (`#9179`, `#9205`, `#9217`)**:
   - `#9179`(`realpath()`가 일반 파일 통과)와 `#9205`(`lock_grant_blocked_waiter_partial()` 누락)은 **OpenCode Go 및 Claude 5.5 전 모델이 놓친 반면 Claude Sonnet 5.6(`#9179`, `#9205`)과 Opus 5.6(`#9205`)은 정확히 잡아냈습니다**.
   - 다만 `pi + Union(flash + glm-5.4)`는 Claude 5.6이 놓친 `#9217 saved` 누수를 정확히 잡아 **Claude 5.6과 OpenCode Go의 강점이 상호 보완적**임이 확인됐습니다.
   - 또한 **`#9205`의 `lock_manager.c:5134` (블로킹 락 컨버터 자기 자신을 waited-for 표시)와 `thread_entry.cpp:797`** 등은 Claude 5.5·5.6과 OpenCode Go가 일관되게 지목한 유효 의심 지점입니다.
3. **`stage1_deep_audit.md` 프롬프트의 양면성**: 플래그십(`glm-5.4`)에서는 Findings를 9→6건으로 정제해 신호 대 잡음비를 높였으나, `glm-5.3-flash`에서는 4대 교차 검증을 다 돌리려다 `#9181`·`#9217`이 450초 타임아웃에 걸려 역효과가 났습니다. **Flash 모델에는 간결한 6~10턴 탐색 프롬프트(`stage1_explore.md`)가 훨씬 유리**합니다.
4. **OpenCode Go 쿼터 벽(Quota Ceiling)**: `glm-5.3-flash`는 5시간 창당 **약 140건/계정** 처리 가능한 반면, `glm-5.4`/`qwen4-max`는 5건에 27~29%p를 쓰므로 **5시간 창당 ~17건/계정**이 상한입니다.

---

## 4. Experiment D — 공개 CBRD JIRA 중복 이슈 판별 (30건 실측)

![Experiment D: 공개 CBRD JIRA 중복 이슈 판별 (30건) 성능 vs 비용](charts/10-jira-dup-cost-accuracy.png)

공개 `jira.cubrid.org` CBRD 코퍼스([cubrid-jira-duplicate](https://github.com/vimkim/cubrid-jira-duplicate) gold-pairs-v2 및 로컬 인덱스)에서 실제 Duplicate 링크 15건 + `cubrid-jira-dup` 최상위 Hard Negative 15건 = **30건**을 구성해 도구 호출 없이 1회 판별시켰습니다.

| 모델 | Accuracy | Precision | Recall | F1 | TP / FP / TN / FN | 텍스트 9건 | 중앙 지연 | 총 토큰 | 총 리스트 단가 | **1,000건당 단가** |
|---|---:|---:|---:|---:|---|---:|---:|---:|---:|---:|
| **`glm-5.3-flash`** (Go) | 0.733 | 0.818 | **0.600** | 0.692 | 9 / 2 / 13 / 6 | **9 / 9** | **2.67s** | **48,671** | **$0.0086** | **$0.29** |
| **`glm-5.4`** (Go) | **0.767** | **1.000** | 0.533 | **0.696** | 8 / 0 / 15 / 7 | 8 / 9 | 10.57s | 87,554 | $0.2507 | $8.36 |
| **`claude-opus-5-6`** | **0.767** | **1.000** | 0.533 | **0.696** | 8 / 0 / 15 / 7 | 7 / 9 *(+P01)* | 3.76s | 204,743 | $1.2654 | **$42.18** |
| **`claude-sonnet-5-6`** | 0.733 | **1.000** | 0.467 | 0.636 | 7 / 0 / 15 / 8 | 7 / 9 | 5.64s | 227,842 | $0.7679 | $25.60 |
| **`claude-sonnet-5-5`** | 0.700 | 0.875 | 0.467 | 0.609 | 7 / 1 / 14 / 8 | 7 / 9 | 4.29s | 194,273 | $0.6328 | $21.09 |
| **`qwen3.8-flash`** (Go) | 0.633 | **1.000** | 0.267 | 0.421 | 4 / 0 / 15 / 11 | 4 / 9 | 10.13s | 87,992 | $0.0280 | $0.93 |

- **한계 및 공정 해석**: 양성 15건 중 **6건(P01, P05, P08, P09, P12, P15)** 은 대부분 사후 코멘트에만 원인이 적혀 있어 5개 모델이 모두 놓쳤습니다(유일하게 `claude-opus-5-6`만 `P01` `CBRD-28432/28431`을 추가 적중). 본문 기반 판별 가능 9건 기준 재현율은 **`glm-5.3-flash` 9/9 (100%) > `glm-5.4` 8/9 > `claude-opus-5-6`·`sonnet-5-6`·`sonnet-5-5` 모두 7/9 > `qwen3.8-flash` 4/9**입니다.
- **비용 격차 (5.6에서도 역전 없음)**: Claude 5.6이 오탐(FP)을 0건으로 없애며 정밀도 1.000을 달성했지만, **`glm-5.4`(`F1 0.696`, `$8.36/1k`)와 `Opus 5.6`(`F1 0.696`, `$42.18/1k`)의 F1이 동일**하며 **`glm-5.3-flash`(`F1 0.692`, `$0.29/1k`) 대비 `Sonnet 5.6`은 88배, `Opus 5.6`은 145배 고가**입니다(Claude CLI 시스템 프롬프트/캐시 쓰기 포함).
- **운영 약관 주의**: OpenCode Go 문서상 Go 구독은 코딩 에이전트 트래픽용이므로, 대량 비코딩 JIRA 배치에 연동할 때는 OpenRouter/Zen 종량 API(`$0.29/1k` 리스트 단가 그대로 매우 저렴)로 분리하는 것이 안전합니다.

---

## 5. 종합 권고 아키텍처

1. **하네스 표준**:
   - **일상 자동화·PR 1차 스캔·경량 배치**: **`pi` (`1.11.0`)** + `pi_turn_budget.ts` + `--no-approve` (`omp` 대비 3.3배 가볍고 14% 빠름).
   - **엄격한 `--output-schema`가 필수인 CI 파이프라인**: **`omp` (`19.7.0`)**.
   - **`codex` (`0.179.0`)**: OpenCode Go와는 `--output-schema` 비호환 및 턴 상한 부재로 비추천(Codex 자체 모델/OpenAI 구독 전용으로 유지).
2. **모델·도구 계층화 (Tiered Offload)**:
   - **Layer 1 (무료/초저가 반복 작업)**: `cubrid-jira-dup`(로컬 임베딩 $0) 상위 후보 + `glm-5.3-flash` 2차 판정(`$0.29/1k` 종량 또는 Go) / 야간 위생·로그 재현.
   - **Layer 2 (PR 사전 점검)**: `pi` + `glm-5.3-flash`(`$0.011/PR`, 5h 0.7%p) + 필요 시 `glm-5.4` 교차 실행으로 Greptile 크레딧 소모 전 1차 결함 제거.
   - **Layer 3 (최종 게이트)**: 기존 Greptile(`$1+/PR`, 6/6) 또는 **Claude Code 5.6(`Sonnet 5.6` `5.0/6`, `$0.899/PR`)** + 사람 리뷰어의 핵심 설계 판단에 집중.
