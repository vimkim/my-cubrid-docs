# Area D: what static analysis, lint, formatting, IDE and toolchain tools miss because the files end in `.c`

Survey target: `/home/vimkim/gh/cb/develop` at HEAD `ee957d8b63` (branch `develop`). The repo was only read. Nothing was edited or built in it.
Scratch and raw logs: `/home/vimkim/.local/state/c-as-cpp-survey/evidence/D-scratch/` (written as `$S` below).
Tool versions: GNU indent 2.2.11 (the version CI pins), astyle (system), cppcheck 2.22.0 (CI uses 2.13.0), clang-tidy/clangd 23.1.5 (Homebrew), g++ 11.5.0, CodeQL CLI from `~/.local/opt/codeql`.

## 0. Baseline facts (Verified)

| Fact | Value | Evidence |
|---|---|---|
| Tracked `.c` files | 367 | `git ls-files '*.c' \| wc -l` |
| Unique `.c` files compiled by g++ (`-x c++ -std=c++17`) | 338 (947 DB entries) | `$S/c_compile_lang.txt`, `$S/cxx_compiled_c_files.txt` |
| Unique `.c` files compiled by gcc (`-x c`) | 6: `src/compat/dbtype_function.c`, `src/executables/gencat.c`, `src/cm_common/cm_broker_jni.c`, and the generated `csql_grammar.c`, `csql_lexer.c`, `timezones.c` | `grep '^gcc' $S/c_compile_lang.txt` |
| Tracked `.c` files in no compile DB | 40 (29 in `contrib/`, 11 in `src/`: Windows-only, `#include`d, or unused, e.g. `src/connection/wintcp.c`, `src/heaplayers/malloc_2_8_3.c`, `src/optimizer/rewriter/query_rewrite_unused_function.c`) | `$S/c_not_in_full_db.txt`, `$S/c_not_in_root_db.txt` |
| Root DB (582 entries, 1 per file) and full DB (1545 entries) cover the same 344 `.c` files | the same 11 `src/` files are missing from both | Python comparison in this session |
| The C++ compile is selected by `set_source_files_properties(... PROPERTIES LANGUAGE CXX)` | `cubrid/CMakeLists.txt:688`, `sa/CMakeLists.txt:736`, `cs/CMakeLists.txt:488,565`, `util/CMakeLists.txt:28..105`, `cm_common/CMakeLists.txt:31,64,82,96`, `broker/CMakeLists.txt:41` | grep |
| Origin | `4feb3eb3a6` 2017-08-01 "[CBRD-21142] Compile CUBRID code using C++ compiler (#719)", which also added `c_to_cpp.sh` | `git show 4feb3eb3a6` |
| `.c` files in `src/` that contain C++ tokens (`std::`, `template<`, `namespace`, `cub*::`) | 94 of 338 | `git grep -lE '\bstd::\|\btemplate\s*<\|\bnamespace\b\|\bcub[a-z_]+::' -- 'src/*.c'` |
| `.h` files in `src/` that contain C++ tokens | 54 of 367 | same grep over `src/*.h` |

## 1. Tool → how it picks the language → effect on CUBRID `.c` files

| Tool / process | How it picks the language | Effect on CUBRID `.c` (and `.h`) files | Evidence | Status |
|---|---|---|---|---|
| **GNU indent 2.2.11** (CI `code-style` job + lefthook pre-commit) | By extension in `codestyle.sh`: `.c\|.h\|.i` → `indent` (a C-only formatter). `.cpp\|.hpp\|.ipp` → `astyle` | C++ in `.c` files is mangled. 617 `INDENT-OFF/ON` blocks in 94 `.c` files guard against this, and the mangled C++ outside those blocks is now canonical | `.github/workflows/codestyle.sh:22-29`, `check.yml:91-123`, `lefthook.yml:3-7`, `src/AGENTS.md:58-64` | Verified |
| **astyle** | Only runs on `.cpp/.hpp/.ipp` | Never formats the 338 C++-compiled `.c` files | `codestyle.sh:27-28` | Verified |
| **cppcheck in CI** (`check.yml` job `cppcheck`, 2.13.0) | By extension: `.c` and `.h` are parsed as **C**. No `--language`, no `-D`, no `-I` | Of the 338 C++-compiled `.c` files, 141 stop with `syntaxError` ("...is invalid C code") and 42 with `#error`. Both IDs are in the CI suppression list, so the job passes with no findings | `check.yml:185`, `.github/workflows/cppcheck-spr-list`, `$S/cppcheck/sweep_c*` | Verified |
| **cppcheck `--language=c++`** | Forced | 132 of the 141 parse failures go away, and 5,858 more findings appear (511 of them in high-signal rules) | `$S/cppcheck/compare_summary.txt` | Verified |
| **clang-tidy with `-p <DB>`** | Takes the DB command line, which has `-x c++ -std=c++17` | Parses the file as C++, so C++ checks run | `$S/clang-tidy/qhj_withdb.*` (`"-x" "c++"`, 894 `modernize-use-nullptr` hits) | Verified |
| **clang-tidy with no DB entry (`--` or file not in DB)** | By extension → C | Parsing stops early (`unknown type name 'bool'`, `'thread' file not found`). No C++ checks run | `$S/clang-tidy/qhj_nodb.*` (`"-x" "c"`, 2 errors, 0 check hits) | Verified |
| **clang-tidy configuration** | No `.clang-tidy` in the repo or its parent directories | Default checks only. Nothing chosen for C++-compiled `.c` files | `ls` (none found) | Verified |
| **clangd, file in DB** | DB command (`-x c++`) | Correct (C++) | `$S/clangd/src_query_query_hash_join.c.err` "Compile command from CDB ... -x c++ -std=c++17" | Verified |
| **clangd, `.c` not in DB** (interpolated) | Copies flags from a nearby `.c`, but **drops `-x c++` and `-std=c++17`**. Still C++ only because `--driver-mode=g++` treats `.c` input as C++, which clang says is deprecated | Works for now, but the C++ standard is clang's default and not C++17. It will break if clang removes the deprecated behaviour | `$S/clangd/src_base_rand.c.err:20-22` ("treating 'c' input as 'c++' when in C++ mode, this behavior is deprecated") | Verified |
| **clangd, header** (interpolated) | Picks the closest-named TU. If that TU is one of the gcc-compiled `.c` files, the header is parsed as `c-header` | `src/compat/dbtype_def.h`, `dbtype.h`, `dbtran_def.h`, `dbtype_function.h` all take `dbtype_function.c` (gcc) as proxy and are parsed as C: bogus `unknown type name 'bool'` (1 error in `dbtype_def.h`, 13 in `dbtype_function.h`). clangd also segfaulted on `dbtype_function.i` (rc=139) | `$S/clangd/hdr/summary.txt`, `$S/clangd/src_compat_dbtype_def.h.err`, `$S/clangd/src_compat_dbtype_function.i.err` | Verified |
| **CodeQL `--build-mode=none`** (personal `my-cubrid/static-analysis/codeql/run.sh`) | By extension: `.c` → `clang` (C), `.cpp` → `clang++ -std=c++17` | `.c` files with C++ are extracted as C. In a toy test the `.c` copy had 500 extractor errors and the same file as `.cpp` had 0. The README already triages 338 + 153 hits as "misparsed" | `run.sh:20`, README:97-98, `$S/codeql_toy/db/log/extraction_commands.json`, `$S/codeql_toy/codeql_toy_summary.txt` | Verified |
| **cubrid-static-check** (personal) | cppcheck: forced `--language=c++` plus GCC `-D`s. clang-tidy: per-file DB with `-x c++`. lizard `-l cpp`, PMD CPD `--language cpp` | Handles the problem correctly. Remaining gaps: headers are analyzed only through the `.c`/`.cpp` files that include them, and a `.c` file with no DB entry borrows the first sibling's flags. Today none of the gcc-compiled `.c` files is that first sibling | `~/.local/bin/cubrid-static-check:298-301,329,370,453,227-237` | Verified |
| **g++ warnings** | Compiler flags | For the C++-compiled `.c` TUs, `-Wmissing-prototypes` (C only) and `-fstack-protector-strong` (debug/optdebug C only) are lost. No C++ replacement (`-Wmissing-declarations`) is enabled | `CMakeLists.txt:237-249,645-650`, `$S/flag_asymmetry_db.txt` | Verified |
| **GitHub linguist** | By extension; no `.gitattributes` override | The repo shows as "C 40.4 MB / C++ 11.3 MB", although almost all `.c` code is compiled as C++ | `gh api repos/CUBRID/CUBRID/languages` | Verified |
| **git diff hunk headers** | No root `.gitattributes` (only `msg/` and `pl_engine/` have one); default funcname rule = any line that starts in column 0 | Constructs that indent pushed to column 0 become the hunk header, e.g. `@@ ... @@ for (const auto & it:internal_class->m_unique_stats.get_map ())` | `$S/gitdiff/hunk_header.txt` | Verified (Low) |
| **Windows project files** | No `.vcxproj` is tracked (`win/` has 164 files, 0 vcxproj). CMake `LANGUAGE CXX` applies to MSVC too | No separate CompileAs drift | `git ls-files \| grep -c vcxproj` = 0 | Verified |
| **Editors** | `.nvim.lua` and `.vscode/` are untracked personal files. vim filetype `c` uses C cindent/treesitter on `.c` | Highlighting and indentation of C++ constructs in `.c` files are C-based. Cosmetic | `.nvim.lua:1-34` (untracked) | Suspected (Low) |
| **License check, memory-header check** | Extension lists include both `.c` and `.cpp` | No effect | `check.yml:45,231` | Verified (no issue) |

## 2. Findings

### D-1 (High, Verified): CI cppcheck parses C++-compiled `.c`/`.h` files as C, and the resulting parse failures are suppressed, so the job is silent on about half the engine

- **Evidence**: `check.yml:185` runs `cppcheck --force -j4 --inline-suppr --suppressions-list=.github/workflows/cppcheck-spr-list --quiet --enable=warning $f`, with no `--language` and no `-I`/`-D`. `cppcheck-spr-list` suppresses `syntaxError`, `objectIndex`, `unknownMacro`, `internalAstError` (since `eee7551fa1`, 2021-03-26) and `preprocessorErrorDirective` (`5defca1c88`, 2025-05-19, CBRD-26061).
- **Sweep** (the same flags minus the suppression list, run on all 338 C++-compiled `.c` files; `$S/cppcheck/sweep_c_summary.txt`):
  - 184 of 338 files hit at least one of the suppressed configuration or parse errors.
  - 141 files hit `syntaxError`, 140 of them "Code '...' is invalid C code". Top tokens: `template<...` (42), `std::string` (14), `std::int64_t` (14), `std::vector` (12), `namespacecubxasl{` (9), `namespacecubconn::` (9), `C++ cast <...` (9).
  - 42 files hit `preprocessorErrorDirective`, 16 of them via `src/query/numeric_opfunc.h:53-54` `#error "GCC or Clang required"`, because cppcheck does not define `__GNUC__`.
- **Direct comparison on `src/query/query_hash_join.c`** with GCC defines added (`$S/cppcheck/gnu_c_nosupp.err` vs `gnu_cxx_nosupp.err`):
  - As C: 1 error (`src/query/expr_batch.h:75:1: Code 'namespacecubxasl{' is invalid C code. [syntaxError]`) after 0.12 s. Nothing else is analyzed.
  - As C++: 887 warnings and 113 style findings in 6 s, including `query_hash_join.c:9191 nullPointerRedundantCheck`.
- **Headers**: cppcheck also treats `.h` as C. `cppcheck src/storage/heap_file.h` stops at `oos_small_vector.hpp:36:1 ... 'template<...' is invalid C code` (`$S/cppcheck/hdr_toy/result.txt`). The 54 `src/*.h` files that contain C++ are in the same position.
- **What C++ mode adds** (`$S/cppcheck/compare_summary.txt`, `only_in_cxx_mode.txt`, `only_in_cxx_highsignal.txt`):
  - Files with configuration or parse errors drop from 184 to 51.
  - Non-configuration findings rise from 126 to 5,984. 5,858 are reported only in C++ mode, mostly the noisy `uninitMemberVarNoCtor` (3,066) and `dangerousTypeCast` (2,164).
  - 511 high-signal findings are reported only in C++ mode (483 of them in `.c` files): `nullPointerRedundantCheck` 325, `assertWithSideEffect` 117, `invalidPrintfArgType_sint` 23, `ctunullpointer` 9, `nullPointerOutOfMemory` 7, `uninitvar` 6, `nullPointer` 6, `wrongPrintfScanfArgNum` 6, `autoVariables` 5, `memleakOnRealloc` 4.
  - Spot checks:
    - `src/executables/master_heartbeat.c:1452`, `pids = (pid_t *) realloc (pids, size);`: a real leak of the original pointer when realloc fails.
    - `src/storage/heap_file.c:20092` `wrongPrintfScanfArgNum`: a false positive, because cppcheck runs without `-I` and cannot expand `VFID_AS_ARGS`.
- **Fix**: in CI, pass `--language=c++` for files that `CMakeLists` marks `LANGUAGE CXX` (or for all `src/**/*.c|*.h`), add `-D__GNUC__=11 -D__SIZEOF_INT128__=16 -D__x86_64__` (cubrid-static-check already does this), and stop suppressing `syntaxError`/`preprocessorErrorDirective` globally. Report them as "file not analyzed" instead. A better option is `--project=compile_commands.json`.

### D-2 (High, Verified): GNU `indent` (a C formatter) is the required formatter for C++ code in `.c` and `.h` files. Damage is guarded by hand with 617 blocks, and the C++ outside them is mangled in the tree

- **Evidence**:
  - `codestyle.sh:22-25`: `.c|.h|.i) indent -l120 -lc120`. It runs in CI (`check.yml:91-123`, which fails on any diff) and in the lefthook pre-commit hook (`lefthook.yml:3-7`, glob `*.{c,h,cpp,hpp,i,ipp}`).
  - The project documents the workaround itself: `src/AGENTS.md:59`: "GNU `indent` misformats C++ syntax (`try`/`catch`, templates, lambdas). Wrap C++-only blocks ... with `/* *INDENT-OFF* */`".
  - The original decision is in `6cf2f857ee` (2017-08-03): "Since indent does not understand C++, I did manual formatting and disable indent for C++ block."
- **Counts** (`$S/indent_off_summary.txt`, `$S/indent_off_blocks_c.txt`):
  - `.c` files: 617 `INDENT-OFF/ON` blocks (618 OFF markers) in 94 files.
  - `.h` files: 90 OFF markers in 41 files. `.cpp/.hpp` files: 69 OFF markers in 12 files.
  - By heuristic, 509 of the 617 `.c` blocks contain at least one C++ token: `::` 417, `std::` 232, templates 204, references 62, `new/delete` 61, lambdas ~59 (regex, a few false positives), `auto` 40.
  - By module: storage 178, query 160, transaction 135, base 39, executables 38. Top files: `heap_file.c` 120, `log_recovery.c` 38, `query_hash_join.c` 36, `error_manager.c` 25.
- **Damage in the tree that passed CI** (`$S/indent_damage_in_tree.txt`, 61 lines):
  - 35 template uses mangled to `std::lock_guard < std::mutex > lock (...)` / `std::vector < T_CALL_PARAM_SLOT > &slots`, e.g. `src/base/message_catalog.c:529`, `src/broker/cas_execute.c:4582`, `src/communication/network_interface_cl.c:12266` (`std::vector < DB_VALUE > &out_args, DB_VALUE & result`).
  - 19 C++ casts mangled to `static_cast < DWORD > (bufsize)`.
  - 5 lambdas mangled to `static bool is_initialized =[](){` (`src/base/system_parameter.c:6666`, `src/object/transform.c:578`, `src/parser/scanner_support.c:289`, `src/base/language_support.c:5476,5517`).
  - 2 range-for statements dedented to column 0. `src/query/query_executor.c:20789-20790` is `// *INDENT-OFF*` followed by `for (const auto & it:internal_class->m_unique_stats.get_map ())`, both at column 0: the damage was frozen inside the guard (last touched in `c5bd5e8f42`).
- **Reproduction** (`$S/indent_demo/`):
  - `load_db.c` with its markers removed and then indented gives 33 changed lines (`load_db.indent.diff`): `cubload::load_args & args`, `for (const cubload::stats & stat:stats)` at column 0, `batch_handler b_handler =[&](const batch & batch)->int {`, a lambda body's statement re-indented, and `try {}` braces re-styled. The in-tree file is stable under indent (0-line diff, `load_db.orig.indent.diff`): the guards are what keep it readable.
  - Toy file (`toy/toy.indent.diff`): `static std::map<int, std::vector<std::string>> g_map;` becomes a 5-line `static\n  std::map < int,\n  std::vector <\n  std::string >>\n  g_map;`, and every later declaration (`auto up`, `int total`, `unsigned shifted`) is split across two lines. The output still compiles (`g++ -fsyntax-only` OK), so the damage is to readability and review, not to semantics.
- **Impact**: contributors must hand-guard every C++ construct. Unguarded C++ is canonicalized into a misleading form (`DB_VALUE & result` reads like a bitwise AND, `x:v` hides a range-for). Diffs churn whenever someone fixes the format by hand. New C++ code in `.c` files cannot use the project's C++ style (astyle GNU).
- **Fix**: format the C++-compiled `.c` files with astyle (or clang-format) using the `.cpp` options. Or rename C++-heavy `.c` files to `.cpp` (the 94 files with C++ tokens, starting with the top 15 `INDENT-OFF` files). At minimum, select the formatter by the CMake language rather than the extension.

### D-3 (Medium, Verified): CodeQL with `--build-mode=none` (personal suite) extracts `.c` files as C; part of its false-positive rate comes from this

- **Evidence**: `my-cubrid/static-analysis/codeql/run.sh:20` uses `codeql database create ... --language=cpp --build-mode=none --source-root=$src/src`.
- **Toy reproduction** (`$S/codeql_toy/`): the same C++ source was saved as `toy.c` and `toy_same.cpp`. `db/log/extraction_commands.json` shows `--mimic clang ... -c toy.c` (C, no `-std`) and `--mimic clang++ -std=c++17 ... toy_same.cpp`. Extractor errors: `toy.c` 500 (`identifier "namespace" is undefined`, `identifier "typename" is undefined`), `toy_same.cpp` 0.
- **The README already reports the symptom** (`README.md:97-98`): `cpp/useless-expression` 338 hits, 1 real, "The rest are `MOP` and `bool` declarations that build-mode none misparsed". `cpp/ambiguously-signed-bit-field` 153 hits, 0 real, "`std::int64_t` members and `public:` misread as bit fields". Both match `.c` files being parsed as C. The cause is Suspected only in the sense that I did not rebuild the full CUBRID database.
- **Fix**: build the database with a traced build (`--command 'just build'` or cmake/ninja), or use build-mode none with `.c` files renamed. Then re-triage the dropped queries.

### D-4 (Medium, Verified): clangd and clang-tidy are correct only while the DB has an entry for the file. Headers and files without an entry get C or an unspecified C++ standard

- With the DB: correct. `clang-tidy -p build_preset_debug_gcc` on `query_hash_join.c` passes `-x c++ -std=c++17` and reports 894 `modernize-use-nullptr` and 240 `cppcoreguidelines-pro-type-cstyle-cast` hits (`$S/clang-tidy/qhj_withdb.out`).
- Without an entry (the fixed `--` DB): `-x c`, so parsing stops at `src/compat/dbtype_def.h:826:7: error: unknown type name 'bool'` and `thread_compat.hpp:31:10: 'thread' file not found`, and no checks run (`$S/clang-tidy/qhj_nodb.out`). The same happens to anyone who runs a tool without `-p` and has no `compile_commands.json` symlink in the checkout. The symlink is untracked and per developer.
- Headers: clangd interpolation chose `dbtype_function.c`, which is compiled as C, for 4 core `src/compat` headers (`dbtype_def.h`, `dbtype.h`, `dbtran_def.h`, `dbtype_function.h`) and parsed them as `c-header`. 41 other headers sampled in `compat`, `cm_common`, `executables` and `parser` were parsed as `c++-header` (`$S/clangd/hdr/summary.txt`). The editor shows bogus `bool` errors and hides C++ diagnostics in the headers that every TU includes.
- `.c` files without an entry (`rand.c`, `query_rewrite_unused_function.c`): the interpolated command drops `-x c++` and `-std=c++17`. The file is still C++ only because of clang's deprecated "treating 'c' input as 'c++' when in C++ mode" (`$S/clangd/src_base_rand.c.err:20-22`).
- There is no `.clang-tidy` in the repo, so there is no agreed C++ check set (for example `bugprone-undefined-memory-manipulation`, `bugprone-sizeof-expression`, `cert-oop57-cpp`, `cppcoreguidelines-pro-type-member-init`, `misc-definitions-in-headers`).
- **Fix**: add a tracked `.clangd` `CompileFlags: If: PathMatch: src/.*\.(c|h|i)$ Add: [-xc++, -std=c++17]`, except the 3 genuinely C files (or rename them). Add a `.clang-tidy`. Long term, renaming removes the ambiguity.

### D-5 (Medium, Verified): C++-compiled `.c` files lost `-Wmissing-prototypes` and `-fstack-protector-strong`, and nothing replaced them. 58 undeclared external functions exist

- **Flags**:
  - `CMakeLists.txt:645-650`: C flags have `-Wmissing-prototypes`. C++ flags have no `-Wmissing-declarations`. Release adds `-Werror` to both.
  - `CMakeLists.txt:237-249`: `-fstack-protector-strong` appears only in `CMAKE_C_DEBUG_FLAGS`/`CMAKE_C_OPTDEBUG_FLAGS`.
  - DB census (`$S/flag_asymmetry_db.txt`): g++ `.c` entries: 947, with `-fstack-protector-strong`=0, `-Wmissing-prototypes`=0, `-Wmissing-declarations`=0. gcc `.c` entries: 12, with both flags = 12.
  - g++ rejects the C flag: `cc1plus: warning: command-line option '-Wmissing-prototypes' is valid for C/ObjC but not for C++`.
  - History: `65faec3041` (2019) "fix -Wmissing-prototypes warning" only touched `cm_broker_jni.c`, one of the few files still compiled as C, so the warning fires only there.
- **Sweep**: g++ `-fsyntax-only -Wmissing-declarations -Wnon-virtual-dtor -Wsuggest-override -Wextra-semi -Wdelete-non-virtual-dtor` over all 947 g++ `.c` DB entries, run in each entry directory with `-o/-MD/-MF/-MT/-c` stripped, `-P24`. 947 logs, 0 failures. Raw logs: `$S/wmd/logs/NNNN.log`. Summary: `$S/wmd/summary.txt`.
  - **`-Wmissing-declarations`: 58 unique functions in 30 `.c` files** (`$S/wmd/missing_declarations_in_c.txt`). By module: storage 13, transaction 12, compat 10, executables 5, object 3, base 3, query 3, parser 3, api 2, loaddb/broker/connection/session 1 each.
  - Classification (`$S/wmd/missing_decl_classification.txt`):
    - **38 are used only in their own file and should be `static`**, e.g. `log_manager.c` daemon init functions, `page_buffer.c:18547.. pgbuf_*_daemon_init`, `file_manager.c:12144 parse_target_vfid`, `parser_support.c:1152 pt_is_group_concat` (never referenced), `keyword.c:932 verify_test`.
    - **19 are declared in a header that the defining file does not include**, e.g. `statistics_sr.c:112 xstats_update_statistics` vs `xserver_interface.h:212`, `db_macro.c:1920.. db_domain_*` vs `dbi.h:367`, `cas_cgw_function.c:790 fn_fetch` vs `cas_function.h:48`.
    - 1 is reached through a local `extern` in another file: `object_primitive.c:11125 data_readval_string` via `load_object.c:77`.
  - In C, a header/definition mismatch would be silent UB, and C++ name mangling turns it into a link error. Generic external names such as `verify_test`, `parse_target_vfid`, `print_log_msg` and `fn_fetch` in the global namespace still create ODR and interposition risk across the shared libraries.
  - Other C++ warnings (all low): `-Wnon-virtual-dtor` 14 (headers: `printer.hpp` 5, `epoll.hpp`, `connection_cl.h`, `client_support.h`), `-Wsuggest-override` 8 (1 in `src/storage/btree_load.c`), `-Wextra-semi` 4, `-Wdelete-non-virtual-dtor` 0.
- **Fix**: add `-Wmissing-declarations` to `CMAKE_CXX_FLAGS` (both branches) after fixing the 58 (make 38 `static`, include the right header in 19, move 1 declaration into a header). Add `-fstack-protector-strong` to `CMAKE_CXX_DEBUG_FLAGS`/`OPTDEBUG`. Optionally add `-Wnon-virtual-dtor`.

### D-6 (Low, Verified): the language reported for the repo, and git hunk headers, are misleading

- GitHub linguist reports `{"C":40457762,"C++":11275636,...}` because no `.gitattributes` sets `linguist-language`. Anyone reading the language bar, code search filters or GitHub default-setup Code Scanning gets "mostly C". There is no CodeQL, Coverity or Sonar config in `.github/` (verified by `ls .github/workflows`).
- There is no root `.gitattributes`, so there is no `diff=cpp`. Code that indent dedented to column 0 becomes the hunk header: `git diff --no-index` of a one-line edit in `query_executor.c` shows `@@ -20793,7 +20793,7 @@ for (const auto & it:internal_class->m_unique_stats.get_map ())` (`$S/gitdiff/hunk_header.txt`).
- **Fix**: `*.c linguist-language=C++ diff=cpp` for `src/**` in a root `.gitattributes`, or rename the files.

### D-7 (Low, Verified): `__cplusplus` conditionals in `.c` files have one dead branch; headers carry 400 guards

- There are only 3 `__cplusplus` conditionals in `.c` files. `src/query/numeric_opfunc.c:45` `#if defined (__cplusplus) #include <cmath>` is always taken. Its non-C++ branch is dead: the file is in `LANGUAGE CXX` lists and already contains C++ (`std::`). `src/heaplayers/malloc_2_8_3.c:677,1170` is third-party code and is only `#include`d.
- `.h` files have 400 `__cplusplus` lines in 181 headers. They are not dead, because 6 TUs are still compiled as C (including the generated `csql_grammar.c` and `csql_lexer.c` built by gcc `-x c`), so headers must stay valid C. This is why tools that pick a C proxy for a header (D-4) disagree with the C++ TUs.
- Raw: `$S/cplusplus_in_c.txt`.

### D-8 (Low, Verified): people and process assume C semantics

- `src/AGENTS.md:5,34,51,58-64` explain the C++ compile and the indent workaround. The root `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md` describe the engine only as "C/C++17". There is no rule for when to write C++ in a `.c` file versus creating a `.cpp`, beyond "Prefer `.cpp` files for new STL-heavy code" (`src/AGENTS.md:51`).
- Only one comment in a `.c` file marks C++ (`src/storage/heap_file.c:36154 // C++ code`). Nothing in the file headers tells a reader or reviewer that the file is compiled as C++.
- Commit history shows that C-only assumptions break builds: `4925534e6f` (CBRD-27045) fixed a Clang failure after VLA initializers had been written into a `.c` file ("CUBRID's .c files are compiled using a C++ compiler by CMake, which causes this issue"). `CMakeLists.txt:651-656` now adds `-Wno-vla-cxx-extension` for Clang because "CUBRID compiles its .c sources as C++ on purpose".
- `c_to_cpp.sh` (tracked at the repo root) runs `git mv` on every `.c` file under a directory, and under the current directory when called with no argument. It is a footgun, documented in `src/AGENTS.md:5`.

### D-9 (Info, Verified): cubrid-static-check (personal tool) handles the language correctly

- `~/.local/bin/cubrid-static-check`, the same file as `/home/vimkim/my-cubrid/static-analysis/static-check/cubrid-static-check`:
  - cppcheck: `--project=<per-file DB> --language=c++` plus `CPPCHECK_DEFINES` (lines 52-55, 298-301).
  - clang-tidy: `-p <DB>` (line 329). The DB entries carry `-x c++`.
  - lizard `-l cpp` (line 370) and PMD CPD `--language cpp` (line 453).
- Gaps:
  - (a) Changed headers are analyzed only through the `.c`/`.cpp` files that include them (it says so itself, line 654).
  - (b) `template_for` (lines 227-237) gives a `.c` file with no DB entry the flags of the **first sibling, sorted by name**. For `src/compat`, `src/executables` and `src/cm_common` that sibling is currently a g++ file (`cnv.c`, `checksumdb.c`, `cm_broker_admin.c`), so the result is correct today but fragile.
  - (c) `by_rel` keeps only the last DB entry per file, so only one of the `SA_MODE`/`CS_MODE`/`SERVER_MODE` builds is analyzed. This gap is not about the language.

## 3. Counts

| Metric | Count | Raw |
|---|---|---|
| `INDENT-OFF/ON` blocks in `.c` | 617 blocks / 94 files (618 OFF markers) | `$S/indent_off_blocks_c.txt` |
| `INDENT-OFF` in `.h` / `.cpp+.hpp` | 90 markers / 41 files; 69 markers / 12 files | `$S/indent_off_h.txt`, `$S/indent_off_cpp.txt` |
| Indent-mangled C++ lines in `.c` (templates, casts, lambdas, range-for) | 35 / 19 / 5 / 2 | `$S/indent_damage_in_tree.txt` |
| CI-style cppcheck (C) on 338 files: files with a suppressed parse/config error | 184 (`syntaxError` 141, `#error` 42) | `$S/cppcheck/sweep_c/`, `sweep_c_summary.txt` |
| cppcheck C → C++: parse failures removed / new findings / new high-signal | 132 / 5,858 / 511 | `$S/cppcheck/compare_summary.txt`, `only_in_cxx_*.txt` |
| `-Wmissing-declarations` hits in C++-compiled `.c` | 58 functions / 30 files (38 should be static, 19 header not included, 1 local extern) | `$S/wmd/` |
| `-Wnon-virtual-dtor` / `-Wsuggest-override` / `-Wextra-semi` | 14 / 8 / 4 (almost all in headers) | `$S/wmd/*.txt` |
| `__cplusplus` conditionals in `.c` / `.h` | 3 lines in 2 files (1 dead branch) / 400 lines in 181 headers | `$S/cplusplus_in_c.txt` |
| Core headers clangd parses as C | 4 of 45 sampled (`src/compat/dbtype*.h`, `dbtran_def.h`) | `$S/clangd/hdr/summary.txt` |

## 4. Commands (reproducible; all output under `$S`)

```bash
S=/home/vimkim/.local/state/c-as-cpp-survey/evidence/D-scratch; cd /home/vimkim/gh/cb/develop
# indent blocks
python3 $S/indent_blocks.py $S/indent_off_blocks_c.txt
# indent reproduction (copies only)
sed -E '/INDENT-(OFF|ON)/d' src/loaddb/load_db.c > $S/indent_demo/load_db.indented.c && (cd $S/indent_demo && indent -l120 -lc120 load_db.indented.c)
# cppcheck sweeps (CI flags minus suppressions; C++ variant adds --language=c++)
xargs -P16 -n1 $S/cppcheck/sweep_one.sh     $S/cppcheck/sweep_c   < $S/cxx_compiled_c_files.txt
xargs -P16 -n1 $S/cppcheck/sweep_one_cxx.sh $S/cppcheck/sweep_cxx < $S/cxx_compiled_c_files.txt
python3 $S/cppcheck/compare.py $S
# single-file cppcheck, GCC defines
cppcheck [--language=c++] -D__GNUC__=11 -D__SIZEOF_INT128__=16 -D__x86_64__ -DLINUX -DSERVER_MODE --max-configs=1 --inline-suppr --quiet --enable=warning,style,portability src/query/query_hash_join.c
# clang-tidy with/without DB
clang-tidy -p build_preset_debug_gcc --checks=-*,modernize-use-nullptr,cppcoreguidelines-pro-type-cstyle-cast,bugprone-undefined-memory-manipulation --extra-arg=-v src/query/query_hash_join.c
clang-tidy <same checks> --extra-arg=-v src/query/query_hash_join.c -- -Isrc/base ... -DSERVER_MODE
# clangd
clangd --check=<file> [--check-locations=false] --background-index=false --log=verbose
# -Wmissing-declarations pass (947 g++ .c entries, in entry dir, -o/-MD/-MF/-MT/-c stripped)
seq 0 946 | xargs -P24 -I{} $S/wmd/run_one.py $S/wmd/jobs.json {} $S/wmd/logs; python3 $S/wmd/summarize.py $S
# CodeQL toy
codeql database create db --language=cpp --build-mode=none --source-root=src   # in $S/codeql_toy
```

## 5. Caveats

- The cppcheck sweep used 2.22.0. CI uses 2.13.0. Both versions pick the language by extension (`--language` exists in both), and the "invalid C code" `syntaxError` happens in both. The exact counts may differ.
- CI checks only changed files. The sweep checks all 338 files to measure what CI would miss for any file.
- The `INDENT-OFF` C++ token classification is regex-based (for example, SQL `[a]` strings in `util_sa.c` were counted as lambdas). The 509/617 figure is approximate. The 617 and 94 totals are exact.
- The C++-only cppcheck findings were not triaged beyond the spot checks above. Treat them as candidates, not defects.
