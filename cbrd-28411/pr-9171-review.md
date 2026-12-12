# Code review: CUBRID/cubrid#9171 (CBRD-28411 build.sh options and pl_unittest build directory)

**Goal.** First full code review of [CUBRID/cubrid#9171](https://github.com/CUBRID/cubrid/pull/9171) (author `mhoh3963`). The TC PRs cubrid-testcases#4994 and private-ex#5741 are drafts with no changed files, so they are out of scope.

**Result.** No confirmed defect. Every invalid value of an option the PR says it checks, and every invalid target, now fails with exit 1 before `build.sh` creates a directory or runs `clean`. On base, the same inputs first emptied the build and prefix directories. Every valid documented form I tried kept its meaning. Three low-impact P3 notes remain: a doc sentence that claims more checking than the script does, a stale source comment, and the bare `-x` flag that now needs a value. None blocks merge.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. The one unexecuted check (Gradle incremental behavior of `pl_unittest`, U-1) is optional; `pl_unittest` is not part of CI or `ALL`. |
| Findings | P0 0 / P1 0 / P2 0 / P3 3 (non-blocking) |
| Repository | CUBRID/cubrid, base `develop` |
| Comparison | `git diff 16bb2dccdc0c13f485111238d9e414f7b944a0ab 22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf` (merge base to head) |
| Head | `22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf` |
| Merge base | `16bb2dccdc0c13f485111238d9e414f7b944a0ab`, checked with `git merge-base origin/develop <head>` |
| PR base (GitHub `baseRefOid`) | `caee1bdbc991f48c88e432a1ba523388e814640b`. This is the `develop` tip; it was not used as the diff base. |
| Patch | 4 files, +104/-49, sha256 `fdc0b372681b3fec4c24971c0f3c098f1915e76f54f9f7307a5309e0a810d7d8` |
| Snapshot | 2026-12-12 KST. The head was rechecked before publication and had not moved. |

Changed files: [`build.sh`](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/build.sh) (+100/-45), [`docs/build.md`](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/docs/build.md) (+1/-1), [`pl_engine/AGENTS.md`](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/pl_engine/AGENTS.md) (+1/-1), [`pl_engine/CMakeLists.txt`](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/pl_engine/CMakeLists.txt) (+2/-2). No renames, deletions, binaries or submodule pointer changes.

## What the change does

1. **`get_options` checks all input before side effects.** It now checks the target machine, mode, generator, compiler, `-x`, package names and build targets before the first `mkdir` ([build.sh#L592-L643](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/build.sh#L592-L643), then `mkdir` at [L649](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/build.sh#L649) and the target loop at [L728](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/build.sh#L728)).
   - It rejects an option given after a target, unknown or internal targets (`initialize`, `post`, `package`), and `all` combined with other targets.
   - The source path is resolved first, and `-v` returns before any other check or `mkdir` ([L580-L588](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/build.sh#L580-L588)).
2. **Parser behavior changed in several places.**
   - `-x` takes `on` or `off` ([L564](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/build.sh#L564), [L618-L622](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/build.sh#L618-L622)).
   - `-z` splits on commas and on whitespace.
   - `-C clang-<N>` is normalized to `clang<N>`.
   - `-t 32` is rejected.
   - `-h` and `-?` exit 0. An unknown option or a missing argument exits 1 with a message.
3. **Check messages print again.** `print_check`, `print_result` and `print_info` used `[ -n "$print_version_only" ]`, which is always true for the default value `0`. They now use `-eq 1`.
4. **Help text matches the code:** the `-b` default, the `-j` default, and the `all` and `-z all` expansions.
5. **`pl_unittest` passes `-PbuildDir=` (a Gradle project property)** instead of `-DbuildDir=`, the same way `pl_build` does ([pl_engine/CMakeLists.txt#L83](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/pl_engine/CMakeLists.txt#L83)).
6. `docs/build.md` and `pl_engine/AGENTS.md` are updated to match.

## Confirmed findings

None at P0, P1 or P2.

### Non-blocking P3 notes

**R-1 (P3, docs): `docs/build.md` claims more checking than the script does.**
- **Location:** [docs/build.md#L14](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/docs/build.md#L14) says `build.sh` "checks every option value and target before it creates a directory or runs a target". Raised by both reviewers as SYS-1 and COMPAT-1.
- **What the script actually does:**
  - It does not check `-j`, `-c`, `-b`, `-p` or `-o`, or that `-s` contains `src/`.
  - `-j /nonexistent-jdk-typo clean configure` still runs `clean`; both sentinels were deleted in the coordinator replay.
  - `-s <dir without src/>` creates `<dir>/build_x86_64_release` before `build_initialize` fails with `Root path for source is not valid`.
- **Attribution:** base behaves the same, so this is not a regression. The PR description lists exactly what is checked and is accurate; only the doc sentence generalizes.
- **Fix:** name the checked options in the doc, or move the `$source_dir/src` check (and optionally a `$java_dir` check) into `get_options` before the `mkdir`.
- **Evidence:** level 4, coordinator replay `sys1-j-typo` and `sys1-nosrc` below.

**R-2 (P3, comment): a source comment still says `build.sh` offers `-t 32`.**
- **Location:** [src/base/lockfree_transaction_reclaimable.hpp#L98](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/src/base/lockfree_transaction_reclaimable.hpp#L98) says "on an ILP32 target - build.sh still offers -t 32 -". Raised as SYS-3 and COMPAT-2.
- **Status:** the file is outside the diff, but this PR makes the comment false.
- **Impact:** none at runtime. The `static_assert` is still correct, because CMake keeps `ENABLE_32BIT` (`CMakeLists.txt:71`).
- **Fix:** reword the comment, here or in a follow-up.

**R-3 (P3, compatibility note): a bare `-x` now fails.**
- **What changed:** base documented `-x` as a flag with no value. It did nothing, because XA is on by default.
- **New behavior:** `build.sh -x build` exits 1 with `Invalid value [build] for -x`, and a trailing `-x` exits 1 with `Option -x requires an argument`. Both happen before any `mkdir` or target.
- **Callers:** no in-repo, CI or local external caller passes `-x` (see the safety facts).
- **Action:** mention it in the PR or release notes. No code change is needed. Raised as SYS-2 and COMPAT-3.

## Safety facts and effects outside the diff

| # | Fact that makes the change safe | Source | Evidence | Result |
|---|---|---|---|---|
| S-1 | Every check on `-t`, `-m`, `-g`, `-C`, `-x`, `-z` and the targets runs before the first `mkdir` and before the target loop. | build.sh L592-L643, then L649 and L728 | Level 4. Head and base were probed with sentinels in the build and prefix dirs. | Holds. Invalid input leaves both sentinels; base `clean bogus` and `-C gcc12 clean configure` emptied them. |
| S-2 | Valid documented forms keep their meaning. | build.sh L296 (cmake command), `set_compiler_env`, `build_package` | Level 4, using stubbed cmake and cpack. | Holds. Details below. |
| S-3 | `-v` prints only the version and creates nothing. Jenkins reads it as the display name (`Jenkinsfile:30`, `./build.sh -v`). | build.sh L580-L588 and L126-L129 | Level 4 | Holds. The output is byte-identical to base; base also created `build_x86_64_release` under the source tree. |
| S-4 | Printing the check messages again does not break output parsers. The CI entrypoint (`cubrid-dockerfiles-cubridci/docker/ci/docker-entrypoint.sh` at `b013b23e`) filters with `\[[ 0-9]\+%\]`, ` error: `, `\[[0-9]\+/[0-9]\+\]` and `grep "Building failed"`. CTP `run_coverage.sh` greps `Building failed`. | Entrypoint, CTP scripts | Level 4: real `clean` output was matched against the filter patterns. | Holds. The new lines match none of the patterns, and `Building failed` is unchanged. |
| S-5 | Existing callers use only forms that are still accepted. | See the caller list below | Level 2 (source) and level 4 (probes for each shape) | Holds |
| S-6 | The old way to disable XA, `-c "-DSUPPORT_XA=false"`, still works: `configure_options` come after `-DSUPPORT_XA=$support_xa`, and the last `-D` wins in CMake. | build.sh L296; `CMakeLists.txt:639` `if(SUPPORT_XA)` | Level 4 on a toy CMake 3.26.5 project | Holds |
| S-7 | `-PbuildDir` moves the Gradle build dir of the root project and of the `pl_server` subproject; `-DbuildDir` is ignored. | Gradle 8.1.1 `ProjectPropertySettingBuildLoader` and `CachingPropertyApplicator` (javap); an existing `pl_build` output with the same `-PbuildDir` contains `libs/pl_server.jar` with no `pl_server/` subdirectory | Level 3, plus an observed level 4 layout for `pl_build` | Holds. `pl_unittest` now has the same `-p`, `-PbuildDir` and `-PcubridJdbcPath` as `pl_build` and differs only in tasks (`cleanTest test` vs `build -x test`). |

**Valid forms checked for S-2**, all rc 0 under the stubs:

| Invocation | Result |
|---|---|
| `-x off configure` | cmake gets `-DSUPPORT_XA=false` |
| `-x ON` | cmake gets `-DSUPPORT_XA=true` |
| `-C clang-14` and `clang14` | `CC=clang-14 CXX=clang++-14` plus the clang flags |
| `-C clang` and `-C gcc` | the plain compiler |
| `-z tarball,shell`, `-z "tarball shell"`, `-z tarball -z shell` with `dist` | exactly `cpack -G TGZ` and `cpack -G STGZ`; base with `-z tarball,shell dist` packed nothing |
| `-z all` | release packs src, zip_src, tarball, shell, cci, jdbc, rpm; debug packs tarball, shell, jdbc, cci |
| No target | `clean build dist`; coverage and profile run `clean build` |
| CI shape `-p P -m optdebug clean build` | cmake gets `-DCMAKE_BUILD_TYPE=OptDebug` |

**Callers checked for S-5**, all still work:
- `Jenkinsfile:30` (`-v`)
- The CI entrypoint, used by `Jenkinsfile`, `.circleci/config.yml:109,483` and `.github/workflows/gha-ci.yml:530,600`: `./build.sh -p $CUBRID $@ clean build` and `./build.sh -p $CUBRID $@ dist`, with options before targets
- CTP `run_cubrid_install` (`-t 64 -m debug|release -b ...`) and `run_coverage.sh` (`-m coverage -p DIR`)
- `README.md:39` and `docs/build.md:12` (`-m release build`)

No in-repo caller passes `-x`, `-i`, `-a`, `-t 32`, `-z`, `-C`, or the `package`, `initialize` or `post` targets.

**Intended behavior changes** (fail early, exit 1, nothing created):
- `-t 32`, `i386`, `x86` and `32bit` are rejected.
- The internal targets `package`, `initialize` and `post` are rejected.
- `-z owfs` is rejected; base silently ignored it.
- An empty target `""` is rejected; base ran no target and exited 0.
- A bare `-x` now needs a value (R-3).
- `-h` and `-?` exit 0 instead of 1.

## Unverified risks and open questions

- **U-1 (optional, non-blocking): `pl_unittest` reuse of the `pl_build` output was not run.** Not executed: Gradle `compileJava` should be `UP-TO-DATE` on the second run, and `cleanTest test` should not touch `libs/pl_server.jar` or `resources/main/logging.properties`, the files `install` copies ([pl_engine/CMakeLists.txt#L92-L96](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/pl_engine/CMakeLists.txt#L92-L96)).
  - **Source argument:** the task inputs are identical. By Gradle semantics, `cleanTest` deletes only the `test` task's outputs, and `test` depends on `classes` and `testClasses`, not on `jar`. `pl_unittest` is not in `ALL` or CI.
  - **Cheapest check:** after `pl_build`, record the sha256 of those two files, run `cmake --build <dir> --target pl_unittest`, then confirm `compileJava UP-TO-DATE`, that the hashes are unchanged, and that `test-results/` exists under `<dir>/pl_engine`.
  - Not run because of the no-build constraint of this review.
- **U-2 (informational):** the published `cubridci/cubridci:develop` image is assumed to contain the entrypoint at `cubrid-dockerfiles-cubridci` `b013b23e`; that cannot be checked offline. The PR's own CI run would show any mismatch.

### Pre-existing behavior (not attributed to this PR)

- **P-1: `-b /` empties the prefix before it is rejected.** `build_clean` runs `rm -rf $prefix_dir/*` ([L144](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/build.sh#L144)) before its `"$build_dir" = "/"` guard ([L150](https://github.com/CUBRID/cubrid/blob/22b50a9bdc59c0c6b2c57372f0a96d806ff6fdcf/build.sh#L150)), so `-b / -p <dir>` empties the prefix and then fails. Source only (level 3); not run for safety. It is unchanged by this PR and could be closed by the same early checks.
- **P-2: wrong `-j` or a missing compiler fails only after `clean`.** A bad `-j` path, or `-C clang<N>` when that clang is not installed, lets `clean` run first; the build fails later in configure or in `pl_build` (`gradlew` reports an invalid `JAVA_HOME`). This overlaps with R-1.

### Dropped or rejected candidates

- **`-?` versus an unknown option:** told apart correctly by `OPTARG` in silent `getopts` mode. Probed: `-?` gives rc 0, `-q` gives rc 1.
- **Every `getopts` letter has a case branch,** so nothing falls through.
- **Unquoted `case ${support_xa,,}`:** `case` does not split words. `${x,,}`, `${v//pat/}` and `[[ =~ ]]` need bash 4, which every CI image has (CentOS 7 ships bash 4.2; not tested on 4.2 itself).
- **Unquoted `for i in $packages`** can glob-expand a deliberately strange `-z '*'`. The result is still rejected as an unknown package, so this is not a defect.
- **shellcheck 0.11.0 on base and head:** both report 141 lines. Head removes one SC2066 (the old `-z` loop) and has three more SC2086 quoting notes, in the unquoted style the file already uses. No new error class.

**Nits (not findings):**
- The `-C clang-14x` error prints the rewritten `clang14x`.
- `-x` also accepts true, yes, false and no in any case; this is not documented.
- `pl_engine/AGENTS.md` says only `pl_build` passes `-PcubridJdbcPath`, but `pl_unittest` passes the same `${LOCAL_JDBC_PATH_COMMAND}`.

## Coverage and verification

Coverage table: [pr-9171-review-coverage.md](pr-9171-review-coverage.md). Every changed path has an owner and a result.

| Reviewer | Model | Scope | Coverage |
|---|---|---|---|
| Systems | Claude Opus (xhigh) | `build.sh` parsing, checks, control flow, interaction with `build_clean`, `build_configure`, `set_compiler_env` and `build_package` | complete |
| Compatibility | Claude Sonnet (xhigh) | callers of `build.sh` (in repo and local external repos), output parsers, the `-x`/`-c` XA interplay, Gradle `-PbuildDir`, docs | complete |
| Concurrency, storage, recovery, HA | — | Not applicable: no engine source, log, page or replication code changed | — |

**Shared question Q1**, asked of both reviewers independently: *Is a previously valid invocation now rejected or changed in meaning, and does any invalid invocation still reach `mkdir` or `clean` before failing?*

Both answered the same way:
- **Previously valid, now changed:** only the intended changes (bare `-x`, `-t 32`, internal targets, `-z owfs`, the `-h` exit code). No known caller uses any of them.
- **Still reaching `mkdir` or `clean`:** only the unchecked `-s` source-tree check and `-j`. These are pre-existing and become R-1.

**Checks run** (no real C/C++, CMake or Gradle build of CUBRID, per the review constraint):

| Check | Revision | Result |
|---|---|---|
| `bash -n build.sh` | head and base | exit 0 for both |
| `shellcheck -f gcc` | head vs base | 141 vs 141 lines; no new error class (see above) |
| Reviewer probe harness: a copy of `build.sh` run against a fake source tree, with `PATH` stubs for `cmake`, `ninja`, `make`, `cpack`, `git`, `zip` and `tar` that only log their arguments; sentinel files in the build and prefix dirs | head and base | 65 probes, all consistent with S-1 to S-3 |
| Coordinator replay of the decisive probes with the same harness, using `git show` copies (head copy sha256 `9373fa6a…` equals the worktree `build.sh`) | head and base | listed below |
| CMake repeated `-D` semantics on a toy project (compatibility reviewer) | CMake 3.26.5 | last `-D` wins |
| Gradle property application: javap of `gradle-core-8.1.1.jar` | Gradle 8.1.1 | `-P` calls `Project.setBuildDir` on the root project and its children |

**Coordinator replay results:**

| Probe | Head | Base |
|---|---|---|
| `-t 32 clean` | rc 1, sentinels kept | — |
| `clean build -m debug` | rc 1 `options must come before targets`, sentinels kept | — |
| `clean bogus` | rc 1, sentinels kept | rc 1, sentinels deleted |
| `-C gcc12 clean configure` | rc 1, sentinels kept | rc 1, sentinels deleted |
| `-x maybe clean` | rc 1 | — |
| `-z $'\t,\n ' clean` | rc 1 `Option -z requires a package name` | — |
| `-x off configure` | `-DSUPPORT_XA=false` | — |
| `-C clang-14 configure` | `CC=clang-14` | — |
| `-z tarball,shell dist` | TGZ and STGZ | no cpack call |
| CI shape | `OptDebug` configure, build, install | — |
| `-v` | rc 0, no dir | rc 0, created `build_x86_64_release` |
| `-h` | rc 0 | — |
| `-j /nonexistent-jdk-typo clean configure` | rc 0, sentinels deleted (R-1) | — |
| `-s nosrc clean` | rc 1, `nosrc/build_x86_64_release` created (R-1) | — |

**Not run:** any real build, `ctest`, Gradle `pl_unittest` (U-1), and bash 4.2 itself. CI results are outside this review.

**Process notes:**
- **Compatibility probe with the wrong cwd.** One compatibility-reviewer probe ran with the review worktree as its cwd. Its `configure` step ran `git submodule init/update cubrid-cci` there (cmake ran only in scratch).
  - The coordinator checked afterwards: `git status` is clean, HEAD is unchanged, and `cubrid-cci` is at the same commit `979c91f32ac0`.
  - The only trace is a changed mtime on the submodule gitdir `config`.
- **Toy CMake project.** The same reviewer ran CMake on a toy project outside the worktree to test repeated `-D`. That is a configure of a trivial project, not a CUBRID build.

## Budget

| Item | Value |
|---|---|
| Mode | Bounded (no absolute budget given). No hard cap was enforced; targets only. |
| Agents | 2 in-process reviewers, no retries |
| Systems | about 31 tool calls, ~136k subagent tokens (target about 40 calls) |
| Compatibility | about 49 tool calls, ~175k subagent tokens (target about 40 calls; slightly over) |
| Coordinator | not measured. Covers replay, adjudication and publication. |
| Account-level telemetry | unavailable |
