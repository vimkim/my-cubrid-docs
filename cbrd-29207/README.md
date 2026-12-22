# CBRD-29207: AI 코딩 에이전트 모델·하네스 에코시스템 및 비용 효율화 서베이

- **상위 JIRA EPIC**: [CBRD-29207](https://jira.cubrid.org/browse/CBRD-29207)
- **관련 이슈**: [CBRD-26556](https://jira.cubrid.org/browse/CBRD-26556), [CBRD-26724](https://jira.cubrid.org/browse/CBRD-26724)

## Documents

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [opencode-go-experiment-report.md](opencode-go-experiment-report.md) | OpenCode Go($10/월) 기반 모델·하네스 분리 실험, Track 1~3 실측, `omp` 튜닝 A/B, Greptile/Claude CLI 경제성 비교 및 차트 3종 | 2026-12-21 | 2026-12-21 | AI 에이전트 저비용 오프로드 및 모델-하네스 분리 실효성 검증 공유 |
| [opencode-vs-omp-survey.md](opencode-vs-omp-survey.md) | `opencode` v2.5.1 vs `omp` v19.7.0 아키텍처, 무비용 부팅 지연, 플러그인 1턴 토큰 오버헤드, Track 1~3 공정 1:1 벤치마크 및 차트 3종 | 2026-12-21 | 2026-12-21 | 두 하네스의 런타임 특성·속도·제어력 정량 비교 및 실무 역할 분리 가이드 수립 |
| [opencode-go-harness-candidates.md](opencode-go-harness-candidates.md) | CBRD-29210(`opencode` vs `omp`) 최종 판정, CBRD-29208 재측정 판단, OpenCode Go 연동 프로토콜 및 `/my-repo-find` 검증 차기 하네스 8종 비교 | 2026-12-22 | 2026-12-22 | CBRD-29210/29208 의사결정 정리 및 OpenCode Go 기반 차기 테스트 하네스 선정 |
| [harness-matrix-and-greptile-parity.md](harness-matrix-and-greptile-parity.md) | 4-하네스(`codex`·`pi`·`omp`·`opencode`) 성능 매트릭스, Claude 5.5/5.6·Greptile 동등성 의미 감사, 공개 CBRD 30건 중복 판별 실측 및 차트 4종 | 2026-12-22 | 2026-12-22 | 4-하네스 비교 및 OpenCode Go vs Greptile·Claude 5.5/5.6 정량 실효성 검증 |
| [cto-brief-opencode-go-roi.md](cto-brief-opencode-go-roi.md) | CTO 보고용 의사결정 요약서: Greptile/Claude(5.5·5.6) 비교 결론, 10/30인 TCO·ROI, JIRA 중복 판별 가성비, 기업 도입 거버넌스 | 2026-12-22 | 2026-12-22 | OpenCode Go 회사 비용 지불 및 계층형 오프로드 도입 타당성 보고 |
