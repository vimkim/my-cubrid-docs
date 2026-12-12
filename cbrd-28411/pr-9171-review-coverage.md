# Coverage: review of CUBRID/cubrid#9171 at `22b50a9bdc`

This table belongs to [pr-9171-review.md](pr-9171-review.md).

- Comparison: merge base `16bb2dccdc0c13f485111238d9e414f7b944a0ab` to head `22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf`.
- Patch sha256: `fdc0b372681b3fec4c24971c0f3c098f1915e76f54f9f7307a5309e0a810d7d8`.

## Changed paths and invariants

| Path / invariant | Owner (second) | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `build.sh` getopts: `-h` and `-?` exit 0; unknown option and missing argument exit 1 | Systems | Level 4 probes; coordinator replayed `-h` | Holds | none |
| `build.sh` every checked option or target fails before `mkdir` or `clean` (S-1) | Systems (Compatibility, Q1) | Level 4 sentinel probes on head and base, coordinator replay | Holds for `-t`, `-m`, `-g`, `-C`, `-x`, `-z` and targets. `-s` without `src/` and `-j` are not checked (R-1, same as base). | Optional doc wording fix (R-1) |
| `build.sh` `-x on/off`, `-z` comma or space, `-C clang-<N>`, `-t 32` rejection, `all` expansion (S-2) | Systems | Level 4 with stubbed cmake and cpack | Holds | none |
| `build.sh` `-v` early return and `print_*` `-eq 1` (S-3) | Systems | Level 4; base vs head output byte-identical | Holds | none |
| Existing callers and output parsers (S-4, S-5) | Compatibility (Systems, Q1) | Level 2 caller list plus level 4 probes for each shape; entrypoint filter patterns checked against real output | Holds | none |
| Bare `-x` back-compat (R-3) | Compatibility (Systems) | Level 4 | Intentional break, no known caller | Release-note mention (optional) |
| `-c "-DSUPPORT_XA=false"` still disables XA (S-6) | Compatibility | Level 4 on a toy CMake project | Holds | none |
| `pl_engine/CMakeLists.txt` `pl_unittest -PbuildDir` (S-7) | Compatibility | Level 3 (Gradle 8.1.1 javap) plus the observed `pl_build` layout | Holds; incremental and no-clobber behavior not run (U-1) | Optional check U-1 |
| `docs/build.md` | Compatibility (Systems) | Source comparison with the head script | Accurate except the overclaim (R-1) | Optional (R-1) |
| `pl_engine/AGENTS.md` | Compatibility | Source comparison | Accurate; `-PcubridJdbcPath` wording is a nit | none |
| Out-of-diff stale comment `src/base/lockfree_transaction_reclaimable.hpp:98` | Systems and Compatibility | Level 2 | Stale (R-2) | Optional reword |
| Concurrency, storage and performance, recovery, HA | N/A | No engine source, page, log or replication code changed | Not applicable | none |

## Shared challenge

**Q1:** Is a previously valid invocation now rejected or changed in meaning, and does any invalid invocation still reach `mkdir` or `clean` before failing?

| Seat | Model | Independent answer |
|---|---|---|
| Systems | Claude Opus | Only intended changes are rejected or changed (bare `-x`, `-t 32`, internal targets, `-z owfs`, `-h` exit code). `-s` without `src/` and `-j` still reach `mkdir` or `clean`; both are pre-existing. |
| Compatibility | Claude Sonnet | Same set. No in-repo or local external caller uses any of them. Same remaining `-s` and `-j` gaps. |

## Not covered

- No real CMake, Ninja, Make or Gradle build of CUBRID, and no `ctest` (user constraint: server memory).
- bash 4.2 was not tested directly.
- Whether the published `cubridci` CI image matches the checked entrypoint revision is unknown (U-2).
