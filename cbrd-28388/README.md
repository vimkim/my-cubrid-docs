# CBRD-28388: register every enabled C/C++ unit test with ctest

- Issue: http://jira.cubrid.org/browse/CBRD-28388
- Engine PR: [CUBRID/cubrid#8905](https://github.com/CUBRID/cubrid/pull/8905), "[CBRD-28388] Run every enabled C/C++ unit test under ctest and make the tests report failures", by InChiJun

## Documents

| Document | Contents |
|---|---|
| [pr-8905-review.md](pr-8905-review.md) | Code review of #8905 at head `0b8dffe63ee6`, 2026-12-03; the delta to `10f9ff390099` adds only a docs row. Verdict: P3 only, non-blocking. F1: the newly registered `test_log_prior_inflight` fails intermittently when CPU is scarce. F2: `test_lockfree` exits 0 on an unknown sub-option. Also suggestions S1-S5. |
