# Re-review: CUBRID/cubrid#9423 (CBRD-28850) at `6fd4b1780e`

- **Pull request:** [#9423](https://github.com/CUBRID/cubrid/pull/9423) "Stop 3rdparty builds from blocking the engine", author `vimkim` (Draft)
- **Goal:** check the fixes for the [previous review](code-review-pr9423-c3ca152a9c.md) of `c3ca152a9c`, and look for regressions in the new code.
- **Snapshot:** base and merge base `8b3df338a90ebef2494f9e4030f771f26e586048`, head `6fd4b1780e902e3465dc5bb7386f47e8408a9120`
- **Comparison:** `git diff 8b3df338a90ebef2494f9e4030f771f26e586048 6fd4b1780e902e3465dc5bb7386f47e8408a9120`, 10 files, SHA-256 `4df3e34c26f0058dc81c1cbf7f49c6d6b30ee37402822df8c63b46574117d1bf`
- **Delta from `c3ca152a9c`:** one commit, 5 files, SHA-256 `98d09d7d242120842a1a1dd8bfa9d7d174c4d2622b05c5a410163cff531bf09f`
- **Submodules used:** `cubrid-cci` `4a914085f3`, `cubridmanager` `1835f8cdbc` (the commits that the head pins). `cubrid-jdbc` was not checked out.
- **Date:** 2026-12-23 (Asia/Seoul)

## Verdict

- **Verdict:** `no-confirmed-findings` for blocking defects (P0/P1/P2: 0). Two non-blocking P3 items remain.
- **Follow-up review required:** `no`.

The blocking finding F-01 is fixed. In a clean build with `cubridmanager`, `test_3rdparty_order_deps` now passes with every object checked.

## Status of the previous findings

| ID | Previous finding | Change | Result |
|---|---|---|---|
| F-01 | P2, the new ctest always fails with `cubridmanager` | `cm_admin` and `cub_manager` may wait for OpenSSL; README corrected | **Fixed.** Clean debug build: 1,633 objects checked, 0 unchecked, 0 violations, 0 barriers, both tests pass |
| F-02 | P3, a wait through an archive file is missed | The search starts from every output of the build step | **Fixed.** See the table below |
| F-03 | P3, in-source `build.sh clean` deletes tracked `msg` files | `clean` skips a build directory that is the source directory | **Fixed.** 8 of 8 `.msg` files remain; it was 2 of 8 |
| F-04 | P3, the Dockerfile configures without Ninja | Installs `ninja-build`, uses `-G Ninja` | **Partly fixed.** The CMake commands are right. The package line is D-01 |
| F-05 | P3, a deleted `libexpat.a` is not made again | Not changed | **Accepted.** The README documents the case and the repair |

F-02 was replayed by adding one dependency to a real `build.ninja` (`UNIT_TESTS=ON`, release, with the manager, 1,770 objects):

| Added dependency | Barriers reported |
|---|---|
| none | 0 |
| `cubridcs` on `3rdparty/libopenssl` | 29 |
| `cubridcs` on `libcrypto.a` | 29 (0 before the fix) |
| `cascci` on `libre2.a` | 111 (0 before the fix) |
| `cub_manager` on `libre2.a` | 1, so the exception covers OpenSSL only |

## Non-blocking findings

### D-01 (P3): `ninja-build` is not in the repositories that the Dockerfile uses

- **Location:** [`contrib/cloud/Dockerfile:20`](https://github.com/CUBRID/cubrid/blob/6fd4b1780e902e3465dc5bb7386f47e8408a9120/contrib/cloud/Dockerfile#L20), `yum -y install ninja-build`.
- **Condition:** the image is built from CentOS 8, the last `centos:latest`.
- **Evidence:** `dnf repoquery ninja-build make` against `vault.centos.org/8.4.2105`:

  | Repositories | Result |
  |---|---|
  | BaseOS and AppStream | `make` only |
  | PowerTools | `ninja-build-1.8.2-1.el8` |

  A reviewer found `enabled=0` for PowerTools in the CentOS 8 repository package. The `RUN` chain would stop at this line, and `&> /dev/null` hides the reason.
- **Impact:** low. The image cannot be built today for older reasons: `centos:latest` cannot be pulled, according to the author, and the same reviewer found that the older `ncurses-static` line has no match in the default repositories either. The image was not built in this review.
- **Fix direction:** add `--enablerepo=powertools`, or remove the file if nobody uses it.

### D-02 (P3): the documentation says that `clean` always empties the build directory

- **Location:** [`docs/build.md:13`](https://github.com/CUBRID/cubrid/blob/6fd4b1780e902e3465dc5bb7386f47e8408a9120/docs/build.md#L13) and the `clean` line of `build.sh -h`.
- **Actual:** when `-b` is the source directory, `clean` prints that it is not cleaned and exits 0.
- **Impact:** low. The text errs on the safe side.
- **Fix direction:** add one clause to `docs/build.md`.

## Checks on the new code

| Question | Evidence | Result |
|---|---|---|
| Does the stricter check fail a valid build? | Graph check of 14 configurations: five build types, `UNIT_TESTS` on and off, manager on and off, `WITH_CCI=OFF`, SystemTap off, and expat, libedit and OpenSSL as `SYSTEM` | 0 barriers in all |
| Does the list of allowed targets hide a wait of another target? | Dependencies added to a real manifest, including on `gen_timezone` and `cubrid_timezones` | all reported |
| Does the new unit test guard the fix? | The old search put back in a scratch copy | the test fails, as it should |
| Do the self-tests pass? | 17 tests | pass |
| Are the changed README sentences true? | Compared with the graph | yes |

The `SYSTEM` configurations used stub libraries, which is enough for the graph but not for a build.

The findings of the previous review about build order and the installed product still apply: `3rdparty/CMakeLists.txt`, `broker/CMakeLists.txt` and the engine source did not change since then.

## Static analysis

`cubrid-static-check 8b3df338a9 6fd4b1780e` exited 0:

```text
0 changed C/C++ files under src/, 0 of them .c/.cpp.
Nothing to check.
```

It does not analyze Python, CMake, shell or Dockerfiles. Those were reviewed by hand and by the probes above.

## Testcase PRs

[cubrid-testcases#5315](https://github.com/CUBRID/cubrid-testcases/pull/5315) and [cubrid-testcases-private-ex#6076](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6076) change no file, so there is no testcase to judge against the rulebooks.

```text
cubrid-tc-rules-check origin/tc/pr-9423 (733effcddb) vs origin/develop (merge-base 4553f2938e)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

## Coverage

| Paths | Reviewed by | Result |
|---|---|---|
| `cmake/check_3rdparty_order_deps.py`, `cmake/test_check_3rdparty_order_deps.py`, `3rdparty/README.md` | Delta reviewer (Opus) and coordinator, independently | complete |
| `build.sh`, `contrib/cloud/Dockerfile` | Delta reviewer and coordinator | complete, except that the image was not built |
| `3rdparty/CMakeLists.txt`, `broker/CMakeLists.txt`, `unit_tests/*`, `docs/build.md` | Previous review; not changed since | complete for Linux with Ninja |
| Concurrency, storage, recovery, HA | not applicable | the PR changes no engine source |

**Environment:** Rocky Linux 9.6, glibc 2.34, GCC 11.5, CMake 3.26.5, Ninja 1.10.2, Debug.

**Not from this PR:** `cub_manager` does not link on this host, on base or head, because the prebuilt `libevent.a` needs `sysctl`. Its objects compile, so the check covers them. `WITH_LIBOPENSSL=SYSTEM` with the manager fails to configure on base and head.

## Limits

None of these blocks the merge.

- CI at this head was still running when this was written.
- Not run: Windows, a local release build, packaging, regression suites, and the Docker image.
- CPU and memory use on a small runner, and the build time reduction in the PR description, were not measured.

**Dropped candidates:** the early declaration of `libodbc.so` as an output (its only link comes after the install step), and `MAKEFLAGS` forms that Ninja does not accept, such as `-j` alone (the default `-j4` works).

**Budget:** bounded mode, one reviewer with a target of 8 minutes, finished in about 3 minutes with about 130,000 tokens. No hard cap was enforced. Coordinator use was not measured.
