# Verification of minor fixes: CUBRID/cubrid#9423 (CBRD-28850) at `17c457d980`

- **Pull request:** [#9423](https://github.com/CUBRID/cubrid/pull/9423) "Stop 3rdparty builds from blocking the engine", author `vimkim` (Draft)
- **Goal:** confirm the fixes for the two P3 items of the [previous review](code-review-pr9423-6fd4b1780e.md) and for the Greptile comment, and look for regressions.
- **Snapshot:** base and merge base `ce85906f29e362e82de332dec46141c354eecf86`, head `17c457d980905cb5118b837019fcd34ec1268401`
- **Full PR patch:** 10 files, SHA-256 `6672f4b769ff5c76520ace5e0462e5d5a67837567cffa5f122134d96ce59b663`
- **Submodules used:** `cubrid-cci` at the commit that the head pins. `cubridmanager` was turned off in the build, and `cubrid-jdbc` was not checked out.
- **Date:** 2026-12-23 (Asia/Seoul)

## Verdict

- **Verdict:** `no-confirmed-findings`. No P0, P1, P2 or P3 finding is open.
- **Follow-up review required:** `no`.

## What changed since `6fd4b1780e`

- `3362ff6699` holds the fixes: `build.sh`, `contrib/cloud/Dockerfile` and `docs/build.md`, four changed lines in total.
- `17c457d980` merges `develop` (`ce85906f29`, #9077 for `checksumdb`). The merge has no conflict resolution or extra edit, and the PR still changes no file under `src/`. #9077 is not part of this PR and was not reviewed here.

## Status of the items

| Item | Change | Result |
|---|---|---|
| Greptile, `build.sh`: compile and install could use different `ninja` programs | `build_install` runs `cmake --build $build_dir --target install` | **Fixed.** See below |
| D-01 (P3): `ninja-build` is not in the default CentOS 8 repositories | `yum -y --enablerepo=powertools install ninja-build` | **Fixed.** The CentOS 8 repository package names it `[powertools]` with `enabled=0`, and the previous review found `ninja-build` there |
| D-02 (P3): the text said that `clean` always empties the build directory | `docs/build.md` and `build.sh -h` name the exception | **Fixed.** The text matches the code |

### The install step

A build directory was configured with `CMAKE_MAKE_PROGRAM=/usr/bin/ninja` and compiled with `build.sh compile` (GCC 11.5, debug). Then a `ninja` that always fails was put first in `PATH`:

| Command | Exit | Result |
|---|---|---|
| `build.sh ... install`, new code | 0 | 443 entries installed, the failing `ninja` was never called |
| `cmake -E chdir <build dir> ninja install`, old code | 97 | the failing `ninja` was called |
| `build.sh ... install` into a directory without write permission | 1 | "Installation failed" is still reported |

The first two attempts of this test failed because of the test itself: Catch2 configures its own nested build and found the failing `ninja` in `PATH`. The compile step then ran with a normal `PATH`, and only the install step used the failing one.

## Other checks

- **New ctests** in the same build: both pass, with 1,599 objects checked, 0 unchecked, 0 violations and 0 barriers.
- **Static analysis:** `cubrid-static-check ce85906f29 17c457d980` exited 0 with "0 changed C/C++ files under src/ ... Nothing to check." It does not analyze shell, Python, CMake or Dockerfiles.
- **Testcase PRs:** [cubrid-testcases#5315](https://github.com/CUBRID/cubrid-testcases/pull/5315) and [cubrid-testcases-private-ex#6076](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6076) change no file. `cubrid-tc-rules-check` reports 0 errors and 0 warnings for 0 files.

## Coverage and limits

| Paths | Result |
|---|---|
| `build.sh`, `contrib/cloud/Dockerfile`, `docs/build.md` | complete, except that the image was not built |
| The other 7 files of the PR | unchanged since the [previous review](code-review-pr9423-6fd4b1780e.md), whose results still apply |

- The coordinator did this round alone. No specialist reviewer was started for four changed lines, so there was no independent second review.
- The cloud image still cannot be built, for older reasons that this PR does not cause: `centos:latest` cannot be pulled, and the older `ncurses-static` line has no matching package. The [PR context](pr-context.md) records both.
- CI at this head and the Greptile review were still running when this was written.
- Not run: Windows, a local release build, packaging, regression suites. Resource use on a small CI runner was not measured.
