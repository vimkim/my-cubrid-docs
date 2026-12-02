# PR Delta Review Manifest — CUBRID/cubrid#8868 (`bcb153670b`)

- **Repository**: `CUBRID/cubrid`
- **PR**: `https://github.com/CUBRID/cubrid/pull/8868` — `[CBRD-28429] Let the page batch's aggregate, projection and hash GROUP BY read a cached scan's page copy`
- **Linked TC PR**: `https://github.com/CUBRID/cubrid-testcases/pull/4613` (`tc/pr-8868` @ `39781b2dab3732c28626f5b5bcdc1b473f20cdf1`)
- **Comparison mode**: PR merge-base vs updated head (`git diff fc874e82ad819596628c9503d260dfd7b7b0756a bcb153670b898425a66e42205f089f94ed426cad`)
- **Base SHA (`develop`)**: `fc874e82ad819596628c9503d260dfd7b7b0756a`
- **Merge-base SHA**: `fc874e82ad819596628c9503d260dfd7b7b0756a`
- **Head SHA**: `bcb153670b898425a66e42205f089f94ed426cad` (clean merge of `develop` over `[QEB-1]` fix commit `74ef49ad0cc5a3e425aa6e244ffd39317176472f`)
- **Prior Baseline Review**: [`code-review-pr8868-2b54dce`](../code-review-pr8868-2b54dce/manifest.md) (`7249e2e4b4..2b54dce630`)
- **Snapshot time**: `2026-12-02T22:17:00+09:00`
- **Review mode**: Coordinator delta verification of `74ef49ad0` + `develop` merge `bcb153670b`, inheriting cleared storage/scan proofs from the 5-seat `2b54dce630` review (`heap-copy-lifecycle`, `heap-concurrency-vacuum`, `heap-scan-contract`, `query-expr-boundary`, `build-repro-tc-ci`).
- **Telemetry**: Token usage telemetry unavailable (`unknown`).
