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

- `test_oos_vacuum_server` failed with -1 instead of -1396. That is the regression recorded in [CBRD-29089](../cbrd-29089/pr-context.md), which failed the same way on `develop`. It was not run again on `develop` for this PR.
- The first `ctest` run had 91 failures because `CUBRID_DATABASES` was empty at configure time. The run above followed after the environment was set up.
- `ninja clean` exits 1 because it cannot remove the rapidjson include directory. It did so before the change too. The libraries build again afterwards.

## Not verified

- Windows builds, regression suites, the CI runner, and the rpm, source and JDBC packages. The scratch checkouts had no JDBC or manager submodule.
- Local GCC 11.5 release builds and some Catch2 tests do not compile on `develop` either, so GCC 8.5 covered them.
- Python 3.7 itself: the self-test ran with 3.8, 3.9 and the host's newer version.
- Build time was not measured again. The figures in the body are the proof-of-concept measurements in [fedora-desktop-build-benchmark.md](fedora-desktop-build-benchmark.md).
