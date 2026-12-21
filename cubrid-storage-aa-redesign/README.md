# CUBRID Storage·MVCC·Log 재설계와 Active-Active 제안

CUBRID `develop` `dd84074ab8` (2026-12-10)의 Storage, Vacuum/MVCC, Logging/Recovery/HA를 읽기 전용으로 감사했다. 그 결과로 Active-Active(AA) 모델을 선택하고 단계별 리팩토링·재설계 로드맵을 제안한다. 결함 97건은 각각 `file:line` 증거를 가진다. 권고는 Shared-Nothing Multi-Master(b)이며, 첫 단계는 Partitioned-Write AA다. Shared-Storage AA(a)는 연구 트랙으로 보류하고, 현 HA 확장(c)은 목표가 아닌 이행 수단으로 쓴다. work-tracker #1258에서 추적한다. 관련 PR이나 JIRA 이슈는 아직 없다.

Last modified: 2026-12-22, Asia/Seoul.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [proposal.md](proposal.md) | 한국어 프로젝트 제안서: 요약, 10개 근본 결함 주제, AA 모델 비교와 결정, Phase 0/A/B/C 로드맵과 의존 그래프, 위험, 의사결정 요청, Phase 0 항목 분류 정정과 JIRA 이슈(9.3절) | 2026-12-13 | 2026-12-22 | AA 아키텍처 선택과 기반 재설계 착수를 결정하기 위해 |
| [factcheck-2026-12-22.md](factcheck-2026-12-22.md) | `develop` `ee957d8b63` (`2026-12-15`) 기준 코드 팩트체크 추록 (`#9050`·`#8731` 머지 반영, `V23`/`AA-24` 재평가, `LOG_CS`/`pgbuf`/HA 정정) | 2026-12-22 | 2026-12-22 | `dd84074ab8` 원문 보존 및 최신 `develop` 코드 근거와 동기화하기 위해 |
| [appendix-a-storage.md](appendix-a-storage.md) | Storage 결함 S01–S25: slotted page와 slot undo, 물리 OID, page buffer와 DWB, space manager, lock manager (영어 원문) | 2026-12-13 | 2026-12-13 | 제안서 Storage 주장의 코드 증거 |
| [appendix-b-vacuum-mvcc.md](appendix-b-vacuum-mvcc.md) | Vacuum/MVCC 결함 V1–V23: MVCCID, active set, 커밋 가시성, horizon, log-driven vacuum, OOS 회수 (영어 원문) | 2026-12-13 | 2026-12-13 | 제안서 Vacuum/MVCC 주장의 코드 증거 |
| [appendix-c-logging-recovery-ha.md](appendix-c-logging-recovery-ha.md) | Logging/Recovery/HA 결함 LG-01–10, HA-01–08, RC-01–07: LSA와 LOG_CS, 물리 로깅, 복제 레코드, applylogdb, 복구 (영어 원문) | 2026-12-13 | 2026-12-13 | 제안서 Log/HA 주장의 코드 증거 |
| [appendix-d-aa-context.md](appendix-d-aa-context.md) | AA 컨텍스트 AA-01–24: 기존 문서·JIRA 조사, catalog/DDL/serial/OID/lock/broker/heartbeat 전제, 모델 비교 초안 (영어 원문) | 2026-12-13 | 2026-12-13 | 기존 지식 위에서 AA 제약을 정리하기 위해 |
