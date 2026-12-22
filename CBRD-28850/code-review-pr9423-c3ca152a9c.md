# Code review: CUBRID/cubrid#9423 (CBRD-28850) at `c3ca152a9c`

- **Pull request:** [#9423](https://github.com/CUBRID/cubrid/pull/9423) "Stop 3rdparty builds from blocking the engine", author `vimkim` (Draft)
- **Goal:** check that engine objects wait only for the 3rdparty headers they need, that links wait for the archives, and that the shipped product does not change.
- **Snapshot:** base and merge base `8b3df338a90ebef2494f9e4030f771f26e586048`, head `c3ca152a9c969d14002ae854d5d50f08c9bd47d4`
- **Comparison:** `git diff 8b3df338a90ebef2494f9e4030f771f26e586048 c3ca152a9c969d14002ae854d5d50f08c9bd47d4`, 9 files, SHA-256 `cd7951a1272de38658b4ff4a800500747e13933ce55197a6665b5b5e498cfead`
- **Submodules used:** `cubrid-cci` `4a914085f3`, `cubridmanager` `1835f8cdbc` (the commits that the head pins). `cubrid-jdbc` was not checked out.
- **Date:** 2026-12-23 (Asia/Seoul)

## Verdict

- **Verdict:** `changes-required`. One P2 and four P3 findings, all reproduced and replayed by the coordinator.
- **Follow-up review required:** `no`. No material risk is left open. After F-01 is fixed, run the new ctest in a checkout that has `cubridmanager`.

The build scheme itself holds. No compile or link was found that can start before a 3rdparty header or archive exists, and the installed product is the same as before. The blocking problem is in the new guard: it fails in a normal checkout, because two `cubridmanager` targets still wait for all of OpenSSL.

## Previous round

The earlier head `0f94c60453` had no published findings: that review was replaced by this one before it finished. The increment to `c3ca152a9c` is only a merge of `develop` (`8b3df338a9`, #9384). The PR's own patch is byte-identical at both heads.

## Blocking finding

### F-01 (P2): `test_3rdparty_order_deps` fails in a checkout that has `cubridmanager`

- **Location:** [`3rdparty/README.md:48`](https://github.com/CUBRID/cubrid/blob/c3ca152a9c969d14002ae854d5d50f08c9bd47d4/3rdparty/README.md#L48) and [`check_3rdparty_order_deps.py:399`](https://github.com/CUBRID/cubrid/blob/c3ca152a9c969d14002ae854d5d50f08c9bd47d4/cmake/check_3rdparty_order_deps.py#L399), against the unchanged [`cubridmanager/server/CMakeLists.txt:240-241`](https://github.com/CUBRID/cubrid-manager-server/blob/1835f8cdbcee96fd4a85aa652254d215a7e226ff/server/CMakeLists.txt#L240-L241).
- **Condition:** the submodule is checked out. `WITH_CMSERVER` is on by default and `build.sh` sets `WITH_CCI`. `UNIT_TESTS` or `UNIT_TEST_3RDPARTY_ORDER_DEPS` is on.
- **Cause:** the manager calls `add_dependencies(cm_admin ${LIBOPENSSL_TARGET})`, and the same for `cub_manager`. `LIBOPENSSL_TARGET` is still the whole library. The new rule allows no target to wait for whole OpenSSL.
- **Expected:** a correct, complete build passes the check.
- **Actual:**

  | Same build directory, all objects checked | `ctest -R 3rdparty` |
  |---|---|
  | `WITH_CMSERVER=ON` (default) | `test_3rdparty_order_deps` **fails**, 2 barriers, 0 unchecked objects |
  | `WITH_CMSERVER=OFF` | both tests pass |

  ```text
  BARRIER   target=cm_admin  waits for the build of libopenssl  objects=10
  BARRIER   target=cub_manager  waits for the build of libopenssl  objects=24
  ```

- **Attribution:** the wait is old. The rule, the failing test and the README sentence "No other target waits for a whole library" are new.
- **Impact:** a developer with a full checkout always sees this test fail, so it cannot report a real mistake. The build itself is correct. CI does not run `ctest`, so CI does not show the failure.
- **Why the PR's tests missed it:** the [PR context](pr-context.md) says that the scratch checkouts had no manager submodule. The object counts agree: a `UNIT_TESTS=ON` graph has 1,770 objects, and 1,770 minus these 34 is the 1,736 in the PR description.
- **Fix, either one:**
  1. Remove the two `add_dependencies` lines in `cubrid-manager-server` and update the submodule. This was tried on a scratch copy: 0 barriers, and all 34 objects still come after `libopenssl-headers`, through `cubridcs`.
  2. Allow the two targets in `LIBRARIES` (`waiters=("cm_admin", "cub_manager")` for `libopenssl`) and correct the README sentence. This stays inside this PR.

## Non-blocking findings

### F-02 (P3): the check misses a wait that goes through an archive file

- **Location:** [`check_3rdparty_order_deps.py:406`](https://github.com/CUBRID/cubrid/blob/c3ca152a9c969d14002ae854d5d50f08c9bd47d4/cmake/check_3rdparty_order_deps.py#L406), `graph.built_after([library.build_stamp])`.
- **Cause:** the `.a` files are other outputs of the same build step. A dependency on the file waits for the whole library but does not pass through the stamp.
- **Reproduction:** one dependency was added to the real head `build.ninja`:

  | Added dependency | Barriers reported |
  |---|---|
  | `cubridcs` on `3rdparty/libopenssl` | 25 |
  | `cubridcs` on `3rdparty/Build/libopenssl/libcrypto.a` | **0** |
  | `cascci` on `3rdparty/Source/re2/obj/libre2.a` | **0** |

- **Impact:** a later change could bring the compile barrier back while the check passes. No target does this by mistake today.
- **Fix direction:** start from all outputs of the build step. `cubrid_timezones` must then be an allowed waiter: its source is generated by `gen_timezone`, which links these archives.

### F-03 (P3): `build.sh clean` in an in-source build directory deletes six tracked files

- **Location:** [`build.sh:155`](https://github.com/CUBRID/cubrid/blob/c3ca152a9c969d14002ae854d5d50f08c9bd47d4/build.sh#L155).
- **Reproduction:** `./build.sh -m debug -b . configure`, then `./build.sh -m debug -b . clean`, on exported source copies. Both commands exit 0.

  | Source | `msg/**/*.msg` before | after |
  |---|---|---|
  | base | 8 | 8 |
  | head | 8 | **2** |

- **Cause:** base looked for a `Makefile`, which the default Ninja generator never made, so it cleaned nothing. Head runs `ninja clean`, which deletes custom-command outputs. In an in-source build those paths are the tracked `csql.msg`, `cubrid.msg` and `utils.msg` files for `en_US.utf8` and `ko_KR.utf8`.
- **Impact:** uncommitted edits to these files are lost. The case is narrow: a reviewer found that an in-source Ninja build stops with a dependency cycle on both base and head. Base with `-g make` was not tried.
- **Fix direction:** reject `-b` equal to the source directory, or skip the clean there.

### F-04 (P3): `contrib/cloud/Dockerfile` still configures without Ninja

- **Location:** [`contrib/cloud/Dockerfile:42-46`](https://github.com/CUBRID/cubrid/blob/c3ca152a9c969d14002ae854d5d50f08c9bd47d4/contrib/cloud/Dockerfile#L42-L46) runs `cmake ... ..` and `make install`, and does not install `ninja`.
- **Reproduction:** the same configure options without `-G` exit 0 on base and exit 1 on head, with "The bundled 3rdparty build requires the Ninja generator".
- **Impact:** low. The file was last changed in 2019 and uses `centos:latest`, so it may not build today for other reasons. The image was not built. Greptile raised the same point.
- **Fix direction:** install Ninja and pass `-G Ninja`, or remove the file if nobody uses it.

### F-05 (P3): a deleted `libexpat.a` is not made again, and `ninja` exits 0

- **Reproduction:** delete the archive and run `ninja` in a small project that uses the real `3rdparty/CMakeLists.txt`. Base restores the file. Head exits 0 and the file stays missing.
- **Impact:** low. It needs a manual deletion, and `3rdparty/README.md` documents the case and the command that repairs it. `libedit` has the same structure and was not tried.
- **Fix direction:** optional. Removing the `.la` file at the start of the build step might make it repair itself; this was not tried.

## Safety facts

| Fact | Evidence | Result |
|---|---|---|
| Every object comes after the header step of each 3rdparty library that it read | The checker, and a separate parser written by a reviewer over `ninja -t deps` (1,636 objects) | 0 violations |
| The checker notices a lost header dependency | A reviewer dropped each of the 8 header steps from the real manifest | exit 1 all 8 times |
| Every link comes after the step that writes the archive | Graph scan of all link edges in the `UNIT_TESTS=ON` graph (127) | 0 unordered |
| No static archive, custom command or install rule reads an archive early | Scan of all non-compile rules, and source reading | none found on Linux |
| The 3rdparty archives have the same content | Defined symbols of 7 archives and the exports of `libodbc.so`, base and head | 0 differences |
| The installed product is the same | 443 installed entries with modes, and all `NEEDED`/RPATH entries, base and head (debug, no manager) | 0 differences |
| An old build directory still works | Head built in the directory that base had built, then the ctest | passes; only the ODBC headers are read from `3rdparty/include` |
| `-g make` fails before anything is deleted | `build.sh -g make ... clean` with marker files in `-b` and `-p` | exit 1, files kept |

`OPENSSL_NO_APPS` in `configuration.h` is the only difference in the public OpenSSL headers. A reviewer found no use of it in the OpenSSL sources outside that file.

## Static analysis

`cubrid-static-check 8b3df338a9 c3ca152a9c` exited 0:

```text
0 changed C/C++ files under src/, 0 of them .c/.cpp.
Nothing to check.
```

The tool does not analyze Python, CMake or shell. Those files were reviewed by hand and by the probes above.

## Testcase PRs

[cubrid-testcases#5315](https://github.com/CUBRID/cubrid-testcases/pull/5315) and [cubrid-testcases-private-ex#6076](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6076) change no file, so there is no testcase to judge against the rulebooks. This fits a change that touches only the build.

```text
cubrid-tc-rules-check origin/tc/pr-9423 (733effcddb) vs origin/develop (merge-base 4553f2938e)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

## Coverage

| Paths | Reviewer | Result |
|---|---|---|
| `3rdparty/CMakeLists.txt`, `broker/CMakeLists.txt`, and unchanged users of the 3rdparty variables | Build graph (Opus) | complete for Linux Ninja; Windows by reading only |
| `cmake/check_3rdparty_order_deps.py`, `cmake/test_check_3rdparty_order_deps.py`, `unit_tests/CMakeLists.txt` | Checker (Sonnet) | complete; F-01, F-02 |
| `build.sh`, `docs/build.md`, `unit_tests/AGENTS.md`, `3rdparty/README.md` | Checker (Sonnet) | complete; F-01, F-03 |
| Can an object or link start too early, and does anything still wait for a whole library? | Both, independently | same answer: nothing starts too early; the manager targets still wait (F-01) |
| Concurrency, storage, recovery, HA | not applicable | the PR changes no engine source |

**Environment:** Rocky Linux 9.6 host with glibc 2.34, GCC 11.5, CMake 3.26.5, Ninja 1.10.2, Debug.

**Failures that are not from this PR:** `cub_manager` does not link on this host, on base or head. The prebuilt `libevent.a` needs `sysctl`, which newer glibc does not provide. `test_scope_exit` does not compile here on base or head, because of Catch2 and glibc. CI built debug and release at this head [successfully](https://github.com/CUBRID/cubrid/actions/runs/51097370271).

## Limits and unverified risks

None of these blocks the merge.

- **CPU and memory on a small runner:** several `make -j16` steps can run next to Ninja's own jobs. Neither memory use nor a runner with a CPU quota was measured. `CMAKE_BUILD_PARALLEL_LEVEL` limits the `make` jobs.
- **Ninja Multi-Config:** a reviewer reported that it passes the generator guard but that the checker does not know its node names. The coordinator did not replay this, and `build.sh` and the presets do not use it.
- **Not run:** Windows, a local release build, real CMake 3.21 to 3.23, `cubrid-jdbc`, packaging, and regression suites. The CI regression suites were still running when this was written.
- **Build time:** the reduction in the PR description was not measured again.

**Dropped candidates:** old OpenSSL header timestamps hiding a version change (the object was compiled again), an interrupted build leaving F-05's state (the next run repaired it), the 60-second test timeout (the test takes about 3 seconds), and the two host failures above.

**Budget:** bounded mode, two reviewers with a target of 12 minutes each. Both finished in about 8 minutes. No hard cap was enforced. They used about 436,000 tokens together; coordinator use was not measured.
