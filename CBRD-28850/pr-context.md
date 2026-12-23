# PR Draft Context: CBRD-28850

- **Ticket**: `CBRD-28850` (status `Confirmed` on 2026-12-22)
- **Operation**: `create` (Draft PR). No PR exists for the branch.
- **Target repository / base**: `CUBRID/cubrid` / `develop`. The branch is based on `f3a59a05bd`; `develop` was one commit ahead (`8b3df338a9`) when this was written.
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-28850`
- **SOURCE_COMMIT**: `0f94c60453beb59e62347ee8f97ebb6481e8b630`
- **Observed remote head**: `7324d3a7aa43d42a292b015cd371df2be17559a6` (the proof of concept, not an ancestor of `SOURCE_COMMIT` after the rebase)
- **Proposed title**: `[CBRD-28850] Stop 3rdparty builds from blocking the engine`
- **Docs branch / integration branch**: `docs/CBRD-28850-pr` -> `main`
- **Repo-relative paths**: `CBRD-28850/README.md`, `CBRD-28850/pr-body.md`, `CBRD-28850/pr-context.md`
- **TC repositories**: no changes. The plan assigns the new checks to `unit_tests`.

## Operations that need confirmation

1. Push `7324d3a7aa` to `vk/CBRD-28850-poc`. The pending request to measure on the CI runner names that commit.
2. Push `SOURCE_COMMIT` to `vk/CBRD-28850` with `--force-with-lease=CBRD-28850:7324d3a7aa`, because the rebase rewrote the branch.
3. Create the Draft PR, assigned to `vimkim`.
4. Move the JIRA issue from `Confirmed` to `Analysis`.
5. Run `cubrid-pr-flow start`.

## Local verification (2026-12-22)

The builds ran at `86734d8938`. `SOURCE_COMMIT` adds only a wording change in `3rdparty/README.md`. The full `ctest` run used `SOURCE_COMMIT`.

| Check | Result |
| --- | --- |
| GCC 8.5 release, `build.sh` build, install and packages (tarball, shell, cci) | passed; 1,596 objects checked, 0 violations, 0 barriers, 0 unchecked |
| GCC 8.5 debug, `UNIT_TESTS=ON`, clean build | 0 failures; 1,736 objects checked, same zeros; both new tests passed |
| GCC 11.5 debug, clean build | 1,596 objects checked, same zeros |
| The same check on the build before the change | fails: 273 barriers over 43 targets |
| Build directory from before the change, built again with the new sources | passed; 0 objects read the old `3rdparty/include/oneapi` |
| Installed files, 378 entries (debug) | same list and modes |
| `NEEDED` of 136 ELF files (debug) | same |
| Exported symbols | same, except array lengths in names of `libcubrid` and `libcubridsa` |
| Symbols of 7 static 3rdparty libraries | same |
| `ctest` with the OOS, slotted page and page buffer options, GCC 11.5 debug | 102 of 103 passed |
| `WITH_LIBEXPAT=SYSTEM`, configure only, with a placeholder archive | works; fails on `develop` with a missing `libexpat` target |
| `cubrid-static-check` | nothing to check: no C/C++ file under `src/` changed |

- `test_oos_vacuum_server` failed with -1 instead of -1396. That is the regression recorded in [CBRD-29089](../cbrd-29089/pr-context.md). A debug build of `develop` at `f3a59a05bd` fails at the same line, with the same values and SIGTRAP.
- The first `ctest` run had 91 failures because `CUBRID_DATABASES` was empty at configure time. The run above followed after the environment was set up.
- `ninja clean` exits 1 because it cannot remove the rapidjson include directory. It did so before the change too. The libraries build again afterwards.

## Not verified

- Windows builds, regression suites, the CI runner, and the rpm, source and JDBC packages. The scratch checkouts had no JDBC or manager submodule.
- Local GCC 11.5 release builds and some Catch2 tests do not compile on `develop` either, so GCC 8.5 covered them.
- Python 3.7 itself: the self-test ran with 3.8, 3.9 and the host's newer version.
- Build time was not measured again. The figures in the body are the proof-of-concept measurements in [fedora-desktop-build-benchmark.md](fedora-desktop-build-benchmark.md).

## Published result (2026-12-23 KST)

- **Authorization**: `"pr-body.md를 검토한 뒤 문제가 없으면 5가지를 승인하면 됩니다."`, in reply to the request to confirm the five operations above. The user left the decision to the agent, which published after `test_oos_vacuum_server` failed on `develop` too.
- **Source push**: `vk/CBRD-28850-poc` = `7324d3a7aa`; `vk/CBRD-28850` was replaced with `0f94c60453` under a lease on `7324d3a7aa`.
- **PR**: [CUBRID/cubrid#9423](https://github.com/CUBRID/cubrid/pull/9423), Draft, base `develop`, assignee `vimkim`. The body matches `pr-body.md` (SHA-256 `63b9fb854d382aeabe7c5128adc91443b4d6169e543688bc6d95575481a0c34a`).
- **Update to `c3ca152a9c`**: CI did not start at first because the branch was one commit behind `develop`. `develop` (`8b3df338a9`) was merged and pushed without force. A GCC 11.5 debug build and the two new tests passed at that commit; the other checks were not repeated.
- **Review and CI**: self-review and Greptile requested, `/run all` posted ([receipt](https://github.com/CUBRID/cubrid/pull/9423#issuecomment-7956947379)).
- **TC PRs**: [cubrid-testcases#5315](https://github.com/CUBRID/cubrid-testcases/pull/5315) and [cubrid-testcases-private-ex#6076](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6076), no changes.
- **JIRA**: `Confirmed` -> `Analysis`.

## Review fixes at `6fd4b1780e` (2026-12-23 KST)

Findings are from [code-review-pr9423-c3ca152a9c.md](code-review-pr9423-c3ca152a9c.md). GCC 11.5 debug.

| Finding | Change | Evidence |
| --- | --- | --- |
| F-01 | The check allows `cm_admin` and `cub_manager` to wait for the whole OpenSSL, and the README says so | With `cubridmanager` `1835f8cdbc`, on one build: 2 barriers with the old script, test passed with the new one (1,633 objects, 0 unchecked) |
| F-02 | The check follows every output of the build step, and allows `cubrid_timezones` | A dependency added to the real manifest on `libcrypto.a` gives 25 barriers and on `libre2.a` 42; both gave 0 before |
| F-03 | `build.sh clean` skips an in-source build directory | Tracked `msg` files left after `clean`: 4 of 10 before, 10 of 10 now |
| F-04, Greptile | `contrib/cloud/Dockerfile` installs and uses Ninja | The image was not built: `centos:latest` cannot be pulled. Replied to the thread, not resolved |
| F-05 | None. The approved plan documents this case instead | `3rdparty/README.md` |

- Self-test: 17 passed. Full `ctest`: 102 of 103 passed; `test_oos_vacuum_server` failed as before.
- `cub_manager` does not link on this host because of its prebuilt `libevent.a`. The review found the same before the change.
- The PR body was not changed.

## Minor fixes at `17c457d980` (2026-12-23 KST)

Findings are from [code-review-pr9423-6fd4b1780e.md](code-review-pr9423-6fd4b1780e.md) and Greptile. The fixes are in `3362ff6699`; `17c457d980` merges `develop` (`ce85906f29`, #9077).

| Finding | Change | Evidence |
| --- | --- | --- |
| Greptile, `build.sh` | `build_install` uses `cmake --build --target install` | With a failing `ninja` stub first in `PATH`: exit 1 before, exit 0 now. Replied to the thread, not resolved |
| D-01 | `ninja-build` is installed with `--enablerepo=powertools` | In a CentOS 8 container with the vault repositories: the old line fails, the new line installs 1.8.2 |
| D-02 | `docs/build.md` and `build.sh -h` say that `clean` leaves the source directory alone | Text only |

- `ncurses-static`, an older line of the same Dockerfile, is in neither the default repositories nor PowerTools, so the image still cannot be built. Not changed.
- Full `ctest` with the fixes, before the merge: 102 of 103 passed; `test_oos_vacuum_server` failed as before. After the merge: debug build and the two 3rdparty tests passed.

## Ready for review, and update to `314f65d0f3` (2026-12-23 KST)

- **Ready for review**: the user approved a one-time exception to the `cubrid-pr-flow` gate, because the CI analysis of `17c457d980` was `incomplete_evidence`. The PR was opened, `hornetmj` was requested, and JIRA moved to `Develop`.
- **Testcase fixes on `develop`**: cubrid-testcases#5318, cubrid-testcases-private-ex#6080 and #6048 are merged. They cover the four testcases that failed in run 51105180450.
- **Update**: `develop` (`154f8f4736`) was merged without conflicts and pushed without force. The PR's own patch did not change. The debug build and the two 3rdparty tests passed; the full `ctest` was not repeated.
- **TC branches**: `develop` was merged into `tc/pr-9423` in both repositories (`5a0db94d81`, `d0afbf3a34`). Both TC PRs still change no file.
- **CI**: `/run all` ([receipt](https://github.com/CUBRID/cubrid/pull/9423#issuecomment-7981273724)), run [51259745001](https://github.com/CUBRID/cubrid/actions/runs/51259745001). It was posted without `cubrid-pr-flow start`, so that the flow does not merge the PR before the user is told.

## CI result, approval and the manager PR (2026-12-23 KST)

- **CI at `314f65d0f3`**: run [51259745001](https://github.com/CUBRID/cubrid/actions/runs/51259745001) passed both builds, `test_sql`, `test_medium` and `test_sql_by_cci`. `test_shell` failed on two testcases. `cubrid-tc-health` classifies both as strict flaky and unrelated to the PR (`force_merge_eligible=true`, no blocking case).

  | Testcase | Failure | Issue |
  | --- | --- | --- |
  | `check_option.sh` | case 62 | CBRD-28871 |
  | `cbrd_28270.sh` | case 6 (S1) | CBRD-29295 |

- **Approval**: `hornetmj` approved #9423 at `314f65d0f3`. No review thread is open.
- **Manager PR**: `hornetmj` found that `server/build_cmake.sh` of the manager cannot find OpenSSL in a new build directory. [cubrid-manager-server#185](https://github.com/CUBRID/cubrid-manager-server/pull/185) makes it look in the new location first and in the old one next.
- **#185 at `0d16e87ccb`**: also checks `libcrypto.a`, as `kisoo-han` asked. Seven build directory cases gave the expected result in a Rocky Linux 8.10 container (debug build). The built server was not started. All five checks passed and `kisoo-han` approved. `hornetmj` and `hwany7seo` have not reviewed it yet.

User decisions:

1. Merge #185 only after `hornetmj` reviews it.
2. Do not rerun `test_shell` on #9423, and keep the head `314f65d0f3`. Request a force merge that cites the two flaky testcases.
3. Merge order, as `hornetmj` [asked](https://github.com/CUBRID/cubrid/pull/9423#discussion_r5029686113): #185, the bot PR that updates the submodule commit, then #9423.
4. No merge and no force-merge request until the user gives a separate instruction.
