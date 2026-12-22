# CBRD-29210 판정 · CBRD-29208 재측정 여부 · OpenCode Go 차기 테스트 하네스 추천

- **작성 일자**: 2026-12-22 (Asia/Seoul)
- **상위 JIRA EPIC**: [CBRD-29207](https://jira.cubrid.org/browse/CBRD-29207)
- **대상 Sub-task**: [CBRD-29208](https://jira.cubrid.org/browse/CBRD-29208) (1차 실험) · [CBRD-29210](https://jira.cubrid.org/browse/CBRD-29210) (2차 공정 비교)
- **관련 문서**: [opencode-go-experiment-report.md](opencode-go-experiment-report.md) · [opencode-vs-omp-survey.md](opencode-vs-omp-survey.md)

---

## TL;DR (결론부터)

1. **CBRD-29210 판정 (`opencode` vs `omp`) — 그래서 뭐가 더 좋은가?**
   - **에이전트 순수 실행 효율(속도 · 토큰 · 스텝 제어)은 `opencode` (Clean 격리 모드)의 명확한 우세**입니다. 공정 비교 6개 쌍 중 **5개 쌍에서 `opencode` clean이 더 빨랐고**(PR #9217 **-34%**, Track 2 **-54%**, Track 3 **-21%**), 2-파일 프로브는 **6.59s vs 28.77s(4.4배)**, 1턴 기본 프롬프트는 **2,105 vs 4,939 토큰(2.3배 경량)**, 바이너리 부팅은 **102.9ms vs 1087.0ms(10.6배)**였습니다.
   - **그럼에도 `omp`를 쓰는 이유는 딱 3가지 CI 가드레일·유틸리티** 때문입니다: (1) `--output-schema` 기반 런타임 JSON 강제(`yield`), (2) `--no-extensions --max-time --max-cost` 1줄 CLI 격리·예산 상한, (3) `omp usage` 실시간 쿼터 조회 및 내장 `ast_edit`·DAP `debug`·`security_scan`.
   - 단, `opencode`는 기본 설정 그대로 돌리면 `oh-my-opencode` 플러그인이 **+18.7K 토큰(9.9배)**을 얹어 느려지므로, 헤드리스 자동화에서는 반드시 Clean 래퍼(`XDG_CONFIG_HOME` 분리 + `"plugin": []`)가 강제됩니다.

2. **CBRD-29208 재측정 필요 여부**
   - **전면 재측정은 불필요합니다.**
   - CBRD-29208의 핵심 결론(모델 순위 `go-glm-fast` > `go-qwen-fast` >> `deepseek-v4-pro`/`v4.1-flash`, $10/월 구독 경제성, Track 2·3 자동화 실효성, `omp` 턴 상한 튜닝)은 전부 `omp` 기반 실측이라 **그대로 유효**합니다.
   - 유일하게 왜곡됐던 `opencode` 비교(4-1절 PR #9217 570.1s 타임아웃)는 이미 **CBRD-29210에서 10건 공정 재측정(`187.13s ok`, Human 1/4 적중)으로 교정 완료**됐습니다.
   - 원한다면 CBRD-29208 당시 전원 타임아웃이던 PR #9210(UNION)이나 `go-two-stage` 스키마 실패 건만 **2~3건 소규모 보충 측정**할 수 있으나, 전면 재실행보다 **다음 하네스 후보 비교로 넘어가는 것이 EPIC 가치 면에서 유리**합니다.

3. **OpenCode Go ($10/월)로 테스트할 차기 하네스 · 런타임 추천 (Top 4)**
   - **1순위 `openai/codex`** (로컬 `codex-cli 0.179.0` 설치 완료): `omp`의 유일한 핵심 우위(`--output-schema` + 1줄 격리)와 `opencode`의 Rust 네이티브 속도 + OS 커널 샌드박스를 **모두 겸비한 최강 대항마**. OpenCode Go 공식 지원(`setup codex` / `responses` API).
   - **2순위 `earendil-works/pi`**: `omp`의 업스트림 코어. `omp`의 4,939 토큰 / 28.8s 프로브 오버헤드가 `pi` 코어 때문인지 `omp` 확장 계층 때문인지 분리하는 **통제 변인**. OpenCode Go 공식 지원(`setup pi`).
   - **3순위 `aaif-goose/goose`**: Linux Foundation(AAIF) Rust 에이전트. 파이썬 래퍼(`core/omp_runner.py`) 없이 **선언형 YAML Recipe(`goose run --recipe`) + `max_turns` + MCP**로 Track 1~3 파이프라인을 대체할 수 있는지 검증.
   - **4순위 `microsoft/FreeHand`**: 단일 `bash` 툴 + ~200단어 프롬프트 철학. "프롬프트와 플러그인을 걷어낼수록 빠르고 정확했다"는 CBRD-29210 발견의 **극한 경량 대조군**.

---

## 1. CBRD-29210 명확한 판정 (`omp` v19.7.0 vs `opencode` v2.5.1)

[opencode-vs-omp-survey.md](opencode-vs-omp-survey.md)의 실측 데이터가 말해주는 결론을 실무 관점에서 직설적으로 정리하면 다음과 같습니다.

| 평가 축 | 승자 | 실측 근거 (`opencode` clean vs `omp`) | 실무 해석 |
|---|---|---|---|
| **실행 속도 (동일 조건 6쌍)** | **`opencode` clean (5승 1패)** | PR #9208 GLM `150.25s` vs `183.06s` (-18%), PR #9208 Qwen `213.55s` vs `222.59s` (-4%), PR #9217 GLM `187.13s` vs `284.56s` (-34%), Track 2 `46.29s` vs `100.62s` (-54%), Track 3 `90.34s` vs `114.78s` (-21%). 유일한 패배는 PR #9171 (`166.29s` vs `135.05s`, `omp` 6턴 조기 종료) | 격리만 하면 `opencode`가 대부분 더 빠름 |
| **콜드 부트 & 초경량 작업** | **`opencode` clean (압승)** | 바이너리 부팅 `102.9ms` vs `1087.0ms` (10.6배), 상주 데몬 `106.9ms`, 2-파일 프로브 `6.59s` vs `28.77s` (4.4배) | 짧은 반복 작업에 `omp`(Bun)는 고정 오버헤드가 큼 |
| **1턴 입력 토큰 무게** | **`opencode` clean (2.3배 경량)** | 프로브 1턴 입력 `2,105` vs `4,939` 토큰 (단, 기본 OMO 로드 시 `20,803` 토큰으로 역전) | `opencode`는 반드시 `plugin: []` 격리 필요 |
| **턴/스텝 상한 종료 품질** | **`opencode` clean** | 네이티브 `agent.steps: 10` → 정확히 10스텝에 툴 비활성화 후 `stop` 종료 vs `omp_turn_budget.ts` 차단 턴 1~2회 + `yield` 재시도로 11~14턴 소요 | `opencode`의 네이티브 스텝 컷이 훨씬 깔끔함 |
| **정성 결함 포착 (공정 비교)** | **동률 / 상호 보완** | PR #9208 GLM은 `omp`가 `1/1` 라인 적중, Qwen은 `opencode`가 `1/1` + 데드락 포착; PR #9217은 `opencode`가 Human `1/4` 라인(`:14552`) 적중; Track 3은 `opencode`가 2건 안전 패치 vs `omp` 1건 | 기본 모델 성능이 같으면 턴 낭비 없는 쪽이 유리 |
| **JSON 출력 계약 강제력** | **`omp` (단독 강점)** | `--output-schema` + `yield` 강제 재시도 vs `opencode`는 프롬프트 + 마크다운 파싱 의존 | 무인 CI 파이프라인 안정성은 `omp` 우위 |
| **격리·예산·운영 CLI** | **`omp` (단독 강점)** | `--no-extensions --no-skills --no-rules`, `--max-time`, `--max-cost`, `omp usage`, `ast_edit` / DAP `debug` / `security_scan` | 래퍼 작성 부담 없이 안전장치 내장 |

**한 줄 판정**:
- **대화형 · 상주 데몬 · 저지연 경량 자동화(직접 래퍼 제어 가능)**면 **`opencode` (Clean 모드)**가 더 좋습니다.
- **무인 배치 · 엄격한 JSON 스키마 · 비용/시간 상한 · 실시간 쿼터 체크**가 최우선이면 **`omp`**가 더 안전합니다.
- 즉, CBRD-29210은 "누가 절대 승자인가"보다 **"`opencode`의 570초 패배는 하네스 한계가 아니라 OMO 플러그인(+18.7K) 설정 미스였고, 격리 시에는 오히려 `opencode`가 더 빠르고 가볍다"**는 사실을 입증한 실험입니다.

---

## 2. CBRD-29208 재측정 필요 여부

**결론: CBRD-29208은 전면 재측정할 필요가 없습니다.**

| CBRD-29208 항목 | 재측정 필요 여부 | 판단 근거 |
|---|---|---|
| **모델별 성능·성향 순위** (`go-glm-fast`, `go-qwen-fast`, `go-two-stage`, `deepseek`) | **유지 (재측정 X)** | Track 1 본 배치 16건이 전부 `omp` 동일 환경에서 측정됐으므로 모델 간 상대 비교는 그대로 유효함 |
| **OpenCode Go ($10/월) 경제성 & 쿼터 소모율** | **유지 (재측정 X)** | `omp usage` 실측(30여 건 누적 후 월간 `6%`, 주간 `12~13%`)은 하네스와 무관한 구독 자체의 사실임 |
| **Track 2(이슈 재현) · Track 3(레포 위생) 실효성** | **유지 (재측정 X)** | `omp`로 이미 100초대 완주를 증명했고, CBRD-29210에서 `opencode` clean으로 더 빠르게(46s / 90s) 재확인됨 |
| **`omp` 턴 상한 튜닝 A/B** (4-5절) | **유지 (재측정 X)** | `omp_turn_budget.ts` + `--thinking low`로 PR #9208 `541.6s → 171.3s` 개선을 실증함 |
| **`opencode` 4-1절 (PR #9171 `363s`, #9217 `570s timeout`)** | **이미 교정됨 (재측정 X)** | CBRD-29210에서 Clean 격리 + `opencode-go/` 라우팅 수정 후 10건 공정 재측정을 완료해 기존 오해를 이미 바로잡았음 |
| **PR #9210 (UNION) 전원 타임아웃 4건 & `go-two-stage` 스키마 `err(4)`** | **선택적 보충 (2~3건만)** | 당시 `thinking=high` + 턴 상한 미적용 때문이었고 `omp` 12턴/300s에서도 마감 초과가 남. 필요 시 `--max-turns 8 --timeout 420` 또는 `opencode` clean 10스텝으로 PR #9210만 확인하면 충분 |

**권장 후속 조치**:
- CBRD-29208을 다시 돌리는 데 시간과 쿼터를 쓰기보다, CBRD-29208 JIRA 본문/보고서 4-1절 옆에 **"※ `opencode` 비교 수치는 기본 `oh-my-opencode` 플러그인 오버헤드가 포함된 초기 측정치이며, Clean 격리 공정 비교 결과는 [CBRD-29210](https://jira.cubrid.org/browse/CBRD-29210)에서 교정됨"** 안내 1줄만 추가하고 다음 하네스 서베이로 넘어가는 것이 합리적입니다.

---

## 3. OpenCode Go ($10/월) 외부 하네스 연동 프로토콜

새 하네스를 테스트할 때는 `omp`/`opencode` 전용 경로가 아니라 OpenCode Go의 표준 **OpenAI / Anthropic 호환 게이트웨이**를 사용합니다.

### 3-1. 공식 CLI 자동 설정 (`@opencode/console`)
OpenCode 공식 문서 기준(Node.js 22+ 필요) 아래 6개 서드파티 하네스는 1줄 설정을 지원합니다.
```bash
npx @opencode/console setup <harness-name>
# 지원: claude-code | codex | hermes | openclaw | pi | deepseek-harness
# 기존 네이티브 로그인/모델 보존 시: --keep-provider 추가
```

### 3-2. 수동 게이트웨이 엔드포인트 및 주의사항
- **OpenAI-compatible Base URL (Chat Completions)**: `https://opencode.ai/zen/go/v1` (또는 `https://opencode.ai/inference/go/openai/v1`)
- **OpenAI Responses API**: `https://opencode.ai/inference/go/openai/v1/responses`
- **Model List**: `https://opencode.ai/inference/go/v1/models`
- **Anthropic Messages API**: `https://opencode.ai/inference/anthropic/v1/messages`
- **인증 및 캐시 팁**:
  - 헤더: `Authorization: Bearer <OPENCODE_API_KEY>` (OpenAI 계열 클라이언트는 `OPENCODE_API_KEY` 환경변수 참조)
  - 프롬프트 캐시 최적화: 대화/세션별 고정 ID를 `x-opencode-session` 헤더로 전달할 때 캐시 적중률에 유리합니다.
  - **무료 티어(Zen Free) 제한**: OpenCode 무료 티어 모델은 공식 OpenCode 앱 전용이며, 외부 서드파티 하네스에서 호출 시 **HTTP 403 Forbidden**이 반환됩니다. 외부 하네스 테스트에는 반드시 **OpenCode Go 유료 구독 모델**(`glm-5.3-flash`, `qwen3.8-flash`, `kimi-k3.1-pro` 등)을 사용해야 합니다.

---

## 4. `/my-repo-find` 검증 OpenCode Go 테스트 추천 하네스 · 에이전트 런타임

### 4-1. 조사 범위 및 검증 투명성
- **검증 일자**: 2026-12-22 (Asia/Seoul)
- **검증 도구**: `my-repo-find` (`search_repos.py` via GitHub/GitLab API + `repos.ecosyste.ms` + `api.deps.dev`) 및 `gh api` 직접 조회, 로컬 설치 바이너리 확인
- **소스 제한 고지**: Codeberg API는 비인증 요청에서 HTTP 429 rate-limit이 빈발해 검색 대상에서 제외했고, GitLab 활성 후보 중에서는 검증 규모·유지보수 기준을 넘는 상위 프로젝트가 없어 GitHub 후보 중심으로 선별했습니다. OpenSSF Scorecard는 `deps.dev`에 등록된 저장소만 수치를 표기하고 미제공 항목은 `-`로 남겼습니다.

### 4-2. 전체 후보 Decision Matrix

| 구분 | 저장소 (HTTPS) | 언어 | Stars | 최근 Push | 최신 릴리즈 | 라이선스 | Scorecard | OpenCode Go 연동 방식 | 핵심 특징 / 테스트 포인트 |
|---|---|---|---|---:|---|---|---|---|---|
| **기준선** | [anomalyco/opencode](https://github.com/anomalyco/opencode) | Rust | 235,096 | 2026-12-22 | - | MIT | - | 네이티브 (`opencode-go/`) | `v2.5.1` 기측정. `agent.steps` 정밀 제어, Clean 격리 시 고성능 |
| **기준선** | [can1357/oh-my-pi](https://github.com/can1357/oh-my-pi) | TypeScript | 41,691 | 2026-12-21 | - | MIT | - | 네이티브 (`opencode-go/`) | `omp/19.7.0` 기측정. `--output-schema`, 예산 상한, `omp usage` |
| **Tier 1** | **[openai/codex](https://github.com/openai/codex)** | **Rust** | **139,556** | **2026-12-22** | `rust-v0.179.0` | **Apache-2.0** | **5.9** | **공식 지원 (`setup codex`)** + `config.toml` `responses` | **로컬 `0.179.0` 설치됨.** `--output-schema` + Rust 속도 + 커널 샌드박스 + `--ephemeral`/`--ignore-user-config` |
| **Tier 1** | **[earendil-works/pi](https://github.com/earendil-works/pi)** | **TypeScript** | **128,146** | **2026-12-22** | `v1.11.0` | **MIT** | - | **공식 지원 (`setup pi`)** | `omp`의 업스트림 코어. `pi -p` 경량 루프로 `omp` 오버헤드 원인 분리 |
| **Tier 1** | **[aaif-goose/goose](https://github.com/aaif-goose/goose)** | **Rust** | **58,016** | **2026-12-22** | `v1.64.0` | **Apache-2.0** | - | `custom_providers/*.json` (OpenAI 호환) | Linux Foundation(AAIF). YAML Recipe(`goose run --recipe`) + `max_turns` + MCP 네이티브 |
| **Tier 1** | **[microsoft/FreeHand](https://github.com/microsoft/FreeHand)** | **Python** | **14,086** | **2026-12-22** | - | **MIT** | - | `--provider openai-chat --api-base` | 단일 `bash` 툴 + ~200단어 프롬프트. 최소 하네스 철학의 극한 대조군 |
| **Tier 2** | [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent) | Python | 275,269 | 2026-12-22 | `v1.0.8` | MIT (원문 확인) | - | **공식 지원 (`setup hermes`)** | **로컬 `v0.23.3` 설치됨(업그레이드 권장).** `-z`, `--worktree`, 장기 메모리·스킬 |
| **Tier 2** | [1jehuang/jcode](https://github.com/1jehuang/jcode) | Rust | 23,496 | 2026-12-22 | `v1.11.7` | MIT | - | `jcode provider add --base-url` | Rust 멀티에이전트 고성능 하네스. `auth-test` 및 `run` 서브커맨드 제공 |
| **Tier 2** | [QwenLM/qwen-code](https://github.com/QwenLM/qwen-code) | TypeScript | 31,521 | 2026-12-22 | `sdk-typescript-v0.1.59` | Apache-2.0 | 5.4 | OpenAI-compatible env / 설정 | `qwen -p` stdin 파이프·종료 코드 친화적. `qwen3.8-flash`/`qwen4-max` 궁합 검증 |
| **Tier 2** | [OpenHands/OpenHands](https://github.com/OpenHands/OpenHands) | TypeScript | 96,065 | 2026-12-22 | `v1.58.0` | MIT | - | LiteLLM/OpenAI-compatible base URL | Docker 샌드박스 기반 자율 SWE 런타임. 실제 빌드·테스트 실행형 Track 2/3 확장용 |

> *주: `NousResearch/hermes-agent`는 GitHub API상 `NOASSERTION`으로 표시되나, 저장소 `LICENSE` 원문을 직접 확인한 결과 표준 MIT License입니다.*

### 4-3. Tier 1 최우선 후보 4종 상세 분석

#### 1) `openai/codex` (`codex-cli 0.179.0` 로컬 보유 — **차기 1순위**)
- **왜 테스트해야 하는가**: CBRD-29210에서 확인했듯 `omp`의 실질적 우위는 `--output-schema`와 1줄 격리 플래그였고, `opencode`의 우위는 네이티브 바이너리 속도와 깔끔한 런타임 제어였습니다. `codex exec`는 로컬 CLI 확인 결과 **`--output-schema <FILE>`**, **`--json`**, **`--sandbox read-only|workspace-write`**, **`--ephemeral`**, **`--ignore-user-config`**, **`--ignore-rules`**, **`--worktree`**, 그리고 전용 리뷰 서브커맨드 **`codex exec review`**까지 모두 네이티브 Rust 바이너리에 내장하고 있습니다.
- **OpenCode Go 연동 설정 (`~/.codex/config.toml`)**:
  ```toml
  model = "glm-5.3-flash"
  model_provider = "opencode-go"

  [model_providers.opencode-go]
  name = "OpenCode Go"
  base_url = "https://opencode.ai/inference/go/openai/v1"
  env_key = "OPENCODE_API_KEY"
  wire_api = "responses"
  ```
- **실행 예시 (읽기 전용 스키마 강제 리뷰)**:
  ```bash
  OPENCODE_API_KEY=... codex exec \
    --ignore-user-config --ignore-rules --ephemeral \
    -s read-only -C /path/to/worktree \
    --output-schema 03-pr-reviewer/schema.json \
    --json - < prompt.md
  ```
- **주의할 점**: `wire_api = "responses"` 경유 시 OpenCode Go 측의 중국/오픈 모델(`glm-5.3-flash`, `qwen3.8-flash`)과 tool calling·`--output-schema` 호환성이 완벽히 동작하는지 프로브부터 검증해야 합니다.

#### 2) `earendil-works/pi` (`omp` 업스트림 통제 변인)
- **왜 테스트해야 하는가**: `omp`(`oh-my-pi`)는 `pi` 위에서 확장된 포크입니다. CBRD-29210 Probe A에서 `omp`가 2-파일 읽기에 **4,939 토큰 / 28.77초**를 쓴 반면 `opencode` clean은 **2,105 토큰 / 6.59초**였습니다. OpenCode Go가 공식 지원하는 `pi`(`pi -p`)를 직접 측정하면, 이 오버헤드가 `pi` 코어의 설계 탓인지 `omp`의 확장/프롬프트 때문인지 정확히 분리할 수 있습니다.
- **연동 방법**: `npx @opencode/console setup pi` 또는 OpenAI-compatible provider 설정 후 `pi -p` 헤드리스 실행.

#### 3) `aaif-goose/goose` (선언형 YAML Recipe + Rust + MCP)
- **왜 테스트해야 하는가**: 현재 `omp-start`는 `core/omp_runner.py` 파이썬 오케스트레이터로 프롬프트 조립·재시도·격리를 직접 관리합니다. Linux Foundation(AAIF) 산하의 `goose`는 **`goose run --recipe <yaml>`**과 내장 **`max_turns`** 설정만으로 턴 상한·모델·확장 도구를 선언형으로 고정할 수 있어, 커스텀 파이썬 래퍼 유지보수 비용을 줄일 수 있는지 검증 가치가 큽니다.
- **OpenCode Go 연동 설정 (`~/.config/goose/custom_providers/opencode-go.json`)**:
  ```json
  {
    "name": "opencode-go",
    "engine": "openai",
    "display_name": "OpenCode Go",
    "api_key_env": "OPENCODE_API_KEY",
    "base_url": "https://opencode.ai/zen/go/v1/chat/completions",
    "models": [
      { "name": "glm-5.3-flash", "context_limit": 1000000 },
      { "name": "qwen3.8-flash", "context_limit": 1000000 }
    ],
    "supports_streaming": true,
    "requires_auth": true
  }
  ```
- **주의할 점**: `GOOSE_MAX_TURNS` 또는 Recipe `settings.max_turns`로 상한을 걸고, `--output-schema`가 없으므로 후처리 JSON 파서가 필요합니다.

#### 4) `microsoft/FreeHand` ("The Bitter Lesson" 극한 경량 대조군)
- **왜 테스트해야 하는가**: CBRD-29210에서 가장 뚜렷했던 교훈은 **"무거운 에이전트 플러그인과 장황한 도구 안내를 걷어낼수록 속도·정확도·토큰 효율이 동반 상승한다"**는 점이었습니다. `FreeHand`는 도구 안내나 워크플로우 스캐폴딩을 거의 없애고 **단일 `bash` 툴 + ~200단어 시스템 프롬프트 + 내장 컨텍스트/비용/시간 미터**만 남긴 극단적 미니멀 하네스입니다. OpenCode Go의 `glm-5.3-flash`처럼 도구 호출이 빠른 모델이 스캐폴딩 없이 어디까지 성능을 내는지 확인하는 완벽한 과학적 대조군이 됩니다.
- **실행 예시**:
  ```bash
  freehand --provider openai-chat \
    --api-base "https://opencode.ai/zen/go/v1" \
    --api-key-env OPENCODE_API_KEY \
    --model glm-5.3-flash \
    "Analyze the PR diff in /path/to/worktree and print JSON findings."
  ```
- **주의할 점**: 단일 `bash` 툴 구조이므로 읽기 전용 실험 시 OS/worktree 격리(쓰기 권한 없는 작업 복사본 또는 컨테이너)를 호출 측에서 보장해야 합니다.

### 4-4. Tier 2 특화 후보 & 제외 대상

- **Tier 2 후보 활용처**:
  - **`NousResearch/hermes-agent`**: 로컬에 `v0.23.3`이 이미 설치되어 있으나 최신 릴리즈가 `v1.0.8`이므로 업그레이드 후 테스트가 필요합니다. `--ignore-user-config`, `--ignore-rules`, `--worktree`, `-t TOOLSETS`, `--usage-file`을 지원하며, 단발성 CI보다 세션 간 학습·메모리 축적형 개인 보조 에이전트 테스트에 맞습니다.
  - **`1jehuang/jcode`**: `jcode provider add my-go --base-url https://opencode.ai/zen/go/v1 --model glm-5.3-flash --api-key-stdin` 후 `jcode --provider-profile my-go auth-test`로 즉시 연결 검증이 가능한 Rust 하네스로, 병렬 멀티에이전트 지연시간 측정에 적합합니다.
  - **`QwenLM/qwen-code`**: OpenCode Go 내 `qwen3.8-flash` / `qwen4-max` 모델이 자사 전용 CLI(`qwen -p`)와 만났을 때 범용 하네스(`opencode`/`omp`) 대비 적중률이 오르는지 확인하는 용도입니다.
  - **`OpenHands/OpenHands`**: 경량 읽기 전용 PR 리뷰에는 과하지만, 실제 CUBRID를 컨테이너 안에서 빌드하고 실패 테스트를 고치는 중량급 Track 2/3 확장 시 유력한 후보입니다.
- **검토 후 보류/제외한 유명 프로젝트**:
  - **`charmbracelet/crush`** (`29,804★`, Go, `v1.1.0`): **FSL-1.1-MIT**(2년 후 MIT 전환, 상용 경쟁 제한 포함) 라이선스 + 대화형 TUI 중심이라 무인 배치 서베이 우선순위에서 제외했습니다.
  - **`Aider-AI/aider`** (`50,521★`, Python): 마지막 push가 `2026-05-22`로 최근 7개월간 업데이트가 정체됐고, 대화형 Git 페어 프로그래밍에 특화돼 있어 최신 자율 하네스 비교군에서 제외했습니다.
  - **`cline/cline`** (`72,284★`, TypeScript, `v4.1.30`, Apache-2.0): VS Code/IDE 사이드바 확장 중심이라 경량 헤드리스 배치 목적과 결이 다릅니다.
  - **`tailcallhq/forgecode`** (`7,641★`, Rust, `v2.14.0`, Apache-2.0): 훌륭한 Rust CLI 대안이지만, 같은 Rust 진영의 `codex`·`goose`·`jcode` 대비 생태계와 헤드리스 문서화가 상대적으로 작아 후순위로 두었습니다.

---

## 5. 상황별 선택 가이드 ("Choose X when...") & 차기 실험 로드맵

### 5-1. Choose X when...
- **지금 당장 CI/PR 스키마 강제 배치에 투입할 Rust 바이너리가 필요하면 → `openai/codex`** (`codex exec --output-schema -s read-only --ignore-user-config --ephemeral`)
- **`omp`가 왜 2-파일 프로브에 28.8초나 썼는지 코어/확장 원인을 해부하려면 → `earendil-works/pi`**
- **파이썬 래퍼 대신 선언형 YAML Recipe와 MCP 표준으로 야간 자동화를 묶으려면 → `aaif-goose/goose`**
- **프롬프트·도구 오버헤드를 0에 가깝게 줄였을 때 `glm-5.3-flash`의 순수 체력을 보려면 → `microsoft/FreeHand`**
- **실제 컨테이너 샌드박스 안에서 CUBRID 빌드+수정+테스트까지 자율 수행시키려면 → `OpenHands/OpenHands`**

### 5-2. 권장 2단계 실험 로드맵 (`CBRD-29207` 3차 Sub-task 후보)
1. **Phase 1 — 설치 0분 스모크 (즉시 가능)**:
   - 이미 로컬에 설치된 **`codex-cli 0.179.0`**에 `[model_providers.opencode-go]`를 연결해 `Probe B`와 동일한 2-파일 읽기 프로브 + Track 1(PR #9208, #9217 `glm-5.3-flash`) + Track 2를 돌려 **`opencode` clean(150s/187s/46s) vs `omp` vs `codex`** 3자 비교를 먼저 확보합니다.
   - 필요 시 로컬 `hermes`도 `v1.0.8` 이상으로 갱신 후 동일 프로브 1건만 병행 측정합니다.
2. **Phase 2 — 설계 철학 대조 벤치마크**:
   - `pi` (`omp` 업스트림 대조) + `goose` (Recipe 자동화) + `FreeHand` (단일 bash 극한 경량) 3종을 동일 `glm-5.3-flash` + 10턴/스텝 상한 + 동일 Worktree 격리 조건으로 측정하면, **현재 에이전트 하네스 4대 패러다임(상주 서버형 `opencode` · 가드레일형 `omp`/`codex` · Recipe/MCP형 `goose` · 무스캐폴딩형 `FreeHand`)** 비교가 완성됩니다.
