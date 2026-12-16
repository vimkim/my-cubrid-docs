# CBRD-28961 PR draft context

Companion record for [pr-body.md](pr-body.md). Not uploaded.

## Identity

- Ticket: [CBRD-28961](https://jira.cubrid.org/browse/CBRD-28961) (`Open` when the draft was prepared, 2026-12-16)
- Scope: Wave 1–4 full PoC removing forced `-Wno-*` compiler warning suppressions (`CMakeLists.txt`, `cs/sa/cubrid/unit_tests/json_builder/CMakeLists.txt`, `build.sh`, `3rdparty/CMakeLists.txt`), unused `strict_warnings_{on,off}.hpp` headers and CI exception, and 5 real bugs exposed during cleanup.
- Source repository and branch: `vimkim/cubrid`, branch `CBRD-28961-poc`
- Base: `CUBRID/cubrid` `develop` (latest merged `264aad603890412be4c928fdf30ab66178843335`)
- `SOURCE_COMMIT`: `cc7703f5c44f655fe3d54af516a5c07092b713e4`
- Diff vs `origin/develop`: `267 files changed, 2002 insertions(+), 5504 deletions(-)`
- Observed remote head before publication: branch `CBRD-28961-poc` absent on `vk` (`git ls-remote --heads vk 'CBRD-28961*'` empty, 2026-12-16); no open `CUBRID/cubrid` PR for `28961`.

## Proposal

- Target repository: `CUBRID/cubrid`; operation: `create` (Draft PR)
- Proposed title: `[CBRD-28961] Remove forced compiler warning suppressions (PoC)`
- Default assignee: `vimkim`
- Operations awaiting explicit user confirmation:
  1. Push `CBRD-28961-poc` (`cc7703f5c44f655fe3d54af516a5c07092b713e4`) to `vk` (`github.com/vimkim/cubrid`), new branch, no force.
  2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-28961-poc --assignee vimkim --title "[CBRD-28961] Remove forced compiler warning suppressions (PoC)" --body-file cbrd-28961/pr-body.md`
  3. Trigger GHA CI via `cubrid-ci-trigger` (`/run all`).
  4. JIRA transition intentionally skipped (`CBRD-28961` is `Open`; never auto-triage `Open` issues).
- Docs integration: authorized by Tier 1 workflow (`git-tier1-land` onto `my-cubrid-docs` `main`).

## Verification evidence (at `cc7703f5c4`)

- dev2 (RHEL 9, `GCC 11.5.0` / `Clang 23.1.5`):
  - `build_wave1_release_gcc` (`RelWithDebInfo`, `-Werror`): `rc=0`, `warns=0`
  - `build_wave1_debug_gcc` (`Debug`): `rc=0`, `warns=0`
  - `build_wave1_release_clang23` (`RelWithDebInfo`, `-Werror`): `rc=0`, `warns=0`
  - `build_wave1_debug_clang23` (`Debug`): `rc=0`, `warns=0`
  - `build_wave1_ut_release_clang23` (`RelWithDebInfo`, `UNIT_TESTS=ON`, `-Werror`): `rc=0`, `warns=0`, `ctest --no-tests=error -R '^test_json_builder$'` -> `1/1 Passed (0.03s)`
  - `build_wave1_ut_debug_gcc` (`Debug`, `UNIT_TESTS=ON`): `rc=0`, `warns=0`, `ctest --no-tests=error -R '^test_json_builder$'` -> `1/1 Passed (0.06s)`
- Fedora 44 (`iusefedorabtw`, `GCC 16.2.1` / `Clang 22.1.8`):
  - `build_wave1_fedora_release_gcc16` (`RelWithDebInfo`, `-Werror`): `rc=0`, `warns=0`
  - `build_wave1_fedora_debug_gcc16` (`Debug`): `rc=0`, `warns=0`
  - `build_wave1_fedora_release_clang22` (`RelWithDebInfo`, `-Werror`): `rc=0`, `warns=0`
  - `build_wave1_fedora_debug_clang22` (`Debug`): `rc=0`, `warns=0`
  - `bash -n build.sh` & `./build.sh -C clang -b /tmp/cb-buildsh-clang -p /tmp/cb-install-clang -m release configure`: exit `0`, `CMAKE_C_FLAGS=""`, `CMAKE_CXX_FLAGS=""`
- Code style: `lefthook` `codestyle.sh` passed on every commit through `cc7703f5c4`.
- `cubrid-static-check` (`compile_commands.json` from `build_wave1_debug_gcc`):

| Range | Check | New | Disposition |
| --- | --- | --- | --- |
| `264aad6038..678cb27e03` (243 files) | cppcheck | 0 (`incomplete`) | `src/parser/type_checking.c` timed out (180s, same on base); `src/base/object_representation_sr.c` timed out (180s) |
| `264aad6038..678cb27e03` | clang-tidy | 0 (`incomplete`) | `src/heaplayers/malloc_2_8_3.c` compile error (pre-existing non-standalone TU, same on base) |
| `264aad6038..678cb27e03` | PMD CPD / lizard | 0 / 0 | Clean (987 changed functions checked) |
| `678cb27e03..cc7703f5c4` (7 files) | all 4 checks | 0 / 0 / 0 / 0 | Complete & clean (51s) |
