# CBRD-26939: CDC and flashback read OOS values from the log

- Issue: [CBRD-26939](http://jira.cubrid.org/browse/CBRD-26939)
- Related PRs:
  - [CUBRID/cubrid#8913](https://github.com/CUBRID/cubrid/pull/8913) (author H2SU)
  - TC PR [CUBRID/cubrid-testcases-private-ex#5394](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5394)
  - Earlier deferred attempt in [CUBRID/cubrid#7990](https://github.com/CUBRID/cubrid/pull/7990)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-8913-review-370e7d1a.md](pr-8913-review-370e7d1a.md) | Round-2 (delta) review of PR #8913 at head `370e7d1a84` and TC PR #5394 at `60aa41a0dd`: R1/U1 fixed and replayed, verdict no confirmed findings, remaining non-blocking risks (RET-1, HW-1, HW-3, PRE-1) | 2026-12-10 | 2026-12-10 | Re-review after the author's response to round 1 |
| [pr-8913-review.md](pr-8913-review.md) | Code review of PR #8913 at head `051b23b0b7` and TC PR #5394 at `78eceefcc`: verdict, confirmed CDC resume gap R1, unverified risks, runtime checks | 2026-12-08 | 2026-12-08 | First review requested from vimkim |
| [2940b1c_codex/diagnosis-and-design.md](2940b1c_codex/diagnosis-and-design.md) | Early diagnosis of the CDC/OOS failure and a proposed design | 2026-09-10 | 2026-09-10 | Investigation for the earlier attempt |
| [CBRD-26939-durable-cdc-history_68c6d0b_codex.md](CBRD-26939-durable-cdc-history_68c6d0b_codex.md) | Durable supplemental-image design (ADR-0004 direction) at `68c6d0b` | 2026-09-08 | 2026-09-08 | Earlier attempt, later deferred by ADR-0005 |
| [CBRD-26939-durable-cdc-history_7d97d4b_codex.md](CBRD-26939-durable-cdc-history_7d97d4b_codex.md) | Earlier revision of the durable-image report at `7d97d4b` | 2026-09-08 | 2026-09-08 | Historical snapshot |
| [CBRD-26939-history-activation_9960c7f_codex.md](CBRD-26939-history-activation_9960c7f_codex.md) | Activation and compatibility notes for the earlier design at `9960c7f` | 2026-09-08 | 2026-09-08 | Earlier attempt, superseded |
