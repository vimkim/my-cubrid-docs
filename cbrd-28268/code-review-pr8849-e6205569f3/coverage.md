# Coverage Matrix: CUBRID/cubrid#8849 (CBRD-28268, Minor-Verification)

- **Snapshot:** base / merge-base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`, prior head `cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`, current head `e6205569f3c10af1199401d7faf664a17622fd2b`
- **Prior Engine Coverage:** Carried forward from [Attempt 4 coverage (`cedfa7b46f`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-cedfa7b46f/coverage.md) (0 engine files changed in `cedfa7b46f..e6205569f3`).

## Changed-File Coverage

| Changed Path | Primary Owner | Invariant Checked | Evidence | Result | Remaining Action |
|---|---|---|---|---|---|
| `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (delta `168-180`, `replace` mode) | Coordinator | `bash -n` syntax, `shellcheck`, 6 boundary rejection cases (`4K:987/3949`, `8K:2011/8045`, `16K:4059/16237`), `databases.txt` immutability, all 4 modes within `TIMEOUT 60` (`replace` `21.32s`) | Level 5 (`evidence/script-oos-threshold.log`) | **Passed 4/4 modes** (`8K` & lower-bound minor note resolved) | None |
| `src/transaction/boot_sr.c`, `src/storage/*`, `unit_tests/oos/CMakeLists.txt` | Carried from Attempt 4 (`cedfa7b46f`) | Zero delta (`git diff --name-only cedfa7b46f..e6205569f3` empty for `src/` and `CMakeLists.txt`) | Attempt 4 `systems-boot`, `storage-oos-recovery`, `cubrid-static-check`, `replay_a4_probes.log` | **Clean** | None |

## Not-Applicable Domains

- **Concurrency, Recovery, HA:** Reconfirmed non-applicable (delta modifies only an `SA_MODE` CLI shell test script).
