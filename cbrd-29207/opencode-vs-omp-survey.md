# `opencode` vs `omp` 하네스 심층 비교 및 공정 벤치마크 서베이

- **분석 일자**: 2026-12-21 (Asia/Seoul)
- **상위 JIRA EPIC**: [CBRD-29207](https://jira.cubrid.org/browse/CBRD-29207)
- **직전 보고서 (OpenCode Go 모델 평가)**: [opencode-go-experiment-report.md](opencode-go-experiment-report.md)
- **검증 하네스 버전**: `opencode v2.5.1` (`oh-my-openagent v5.1.164`) vs `omp v19.7.0` (`@oh-my-pi/pi-coding-agent`)

---

## TL;DR

- **기존 비교의 한계 교정**: 앞선 1차 보고서([opencode-go-experiment-report.md](opencode-go-experiment-report.md))에서는 `opencode`가 기본 설정의 `oh-my-opencode` 플러그인을 함께 로드하고 `opencode-go/` 대신 `opencode/` 경로로 라우팅되면서 **1턴당 26K~31K 토큰 오버헤드**가 발생해 `omp` 대비 불리하게 측정되었습니다.
- **격리(`--opencode-clean`) 후 공정 대결 결과**: `XDG_CONFIG_HOME` 격리 + `"plugin": []` + 네이티브 `agent.steps` 및 `permission` 제어를 적용하고 `opencode-go/` 구독 레인을 그대로 유지하자 **완주율 10/10 (100%)**을 달성했고, **동일 모델·동일 `thinking`·동일 10턴 상한 조건 6개 쌍 중 5개 쌍에서 `opencode`가 `omp`보다 더 빨랐습니다**(PR #9217 **-34%**, Track 2 이슈 재현 **-54%**, Track 3 위생 패치 **-21%**).
- **서로 다른 강점과 역할 분담 (단일 승자 없음)**:
  - **`omp` (CI·배치 자동화 가드레일 특화)**: `--output-schema`로 JSON 스키마를 런타임에서 강제하고, `--max-time` / `--max-cost` 예산 상한 및 `--no-extensions --no-skills --no-rules` 1줄 CLI 격리, 내장 `ast_edit`·`debug`(DAP)·`security_scan`·`omp usage` 쿼터 모니터링을 제공합니다.
  - **`opencode` (상주 서비스·대화형·경량 스텝 제어 특화)**: 239MB 네이티브 ELF + 상주 데몬(`opencode service`, warm 107ms) + Web/API(`serve`) + MCP/플러그인 생태계를 제공하며, 플러그인을 걷어낸 Clean 모드에서는 **1턴 기본 프롬프트가 2,105 토큰**으로 `omp`(4,939 토큰)보다 가볍고 **네이티브 `agent.steps`로 추가 에러 턴 없이 정확히 지정 스텝에서 종료**됩니다.
- **실측 쿼터 영향**: 프로브 4회 + Head-to-Head 본 실험 10회(Track 1 8건 + Track 2·3 2건)를 모두 수행한 뒤에도 OpenCode Go 월간 구독 쿼터는 **6.0% 유지(+0.0%p)**, 주간 쿼터는 **12.0% → 13.0%(+1.0%p)**만 증가했습니다.

---

## 1. 서베이 배경 및 목적

직전 실험([CBRD-29207](https://jira.cubrid.org/browse/CBRD-29207) / [CBRD-29208](https://jira.cubrid.org/browse/CBRD-29208))은 OpenCode Go($10/월) 구독 위에서 어떤 **모델**(`glm-5.3-flash`, `qwen3.8-flash`, `kimi-k3.1-pro`, `deepseek-v4-pro`)이 유효한지에 초점을 맞췄고, 대부분의 실행을 `omp` 하네스로 수행했습니다. 당시 `opencode`는 2건(#9171, #9217)만 비교했는데, PR #9217에서 570초 타임아웃이 발생해 `opencode`가 본래 느린 것인지 설정/플러그인 오버헤드 때문인지 분리 검증할 필요가 있었습니다.

본 서베이는 다음 4가지를 실측 코드·로그로 규명합니다.
1. `opencode` v2.5.1과 `omp` v19.7.0의 **런타임 아키텍처·기능·확장 모델 차이**
2. 무비용(Zero-LLM) **바이너리 부팅/초기화 지연시간**과 **플러그인 유무에 따른 1턴 토큰 오버헤드**
3. `opencode-go/` vs `opencode/` **프로바이더 라우팅 및 KV 캐시 동작 차이**
4. 동일 모델·동일 `thinking`·동일 10턴 상한·동일 도구 권한으로 맞춘 **Track 1(CUBRID PR 리뷰)·Track 2(이슈 재현)·Track 3(레포 위생) 공정 1:1 대결**

---

## 2. 아키텍처 및 기능 정적 비교

| 비교 항목 | `omp` (`v19.7.0`) | `opencode` (`v2.5.1`) |
|---|---|---|
| **구현·배포 형태** | Bun 스크립트 (`cli.js`, 21 MB) · 단일 프로세스 직접 실행 | 네이티브 ELF64 바이너리 (`239 MB`) · 클라이언트-서버 구조 |
| **백그라운드 데몬** | 없음 (세션마다 새로 기동; `collab`/`ps`는 세션 보조) | `opencode service` 상주 서버 (`127.0.0.1:49374`), `--standalone` 시 호출마다 `serve --stdio` 기동 |
| **로컬 상태 저장소** | `~/.omp/agent/agent.db` (184 KB) + JSONL 세션 | `~/.local/share/opencode/opencode.db` (SQLite, 63 MB) |
| **격리 제어 방식** | CLI 플래그(`--no-extensions --no-skills --no-rules --no-context-files --no-session`) | `XDG_CONFIG_HOME` 분리 + `OPENCODE_CONFIG_CONTENT='{"plugin":[]}'` (CLI 플래그 단독 비활성화 없음) |
| **도구 권한 제한** | `--tools read,grep,glob,lsp` (허용 목록 화이트리스트) | 커스텀 에이전트 `permission` 맵 (`{"*":"deny","read":"allow",...}`) |
| **턴 / 스텝 상한** | 내장 플래그 없음 → TS 확장(`omp_turn_budget.ts`)으로 도구 차단 후 `yield` 유도 | 에이전트 네이티브 `steps: N` 지원 (N번째 스텝 진입 시 도구를 끄고 최종 텍스트 응답 유도) |
| **시간 / 비용 가드레일** | `--max-time <sec>`, `--max-cost <usd>`, `--warn-cost <usd>` 내장 | CLI 플래그 없음 (외부 프로세스 timeout 필요, 구독/API 비용은 `stats` 조회) |
| **구조화 JSON 강제** | `--output-schema <file>` + `--output-schema-mode strict\|permissive` (`yield` 툴) | 미지원 (프롬프트 지시 및 `--format json` NDJSON 스트림 파싱 의존) |
| **Thinking 제어** | `--thinking off\|minimal\|low\|medium\|high\|xhigh\|max` | 모델 셀렉터 접미사 `provider/model#<variant>` (`#low`, `#medium`, `#high`) |
| **내장 개발·진단 도구** | `ast_edit`, `ast_grep`, `debug`(DAP), `eval`, `task/wait`, `security_scan`, `checkpoint/rewind` | 기본 파일/검색/셸 툴 + `plugin`(`oh-my-openagent`)·`mcp` 기반 확장 |
| **운영·관측 서브커맨드** | `omp usage`(실시간 구독 쿼터), `omp toks`, `omp bench`, `omp render-system`, `--from-claude/codex/agy` | `opencode stats --models --tools --cost --json`, `serve`(Web/API), `acp`, `pair`, `machine`, `--worktree`, `--fork` |

---

## 3. 무비용 부팅 지연 · 1턴 토큰 오버헤드 · 라우팅 실측

![하네스 오버헤드 실측: 부팅 지연 · 1턴 토큰 · KV 캐시 적중률](charts/04-harness-overhead-and-cache.png)

### 3-1. 무비용(Zero-LLM) 실행 지연시간 (5회 실행 중앙값)

| 명령 | 역할 | Min | Median | Max | 비고 |
|---|---|---:|---:|---:|---|
| `opencode --version` | 바이너리 부팅 | 93.2 ms | **102.9 ms** | 104.4 ms | 네이티브 ELF (`omp` 대비 **10.6x 빠름**) |
| `opencode debug agents` (warm) | 상주 데몬 IPC 조회 | 105.3 ms | **106.9 ms** | 117.0 ms | `opencode service` 재사용 |
| `omp --version` | Bun 런타임 + CLI 로드 | 1064.5 ms | 1087.0 ms | 1164.3 ms | 매 실행 ~1.1초 콜드부트 고정 비용 |
| `omp render-system` (clean) | 최소 시스템 프롬프트 생성 | 1666.1 ms | 1691.1 ms | 1741.0 ms | 84,022 B (약 21.1K GLM-5 tok) |
| `omp render-system` (default) | 기본 설정 프롬프트 생성 | 1679.8 ms | 1740.1 ms | 1785.6 ms | 현재 전역 확장 없음 |
| `opencode --standalone debug agents` (clean) | 격리 서버 기동 | 1768.8 ms | 1819.0 ms | 1840.9 ms | 매 `--standalone` 호출 시 `serve --stdio` 스폰 |
| `opencode --standalone debug agents` (default) | `oh-my-opencode` 포함 기동 | 2060.4 ms | 2090.7 ms | 2602.6 ms | 플러그인 로딩 +272 ms 추가 |

### 3-2. 제어된 2-파일 읽기 프로브 (`Probe A~D`, `glm-5.3-flash`, `--thinking low`)

동일 디렉터리(`/home/vimkim/temp/omp-start`)에서 `README.md` 라인 수와 `config/models.json` 프로필 수를 JSON으로 세어 반환하는 초경량 작업을 4가지 조합으로 비교했습니다.

| 프로브 | 하네스 / 모델 라우팅 / 설정 | 완료 | 시간 | 턴 | 1턴 입력 | 총 미캐시 입력 | 캐시 읽기 | 출력 | 보고 비용 |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **Probe A** | `omp` clean (`opencode-go/glm-5.3-flash`, `yield` 스키마) | `ok` | 28.77s | 3 | 4,939 | 14,424 | 5,600 (28.0%) | **997** | $0.00283 |
| **Probe B** | `opencode` clean (`opencode-go/glm-5.3-flash#low`, `plugin:[]`) | `ok` | **6.59s** | **2** | **2,105** | 7,854 | 0 (0.0%) | **48** | $0.00000 |
| **Probe C** | `opencode` default (`oh-my-opencode` 포함, `#low`) | `ok` | 6.72s | 2 | **20,803** | 25,095 | 20,160 (44.5%) | 48 | $0.00000 |
| **Probe D** | `opencode` clean (`opencode/glm-5.3-flash#low`, `plugin:[]`) | `ok` | 7.05s | 2 | 2,104 | 7,857 | 0 (0.0%) | 48 | $0.00126 |

**핵심 발견 3가지**:
1. **`oh-my-opencode`의 9.9배 토큰 비대화**: 플러그인을 켠 Probe C는 1턴 입력이 **20,803 토큰**으로 Clean 모드(Probe B **2,105 토큰**) 대비 **+18,698 토큰(9.9배)** 컸습니다. 이전 실험에서 `opencode`가 PR #9171(26.2K)·#9217(31.3K)에서 느리고 타임아웃된 주원인이 확인되었습니다.
2. **초경량 작업에서의 `omp` 오버헤드**: `omp` clean은 기본 프롬프트가 `opencode` clean의 2.3배(4,939 vs 2,105 토큰)일 뿐 아니라, `read` 후 `:raw` 재읽기 및 `--output-schema` `yield` 호출 과정에서 `low` thinking임에도 997 출력 토큰을 소모해 **28.77초 vs 6.59초(4.4배)**가 걸렸습니다.
3. **`core/omp_runner.py`의 프로바이더 라우팅 버그 교정**: 기존 `omp_runner.py`는 `opencode` 하네스일 때 `opencode-go/`를 무조건 `opencode/`로 치환했습니다. 실측 결과 `opencode v2.5.1`은 `opencode-go/`(OpenCode Go 월정액 WebSocket 레인, 비용 `$0.00000` 표기)와 `#low/#high` variant를 네이티브 지원하며, `opencode/` 치환 시 OpenCode 종량 API(`$0.00126`/프로브)로 우회됨을 확인해 러너를 수정했습니다.

---

## 4. Track 1 · 2 · 3 공정 1:1 대결 결과

공정 비교를 위해 `core/omp_runner.py`와 `run_review.py`·`reproduce.py`·`janitor.py`에 `--opencode-clean`(`XDG_CONFIG_HOME` 분리 + `plugin: []` + `agent.steps` + `permission` 화이트리스트) 및 `opencode-go/` + `#<thinking>` 패스스루를 추가했습니다.

![Track 1 · 2 · 3 공정 1:1 대결: omp vs opencode (Clean 격리)](charts/05-harness-head-to-head.png)

### 4-1. Track 1 — 공개 `CUBRID/cubrid` PR 코드리뷰 (10턴/스텝 상한, `--thinking low`, `--timeout 420`)

모든 실행은 `GH_TOKEN` 제거 후 detached worktree의 1차 리뷰 시점(`review_round1_sha`)에서 읽기 전용 도구(`read,grep,glob,lsp`)만 허용해 수행했습니다.

| PR (특성) | 설정 그룹 | 하네스 | 모델 | 상태 | 시간 | 턴(초/턴) | 1턴 입력 | 캐시 적중률 | 출력 | Findings | Greptile (F/L) | Human (F/L) |
|---|---|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| [#9171](https://github.com/CUBRID/cubrid/pull/9171) | 기존 미튜닝 | `opencode` (OMO) | `glm-5.3-flash` | `ok` | 363.05s | 11 (33.0s) | 26,173 | 77.2% | 3,314 | 2 | 1/0 (of 3) | 1/0 (of 2) |
| [#9171](https://github.com/CUBRID/cubrid/pull/9171) | **공정 비교** | **`omp`** | `glm-5.3-flash` | `ok` | **135.05s** | 6 (22.5s) | 10,636 | 57.8% | 5,174 | 1 | 1/0 (of 3) | 1/0 (of 2) |
| [#9171](https://github.com/CUBRID/cubrid/pull/9171) | **공정 비교** | **`opencode` clean** | `glm-5.3-flash` | `ok` | 166.29s | 9 (18.5s) | **7,470** | 67.3% | 1,509 | 1 | 1/0 (of 3) | 1/0 (of 2) |
| [#9208](https://github.com/CUBRID/cubrid/pull/9208) | **공정 비교** | **`omp`** | `glm-5.3-flash` | `ok` | 183.06s | 11 (16.6s) | 8,465 | 72.9% | 7,260 | 2 | **1/1** (of 1) | **1/1** (of 4) |
| [#9208](https://github.com/CUBRID/cubrid/pull/9208) | **공정 비교** | **`opencode` clean** | `glm-5.3-flash` | `ok` | **150.25s** | 10 (15.0s) | **5,299** | 73.0% | 2,040 | 3 | 1/0 (of 1) | 1/0 (of 4) |
| [#9208](https://github.com/CUBRID/cubrid/pull/9208) | **공정 교차(Qwen)** | **`omp`** | `qwen3.8-flash` | `ok` | 222.59s | 11 (20.2s) | 9,065 | 86.0% | 16,228 | 3 | 1/0 (of 1) | 1/0 (of 4) |
| [#9208](https://github.com/CUBRID/cubrid/pull/9208) | **공정 교차(Qwen)** | **`opencode` clean** | `qwen3.8-flash` | `ok` | **213.55s** | 10 (21.4s) | **5,741** | 64.1% | 16,495 | 4 | **1/1** (of 1) | **1/1** (of 4) |
| [#9217](https://github.com/CUBRID/cubrid/pull/9217) | 기존 미튜닝 | `opencode` (OMO) | `glm-5.3-flash` | `timeout` | 570.08s | 11 (51.8s) | 31,268 | 73.9% | 893 | 0 | 0/0 (of 1) | 0/0 (of 13) |
| [#9217](https://github.com/CUBRID/cubrid/pull/9217) | **공정 비교** | **`omp`** | `glm-5.3-flash` | `ok` | 284.56s | 14 (20.3s) | 15,734 | 79.5% | 15,892 | 6 | 1/0 (of 1) | 1/0 (of 13) |
| [#9217](https://github.com/CUBRID/cubrid/pull/9217) | **공정 비교** | **`opencode` clean** | `glm-5.3-flash` | `ok` | **187.13s** | 10 (18.7s) | **12,568** | 72.9% | 2,727 | 4 | 1/0 (of 1) | **1/4** (of 13) |

> *주: Qwen3.8-Flash OpenCode Go 엔드포인트는 첫 턴 입력을 `input=6`과 `cacheWrite`(5,735~9,059)로 분리 보고하므로, 표의 `1턴 입력`과 `캐시 적중률`은 `cacheWrite`를 포함해 정규화한 수치입니다.*

#### 정성적 결함 포착 비교
- **PR #9171 (`build.sh`)**: 두 하네스 모두 `build.sh:539-540`의 bare `-x` 플래그 하위 호환성 파손을 포착했습니다. 속도 면에서는 `omp`가 6턴 만에 조기 종료해 `135.05s`로 `opencode` clean(`166.29s`)보다 빨랐고, 기존 미튜닝 `opencode` 대비로는 clean 격리만으로도 `363.05s → 166.29s`(-54%)로 단축되었습니다.
- **PR #9208 (결과 캐시)**:
  - GLM 기준 `omp`는 Greptile·사람 리뷰어가 공통 지적한 `src/query/query_manager.c:693` (`xasl_ent != NULL` 조건으로 인한 빈 holder 누락)을 정확히 라인 일치(`1/1`)로 맞혔고, `opencode` clean은 `list_file.c:7712` lock 획득 순서 역전과 `query_manager.c:717, 2238`을 포착했습니다(`150.25s`, -18%).
  - Qwen3.8-Flash 교차 검증에서는 `opencode` clean이 `query_manager.c:693`(`1/1`) + `:648` mutex 미해제 데드락 + `:725` 잘못된 tran index를 동시에 짚었고, `omp`는 `:651` mutex 미해제 + `:733` 미초기화 mutex + `:2573` holdable query 누락을 찾았습니다.
- **PR #9217 (NL join, 9파일)**: 미튜닝 `opencode`가 570초 타임아웃으로 0건을 냈던 동일 PR에서, `opencode` clean은 **187.13초(-34% vs `omp` 284.56초)** 만에 완주하며 사람 리뷰어(`shparkcubrid`, `xmilex-git`)의 `src/query/query_executor.c:14555`(`qexec_nl_batch_reset`에서 `plain=true` 상태 불일치) 코멘트를 `:14552`에서 정밀 적중(**Human 1/4 라인 매칭**)하고 `page_buffer.c:9253` lock-wait IO 카운트 오염까지 포착했습니다.

### 4-2. Track 2(이슈 재현) · Track 3(레포 위생) 1:1 비교 (`go-glm-fast`, `--thinking high`, `--timeout 300`)

| 트랙 | 하네스 | 상태 | 시간 | 스텝/턴 (초/턴) | 1턴 입력 | 캐시 적중률 | 출력 | JSON 파싱 | 핵심 결과 비교 |
|---|---|---|---:|---:|---:|---:|---:|---|---|
| **Track 2** (이슈 재현) | `omp` | `ok` | 100.62s | 14 (7.2s) | 7,969 | 80.5% | 3,678 | 유효 (`yield`) | `reproduced: true` (`score_reviews.py:125-146`) |
| **Track 2** (이슈 재현) | **`opencode` clean** | `ok` | **46.29s** (-54%) | **8** (5.8s) | **3,466** | 64.9% | 1,569 | 유효 (fenced) | `reproduced: true` (`score_reviews.py:138-143`, `:80-81`, `:41`) |
| **Track 3** (레포 위생) | `omp` | `ok` | 114.78s | 20 (5.7s) | 7,422 | 82.8% | 4,850 | 유효 (`yield`) | `has_patch: true` (`04-repo-janitor/README.md` `lsp` 누락 1건) |
| **Track 3** (레포 위생) | **`opencode` clean** | `ok` | **90.34s** (-21%) | **13** (7.0s) | **3,449** | 69.7% | 1,470 | 유효 (fenced) | `has_patch: true` (`README.md` `lsp` 누락 + 토픽 브랜치명 `YYYY-MM-DD-<pid>` 2건 패치, `--advisor` `proposed_only` 분리) |

- **주목할 점**: Track 3에서 `opencode`는 `omp`가 놓쳤던 브랜치명 문서 불일치(`janitor/YYYY-MM-DD` vs 실제 `janitor/YYYY-MM-DD-<pid>`)까지 추가로 안전 패치하면서도 인터페이스 변경 성격의 `--advisor` 옵션은 임의 수정하지 않고 `proposed_only`로 정확히 분리했습니다.

### 4-3. 핵심 런타임 동작 차이: 턴 상한(`steps` vs `omp_turn_budget.ts`) & 출력 스키마

1. **턴/스텝 상한 종료 품질**:
   - `opencode`의 `agent.steps: 10`: 9번째 스텝(`tool-calls`) 종료 후 10번째 스텝 진입 시 하네스가 **모든 도구를 런타임에서 비활성화하고 `"Maximum steps for this agent have been reached..."` 메시지를 자동 주입**합니다. 따라서 모델이 추가 에러 턴 없이 **정확히 10번째 스텝(`reason: stop`)에서 최종 JSON을 생성**했습니다(PR #9208 GLM/Qwen, #9217 모두 정확히 10스텝 종료).
   - `omp` + `omp_turn_budget.ts` (`--max-turns 10`): `omp`는 내장 스텝 캡이 없어 확장 훅이 `turns >= 10`일 때 `read/grep/glob/lsp` 호출을 에러로 차단합니다. 이 과정에서 모델이 차단된 툴을 1~2회 호출하고(`blk=1..2`), `yield` 스키마 검증까지 더해 **11~14턴**으로 늘어났으며 출력 토큰도 GLM PR 기준 `omp` `5.2K~15.9K` vs `opencode` `1.5K~2.7K`로 차이가 났습니다.
2. **구조화 JSON 보장력**:
   - 이번 10건에서는 `opencode`도 모두 파싱 가능한 JSON을 반환했지만, `--output-schema`가 없으므로 스키마가 복잡하거나 장문 응답 시 마크다운이 섞일 위험을 프롬프트에만 의존합니다. 반면 `omp`는 `yield` + `--output-schema`가 스키마 미달 시 자동 재시도를 강제하므로 무인 배치 파이프라인의 계약 안정성에서 앞섭니다.
3. **쿼터 소모량 (`omp usage` 실측)**:
   - 본 서베이(프로브 4건 + Track 1·2·3 live 10건) 전체 실행 전후 비교: **Monthly `6.0% → 6.0%` (+0.0%p)**, **Weekly `12.0% → 13.0%` (+1.0%p)**로 $10/월 구독 한도에 거의 부담을 주지 않았습니다.

---

## 5. 종합 평가 및 실무 선택 가이드

![하네스 역량 비교 및 실무 선택 매트릭스 (opencode vs omp)](charts/06-harness-decision-matrix.png)

### 언제 `omp`를 선택할까?
1. **CI/야간 무인 파이프라인(엄격한 계약·예산 상한 필수)**: `--output-schema`, `--max-time`, `--max-cost`가 CLI 네이티브로 필요할 때.
2. **즉시 격리 실행이 필요할 때**: 별도 `XDG_CONFIG_HOME` 디렉터리 생성 없이 `--no-extensions --no-skills --no-rules --no-context-files` 플래그만으로 완전히 깨끗한 환경을 보장할 때.
3. **C/C++ 정밀 분석·운영 CLI 활용**: 내장 `ast_edit`, `debug`(DAP), `security_scan`, `omp usage`(OpenCode Go 실시간 잔여량), `omp toks`가 필요할 때.

### 언제 `opencode`를 선택할까?
1. **상주 서비스 · 다중 인터페이스 · 팀/원격 워크플로**: 백그라운드 데몬(`opencode service`, 107ms 응답), Web UI/HTTP API(`opencode serve`), `pair`, `acp`, `stats --json`, MCP/플러그인(`oh-my-openagent`) 기반 대화형 개발 시.
2. **저오버헤드 Headless 배치(단, Clean 격리 레시피 적용 필수)**: 1턴 프롬프트(~2.1K 토큰)와 네이티브 `agent.steps`의 깔끔한 스텝 종료 이점을 얻으려면 반드시 아래 격리 패턴으로 실행해야 합니다.

#### 검증된 `opencode` Clean Headless 실행 레시피 (`core/omp_runner.py` 반영)
```bash
XDG_CONFIG_HOME=/tmp/oc-clean-dir \
OPENCODE_CONFIG_CONTENT='{"plugin":[],"agent":{"harness_agent":{"mode":"primary","steps":10,"permission":{"*":"deny","read":"allow","grep":"allow","glob":"allow","lsp":"allow"}}}}' \
opencode run --standalone --auto --archived --format json \
  --agent harness_agent \
  --model opencode-go/glm-5.3-flash#low \
  --file prompt.md \
  "Execute the attached instructions strictly and return the requested JSON output."
```
- **주의사항 2가지**: (1) `XDG_CONFIG_HOME`을 분리하지 않으면 전역 `oh-my-opencode`가 로드되어 +18.7K 토큰이 추가됩니다. (2) OpenCode Go 구독 계정을 쓸 때는 `opencode/`로 치환하지 말고 `opencode-go/` 접두사를 그대로 유지해야 합니다. (3) CLI 자체 `--max-time`이 없으므로 호출 측에서 `subprocess(..., timeout=...)` 또는 `timeout` 명령으로 상한을 감싸야 합니다.

---

## 6. 결론

`opencode` v2.5.1과 `omp` v19.7.0은 어느 한쪽이 일방적으로 우월한 관계가 아니라 **설계 철학과 최적 워크로드가 뚜렷이 갈리는 상호 보완적 하네스**입니다.
- **오해 해소**: 기존 보고서에서 나타난 `opencode`의 느린 속도와 타임아웃은 하네스 본체 결함이 아니라 **`oh-my-opencode` 플러그인(+18.7K 토큰)과 `opencode/` 프로바이더 치환**에서 비롯된 것이며, 이를 분리한 Clean 모드에서는 오히려 6개 공정 대결 쌍 중 5개에서 `omp`보다 빠르게 완주했습니다.
- **최종 권장 아키텍처**: 무인 CI/배치에서 **JSON Schema 강제·비용 상한·실시간 쿼터 체크가 최우선이면 `omp`**, **최소 토큰·정확한 `steps` 상한·상주 서비스/Web/MCP 생태계가 필요하면 `opencode` (`--opencode-clean` 분리 실행)**를 조합해 쓰는 이원화 구성이 가장 합리적입니다.
