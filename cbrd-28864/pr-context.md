# CBRD-28864 PR draft context

- Ticket: CBRD-28864 (`Confirmed`, Minor)
- Source: CUBRID/cubrid worktree branch `CBRD-28864`, `SOURCE_COMMIT` `0da94b89a066848b4f2bcaf6c88cdf232ef8d829`, on `origin/develop` `ef1c2b9b92`.
- Source push routing: `vk` (github.com/vimkim/cubrid), branch `CBRD-28864`. The remote branch does not exist yet.
- Target: `CUBRID/cubrid`, base `develop`. Operation: create. No existing PR for this head.
- Proposed title: `[CBRD-28864] Remove dead css_check_ha_log_applier_working check`
- Body: `cbrd-28864/pr-body.md` (no separate explanation document)
- Testcase: `cubrid-testcases-private-ex` local branch `CBRD-28864` at `b3b81c60779e58543f0f8f2726b2abfb7ea182a8`, `shell/_06_issues/_26_2h/cbrd_28864`. No change for `cubrid-testcases`.

## Verification evidence (local)

- Pre-fix `debug_gcc` (`ef1c2b9b92`): `cbrd_28864` failed V3 and V4 as expected (attempt `261223-jucamh5b`, V1/V2/V5/V6 OK, V3/V4 NOK).
- Post-fix `debug_gcc` (`0da94b89a0`):
  - `cbrd_28864`: PASS 1/1 (attempt `261223-g18z_ewf`).
  - `cbrd_28251`: PASS 1/1 (attempt `261223-76zy72cb`).
- Post-fix `release_gcc` (`0da94b89a0`):
  - `server_support.c.o` compiled cleanly under GCC 11.5 `-O2 -DNDEBUG -Wall -Werror`.
  - Full `release_gcc` build (local CMake cache `-Wno-error=return-local-addr` for unrelated `src/object/object_domain.c:3624`) + `cbrd_28864`: PASS 1/1 (attempt `261223-oypun8b6`).
- `cubrid-tc-rules-check --strict`: PASS (0 errors, 0 warnings).

## Static check (`cubrid-static-check origin/develop HEAD`)

| Check | New |
| --- | --- |
| cppcheck | 0 |
| clang-tidy bugprone | 0 |
| duplicated code | 0 |
| complexity flags | 0 |

Disposition: all three modified functions decreased in complexity and length (`css_change_ha_server_state` CCN 49->48, `css_notify_ha_log_applier_state` 12->10, `css_transit_ha_server_state` 8->7).

## Standing authorization

Covered by `cubrid-vimkim.md` standing authorization (2026-12-23) and user approval of `plan.md` in this session.

## Publication record

- Engine Draft PR: https://github.com/CUBRID/cubrid/pull/9442 (`vk/CBRD-28864`, synced head `0b05b2fe30b1ffb4871cec4139e2273d6c65bad9`, merged `origin/develop` `683b9d6af7983b1ed502048872ed40e1436e825f`)
- Private TC PR: https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6106 (`tc/pr-9442`, reviewer `hornetmj`, commit `4eeee47ae961c2338bdb2c5bafafedba675f4392`)
- Public TC PR: https://github.com/CUBRID/cubrid-testcases/pull/5344 (`tc/pr-9442`, empty draft kept open for `tc-pin`)
- JIRA: `CBRD-28864` transitioned `Confirmed -> Analysis`
- Verification summary:
  - Pre-fix `debug_gcc` (`ef1c2b9b92`): `cbrd_28864` NOK on V3/V4 as expected (`261223-jucamh5b`).
  - Post-fix `debug_gcc` (`0da94b89a0`): `cbrd_28864` PASS 1/1 (`261223-g18z_ewf`), `cbrd_28251` PASS 1/1 (`261223-76zy72cb`).
  - Post-fix `release_gcc` (`0da94b89a0`): `cbrd_28864` PASS 1/1 (`261223-oypun8b6`).
  - Merged-head `debug_gcc` (`0b05b2fe30`): `cbrd_28864` PASS 1/1 (`261223-5nunvdho`, all 6 checks OK, 0 coredumps).
  - `cubrid-static-check origin/develop HEAD`: 0 new issues (re-verified on merged head `0b05b2fe30`).
  - `cubrid-tc-rules-check --strict`: PASS (0 errors, 0 warnings).
  - `cubrid-pr-tc-base-check --pr 9442`: PASS (Public: PASS, Private: PASS).
- Orchestration (`cubrid-pr-flow`): `started` on head `0b05b2fe30b1ffb4871cec4139e2273d6c65bad9`, CI `/run all` queued (`request_id: 335`, comment `#7983884349`), self-review attempt 2 running (`t81`), Greptile requested, `cubrid-wf` `PR_GATE (review=running ci=running)`.

## Review fix round (`b8d08a3045`, F1 + TC-1..TC-6)

- Addressed blocking findings from `cbrd-28864/code-review.md` (F1 P2 concurrent drain race, TC-1 applier registration proof in verdict, TC-2 leftover cleanup) and minor items TC-3..TC-6.
- Engine head: `b8d08a3045ca4be61b8c47b83975c84310ba48da` (touches `src/connection/server_support.c` and `src/transaction/boot_sr.c`, `codestyle.sh` clean, `cubrid-static-check origin/develop HEAD` 0 new issues).
- Private TC commit: `8d9ebb38ce` on `origin/tc/pr-9442` (`cubrid-tc-rules-check --strict` PASS: 0 errors, 0 warnings).
- Verification:
  - Unpatched `0b05b2fe30` (`debug_gcc`): TC-1 missing copylog probe caught `cbrd_28864-3 : NOK` and F1 reproduced `cbrd_28864-5 : NOK` (`261223-3rq6mvvb`).
  - Pre-fix base `683b9d6af798` (`debug_gcc`): `cbrd_28864` NOK on V3, V4, V7 (`261223-smuagzr6`).
  - Post-fix `b8d08a3045` (`debug_gcc`): `direnv exec . just build-and-install` + `just ctest` (0 tests under `debug_gcc`), `cbrd_28864` PASS 1/1 (`261223-csbuu72d`, all 7 verdicts OK, clean `databases/`, 0 coredumps), TC-1 negative probe NOK (`261223-xpd7z4rs`, V3 NOK with empty access log), `cbrd_28251` PASS 1/1 (`261223-kc11ayzl`).
  - Post-fix `b8d08a3045` (`release_gcc`): `server_support.c` and `boot_sr.c` compiled with 0 warnings, `cbrd_28864` PASS 1/1 (`261223-n0tj97sa`, all 7 verdicts OK, clean `databases/`, 0 coredumps). Presets and `cub-workenv` restored to `debug_gcc`.

## Review fix round (`0c73a2bab5`, F2 + F3 + TC-7..TC-10 + Greptile P2)

- Addressed `cbrd-28864/code-review-attempt3.md` blocking findings F2/F3 (avoiding `CSECT_HA_SERVER_STATE` lock unless `ha_Server_state == HA_SERVER_STATE_TO_BE_STANDBY`), TC-7 (line 2 description block), minor findings TC-8/TC-9/TC-10/TC-5/E-1/E-2, and Greptile thread `PRRT_kwDOAxqu787IABRf` (`CSS_HA_STATE_CHECK_WHENCE` enum in `src/connection/server_support.h`).
- Engine head: `0c73a2bab5` (`src/connection/server_support.h`, `src/connection/server_support.c`, `src/transaction/boot_sr.c`), `codestyle.sh` clean, `cubrid-static-check origin/develop HEAD` 0 new issues.
- Private TC commit: `e99aa18f9c` on `origin/tc/pr-9442` (`cubrid-tc-rules-check --strict` PASS: 0 errors, 0 warnings).
- Verification:
  - `debug_gcc` (`0c73a2bab5`): `direnv exec . just build-and-install` + `just ctest` (0 tests under `debug_gcc`), `cbrd_28864` PASS 1/1 (`261223-egix08w5`, Verdicts 1–7 all OK, Scenario 2 `xtrace` `copylog_2h` count=21, clean `databases/`, 0 coredumps).
  - Direct F2 verification (`0c73a2bab5`, `debug_gcc`): 1-node standby, `max_connection_worker=4`, 16 `RO` broker CAS sessions -> `cubrid changemode -m maintenance` finished in `5172 ms`, `unclosed_err_hits=0`.
  - Direct F3 verification (`0c73a2bab5`, `debug_gcc`): 1-node active (`cubrid heartbeat start`), `max_connection_worker=1`, sync `copylogdb`, 6 `csql` churn loops over 20s -> `commits=492 stalls=0 max_gap_sec=0.599`.
  - `release_gcc` (`0c73a2bab5`): `boot_sr.c` and `server_support.c` compiled cleanly with 0 warnings, `cbrd_28864` PASS 1/1 (`261223-n27i5kn4`, Verdicts 1–7 all OK, `copylog_2h` count=21, clean `databases/`). Presets and `cub-workenv` restored to `debug_gcc`.

## Review fix round (`205ee22842`, F4 + TC-11 + TC-12 + TC-6)

- Addressed `cbrd-28864/code-review-attempt4.md` blocking findings F4 (2PC prepared loose-end transaction sticking `TO_BE_STANDBY` after client disconnect in `logtb_count_clients`), TC-11 (`prepare_db_and_copylog` waiting for `HA file status : SYNCHRONIZED` and retrying `applylogdb` in Scenario 2 if dropped early by `TO_BE_STANDBY` server), and minor items TC-6 (`applier_1h.conf` `ha_mode=off` comment), TC-12 (`Add shell testcase for ...` squash message & Scenario 1 vs 2 bullet split on PR #6106), plus Verdict 6 F4 coverage (`PREPARE TO COMMIT`).
- Engine head: `205ee22842` (`src/transaction/log_tran_table.c`, `codestyle.sh` clean, `cubrid-static-check origin/develop HEAD` 0 new issues).
- Private TC commit: `5aa06d59f1` on `origin/tc/pr-9442` (`cubrid-tc-rules-check --strict` PASS: 0 errors, 0 warnings).
- Verification:
  - Pre-fix `0c73a2bab5` (`debug_gcc`): `cbrd_28864` failed Verdict 6 (`261223-j_7jzwv4`, stuck in `to-be-standby`, all other verdicts 1–5 and 7–8 OK).
  - Post-fix `205ee22842` (`debug_gcc`): `build-and-install` (0 warnings) + `ctest` (0 tests under `debug_gcc`), `cbrd_28864` PASS 1/1 across 3 consecutive runs (`261223-axljchre`, `261223-ehhshixc`, `261223-2zci54yt`, Verdicts 1–8 all OK, Scenario 2 `xtrace` `copylog_2h=23`, clean `databases/`, 0 coredumps).
  - Direct F2 verification (`205ee22842`, `debug_gcc`): `elapsed_ms=5151`, `unclosed_err_hits=0`.
  - Direct F3 verification (`205ee22842`, `debug_gcc`): `commits=713`, `stalls=0`, `max_gap_sec=0.253`.
  - Post-fix `205ee22842` (`release_gcc`): full build-and-install with 0 warnings/errors in `build.log`, `cbrd_28864` PASS 1/1 (`261223-_sdy21a7`, Verdicts 1–8 all OK, `SYNCHRONIZED` + applier check intact). Presets and `cub-workenv` restored to `debug_gcc`.
