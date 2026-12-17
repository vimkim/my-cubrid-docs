# Area A: build matrix, C/C++ mixing, and ABI, layout, ODR and linkage across C and C++ TUs

Repo: `/home/vimkim/gh/cb/develop` @ `ee957d8b63` (develop). Build examined: `build_preset_debug_gcc` (Debug, GCC 11.5, Linux x86-64).
The repo was not modified. Scratch files are in `/home/vimkim/.local/state/c-as-cpp-survey/evidence/A/`.
Paths are relative to the repo root unless they say otherwise.

C++ exceptions and noexcept are out of scope for this area. The only cross-reference is in A-14 (longjmp across C++ frames).

---

## (a) Build matrix

### a.1 Totals (compile_commands.json, verified against build.log)

| Source | Compiler | Entries in compile DB | build.log "Building ... object" |
|---|---|---|---|
| `.c` | g++ `-std=c++17` | 947 | 947 (`Building CXX object ...c.o`) |
| `.c` | gcc (true C) | 12 | 12 (`Building C object`) |
| `.cpp` | g++ | 586 | (included in 1533 CXX) |
| **all** | | **1545** | 1545 (12 C + 1533 CXX) |

The 12 gcc entries are 6 unique true-C files:

| True-C file | Targets | How it is forced to C |
|---|---|---|
| `src/compat/dbtype_function.c` | cubridsa, cubridcs, cubridcs_mc | `COMPAT_SOURCES_C` → `LANGUAGE C` (`sa/CMakeLists.txt:66-68,739-744`; `cs/CMakeLists.txt:66-68,566-572`). It is also listed in the CXX set through `COMPAT_SOURCES`; the later `LANGUAGE C` wins. |
| `build_preset_debug_gcc/csql_grammar.c` (bison from `src/parser/csql_grammar.y`) | same 3 | `${CSQL_GRAMMAR_OUTPUT}` → `LANGUAGE C` (same lines) |
| `build_preset_debug_gcc/csql_lexer.c` (flex from `src/parser/csql_lexer.l`) | same 3 | `${CSQL_LEXER_OUTPUT}` → `LANGUAGE C` |
| `src/cm_common/cm_broker_jni.c` | cmstat | `cm_common/CMakeLists.txt:33-36` `LANGUAGE C`, after `:29-32` set all of CMSTAT to CXX. The file holds JNI `Java_*` entry points. |
| `build_preset_debug_gcc/timezones/tzlib/timezones.c` (written by `gen_timezone`) | cubrid_timezones | default (no override). `timezones/CMakeLists.txt:29` sets CXX only on `generate_timezone.cpp`. |
| `src/executables/gencat.c` | gencat | default (no override). `porting.c` in the same target is CXX. |

No `.c` file is compiled as C in one target and as C++ in another. I checked this over all 259 `.c` files that are built in more than one target, and found 0 mixed cases.

Of the 338 tracked `src/**/*.c` files, 324 compile as C++ and 3 as C on Linux. The other 11 are not compiled on Linux: `rand.c`, `wintcp.c`, `broker_list.c`, `broker_wsa_init.c`, `dl_daemon.c`, `shard_admin_pub.c`, `cm_trigger_info_sa.c`, `daemon.c`, `util_front.c`, `malloc_2_8_3.c` (#included), and `query_rewrite_unused_function.c`. The CCI submodule adds 14 more `.c` files, all compiled as C++.

### a.2 Per target (compile-DB entries; target taken from the `CMakeFiles/<t>.dir` in `-o`)

| target | .c as C++ | .c as C | .cpp |
|---|---|---|---|
| cubrid (libcubrid.so, server) | 147 | 0 | 181 |
| cubridsa | 219 | 3 | 171 |
| cubridcs | 160 | 3 | 109 |
| cubridcs_mc (`-DMULTI_CONN_TO_A_SERVER`) | 160 | 3 | 109 |
| cascci (cubrid-cci submodule, `cubrid-cci/cci/CMakeLists.txt:40-43` sets LANGUAGE CXX) | 12 | 0 | 2 |
| cas_common_lib / cas_cgw_lib | 20 / 5 | 0 | 0 |
| cub_proxy / cub_broker / cub_gateway / cub_cas / cub_cas_cgw | 22 / 13 / 13 / 9 / 4 | 0 | 0 |
| cubrid_broker / cubrid_gateway / brokeradmin / broker_log_top / broker_monitor / broker_changer / gateway_monitor / broker_tester / broker_log_converter / broker_log_runner / cubrid_replay / cci_applier | 17/17/15/15/14/14/14/10/3/3/3/2 | 0 | 0 (cubrid_replay 1) |
| cmstat | 4 | 1 | 0 |
| cmdep | 4 | 0 | 0 |
| cub_master / cub_commdb / cub_admin / csql / cubrid-bin / cub_server / cub_jobsa / cub_sainfo / cubrid_rel | 4/3/4/4/2/1/1/1/1 | 0 | cub_master 1 |
| gencat | 1 (porting.c) | 1 (gencat.c) | 0 |
| cubrid_timezones | 0 | 1 | 0 |
| gen_timezone / loadjava / cub_pl | 0 | 0 | 1/1/2 |
| unittests_area / _bit / _lf / _snapshot | 1/1/3/1 | 0 | 2 each |

### a.3 Per source directory (unique files)

| dir | .c as C++ | .c as C | .cpp |
|---|---|---|---|
| src/base | 45 | 0 | 33 |
| src/broker | 67 | 0 | 0 |
| src/query | 38 | 0 | 40 |
| src/executables | 32 | 1 (gencat) | 5 |
| src/storage | 27 | 0 | 14 |
| src/transaction | 26 | 0 | 13 |
| src/object | 18 | 0 | 27 |
| src/parser | 18 | 0 | 4 |
| src/compat | 14 | 1 (dbtype_function) | 8 |
| src/optimizer (+rewriter) | 10 | 0 | 5 |
| src/cm_common | 8 | 1 (cm_broker_jni) | 0 |
| src/connection | 7 | 0 | 14 |
| src/communication | 4 | 0 | 8 |
| src/loaddb | 3 | 0 | 10 |
| src/session / sp / api / thread / heaplayers | 2/2/1/1/1 | 0 | 0/15/0/11/1 |
| src/method / monitor / xasl | 0 | 0 | 15/5/6 |
| cubrid-cci/{cci,base,tools} | 11/2/1 | 0 | 2 |
| generated (build dir) | 0 | 3 | 2 (load_grammar.cpp, load_lexer.cpp) |
| **total** | **338** | **6** | **238** |

### a.4 Platform branches (WIN32)

Every `.c` file that only Windows builds is put into a `LANGUAGE CXX` set in its own directory scope. Verified sites:
- `cs/CMakeLists.txt:490-493,524-563`: wintcp.c, rand.c and tz_compile.c are added to CONNECTION and BASE sources, and those are in the CXX set.
- `sa/CMakeLists.txt:660-661`.
- `cubrid/CMakeLists.txt:648-650,670-689`.
- `broker/CMakeLists.txt:43-52` and similar blocks at 99-110, 147-159, 205-212, 338-347, 430-438, 480-490, 516-529, 581-585, 618-626.
- `cm_common/CMakeLists.txt:26-32`.
- `util/CMakeLists.txt:107-112`. `gencat` gets `cubrid_getopt_long.c` at `:230`, which is CXX by the earlier directory-scoped property at `:110`.

With MSVC, the same `LANGUAGE C` files compile as C. The `make_tz`/`make_locale` makefiles explicitly use `/TC` (`timezones/tzlib_win_x64/makefile`, `locales/loclib_win_x64/makefile:14`).

Windows exports come from `.def` files that list undecorated names (`win/cubridcs/cubridcs.def`, 994 lines; it includes `db_date_to_string` at :105 and `db_elo_size` at :931). The C/C++ linkage gaps that appear on Linux (A-1) may therefore be hidden on Windows by the MSVC linker's undecorated-name matching. This is **Suspected**: I could not build on Windows.

### a.5 Flag sets (`CMakeLists.txt:236-251,636-647`)

`-fstack-protector-strong` (Debug and OptDebug) and `-Wmissing-prototypes` are in the **C** flags only. In the compile DB:

| | `-fstack-protector-strong` | `-Wmissing-prototypes` | `-std=c++17` |
|---|---|---|---|
| g++ entries (1533) | 0 | 0 | 1533 |
| gcc entries (12) | 12 | 12 | 0 |

See A-9.

---

## (b) Findings

Severity is my estimate. **V** = Verified (I read the code or ran a check). **S** = Suspected.

### A-1: High, V. The installed public C API headers `db_date.h` and `db_elo.h` have no `extern "C"`, so 64 public functions cannot be called from a C client on Linux

- Evidence:
  - `cubrid/CMakeLists.txt:838-852` installs `dbi_compat.h` (renamed to `dbi.h`), `db_date.h`, `db_elo.h`, and others into `${CUBRID_INCLUDEDIR}`.
  - `src/compat/dbi_compat.h:46-47` includes `db_date.h` and `db_elo.h` **before** its own `extern "C"` block opens at `:50-51`.
  - `src/compat/db_date.h` (56 `extern` declarations, for example `:35 extern int db_date_to_string (char *buf, int bufsize, DB_DATE * date);`) and `src/compat/db_elo.h` (9 declarations) contain no `__cplusplus` or `extern "C"` at all.
  - The library is C++, so the symbols are mangled. `nm -D libcubridcs.so` gives `_Z17db_date_to_stringPciPj` and `_Z11db_elo_sizeP6db_elo`.
  - I checked every function declared in the installed headers (759 names, taken with `gcc -aux-info`) against the unmangled dynamic exports of cubridcs, cubridsa, cascci and cmstat:
    - 64 are exported **only mangled**: 55 in db_date.h and 9 in db_elo.h.
    - 5 are declared but not exported at all (stale declarations): `db_auth_login`, `db_auth_logout`, `db_set_argument_domain`, `db_col_coerce`, `is_leap_year`.
- Link test (`evidence/A/linktest.c`, `-o /dev/null`):
  - Compiled as C: `undefined reference to 'db_date_to_string'` and `undefined reference to 'db_elo_size'`. `db_make_int` and `db_get_int` resolve, because `dbtype_function.h:235` has `extern "C"`.
  - The same file compiled as C++ links cleanly.
- History: `29ee98f611` (2018-10-23, CBRD-21949 "Remove dbi_compat duplicates") deleted these prototypes from inside `dbi_compat.h`'s `extern "C"` region and replaced them with `#include "db_date.h"` and `#include "db_elo.h"`. Example from the diff: `-  extern int db_date_to_string (...)`, `+#include "db_date.h"`.
- Why it is a C-vs-C++ problem: the library is built as C++ but ships a "C" API. Any header without `extern "C"` silently changes the ABI to C++ mangling. There is no C-client build in CI to catch this.
- Fix:
  - Wrap `db_date.h` and `db_elo.h` (and audit every installed header) in `#ifdef __cplusplus extern "C" { #endif`.
  - Add a ctest that compiles and links a C99 program against the *installed* headers and `libcubridcs`.
  - Remove the 5 stale declarations.

### A-2: Medium, V. The same API body is compiled twice, once as C (exported) and once as C++ (static inline), and `#if __cplusplus` makes the two copies behave differently

- Evidence:
  - `src/compat/dbtype_function.c:22-42` is compiled as **C**. It does `#include "dbtype_function.h"`, which defines the guard `_NO_INLINE_DBTYPE_FUNCTION_` (`dbtype_function.h:23-24`), and then `#include "dbtype_function.i"`. The result is that the `.i` bodies are emitted as exported functions: 82 defined symbols, for example `T db_get_numeric_precision_and_scale` and `T db_make_numeric` in `cubridcs.dir/.../dbtype_function.c.o`.
  - Every C++ TU that includes `dbtype.h` (`dbtype.h:213 #include "dbtype_function.i"`) gets the **static inline** copy instead. `porting_inline.hpp`: `STATIC_INLINE` = `static inline`.
  - The `.i` contains C++-only code:
    - `dbtype_function.i:1060-1080`, in `db_get_numeric_precision_and_scale`: `#if defined (__cplusplus) ... if (value_digits == 0) { assert (false); value_digits = numeric_get_precision_digits (...); value_digits = (value_digits > 0) ? value_digits : 1; }`. The in-code comment says: *"The C build of this file cannot call the counter, which is C++"*.
    - `dbtype_function.i:1686-1694`, in `db_make_numeric`: a debug-only consistency assert, C++ only.
  - The C build cannot call `numeric_get_precision_digits` because `numeric_opfunc.h:242` declares it without `extern "C"`. It is exported only as `_Z28numeric_get_precision_digitsPh`.
  - In release (`NDEBUG`), the C++ inline copy repairs `value_digits == 0`, but the exported C copy returns `*digits = 0`.
  - The divergence was introduced by `6f5ac7a9f9` (2026-11-26, CBRD-28289).
- Both copies run in the same process. The 4 C++ objects listed below (each built in both cubridcs and cubridsa) call the out-of-line C copies because they include `dbtype_function.h` without `dbtype.h` (`nm -u`):
  - `authenticate_cache.cpp` → `db_make_object`
  - `schema_class_truncator.cpp` → `db_get_bigint`
  - `schema_system_catalog_install.cpp` → `db_get_string db_make_double db_make_int db_make_varchar`
  - `trigger_description.cpp` → `db_get_string db_value_is_null db_value_type`

  Which implementation runs therefore depends on include order.
- Why it is a C-vs-C++ problem: one source is compiled under two languages, with an ODR-like divergence. External C API users get a different `db_get_numeric_precision_and_scale` than the engine uses.
- Fix (preferred): compile `dbtype_function.c` as C++. `dbtype_function.h:235-390` already gives all these names C linkage, so the exported symbols stay unmangled. Then remove the `#if __cplusplus` forks from the `.i`.
- Fix (alternative): give `numeric_get_precision_digits` `extern "C"` linkage so both copies can share the same logic.

### A-3: Medium, V. `inline` means different things in C99 and C++: true-C TUs depend on weak COMDAT copies emitted by C++ TUs

- Evidence:
  - `src/base/chartype.h:34-37,59-115`: `extern "C" { ... inline int char_isspace (int c) {...} ... }`. There are 14 plain (non-static) `inline` definitions in a header that `csql_grammar.c` and `csql_lexer.c` (C) include.
  - Under C99/C11 rules, a plain `inline` definition is *not* an external definition, so a call that is not inlined references an external symbol that no C TU provides.
  - Debug flags contain `-fno-inline` (`CMakeLists.txt:239`). As a result:
    - `nm csql_grammar.c.o` → `U char_isspace`, and `csql_lexer.c.o` → `U char_isspace`.
    - Recompiling to stdout gives 6 calls in csql_grammar.c and 1 in csql_lexer.c at `-O0`, and 0 at `-O2 -DNDEBUG` without `-fno-inline`.
  - The symbol is satisfied only because 23 C++ objects in cubridsa (for example `method_query_util.cpp.o`, `object_domain.c.o`, `object_print.c.o`, `schema_manager.c.o`) happen to emit `W char_isspace` (C++ inline creates a weak COMDAT copy). `nm -D libcubridsa.so` → `W char_isspace`.
- Why it is a C-vs-C++ problem: the build works only because of C++ inline semantics in *other* TUs. A C-only library or executable that uses `chartype.h` (or a refactor that removes the last non-inlined C++ caller) would fail to link at `-O0`. For a shared library, the failure would show up at load time (see A-5).
- Fix: use `STATIC_INLINE` (`porting_inline.hpp`) for header-defined helpers that C TUs can see, or add `extern inline` declarations in `chartype.c` to provide the C99 external definition.

### A-4: Medium, V. Generated timezone and locale libraries must stay C: file-scope `const` has internal linkage in C++

- Evidence:
  - `src/base/tz_compile.c:4240-4258` emits `const int tz_country_count = %d;`, `const TZ_COUNTRY tz_countries[] = {`, `const int timezone_count`, and so on (with `SHLIB_EXPORT_PREFIX` = `""` on Linux, `tz_support.h:53,57`).
  - The loader looks the symbols up by name: `tz_support.c:315 TZLIB_GET_VAL (tzd->country_count, "tz_country_count", int, lib_handle)`, which is a dlsym (`tz_support.c:183,197-202`).
  - Compiling the generated `timezones.c` to assembly on stdout:
    - `gcc -x c`: 16 `.globl` symbols, including `tz_country_count` and `tz_countries`.
    - `g++ -x c++`: hard errors (`invalid conversion from 'int' to 'TZ_TIME_TYPE'`, 9913 instances under `-fpermissive`).
    - `g++ -x c++ -fpermissive`: only **1** `.globl` (`tz_timezone_names`, a non-const array of pointers). The others get internal linkage.
  - Locale libraries are generated the same way: `locale_support.c:264,272` emits `"const char " valname "_%s[] = "`.
  - The end-user rebuild scripts call `gcc` or `cl /TC` (`timezones/tzlib/build_tz.sh` lines 21-33, `locales/loclib/build_locale.sh:42-46`, `locales/loclib_win_x64/makefile:14`).
- Why it is a C-vs-C++ problem: C++ gives namespace-scope `const` objects internal linkage, so dlsym would fail at runtime. A blanket "compile everything as C++" change (for example removing the default language or setting `LANGUAGE CXX` on the tzlib) would break timezone and locale loading. This constraint is not documented.
- Fix: emit `extern const ...` in both generators, which is valid in both languages, and add a comment in `timezones/CMakeLists.txt` explaining why the file is C.

### A-5: Medium, V. Some cross-library linkage works only because both sides happen to be C++; shared libraries allow undefined symbols, so a mismatch would show up at load time

- Evidence (cci_xa):
  - `cubrid-cci/src/cci/cci_xa.h:75-77` declares `cci_xa_prepare`, `cci_xa_recover` and `cci_xa_end_tran` with **no** `extern "C"`, while `cas_cci.h:814-983` wraps the rest of the CCI API in `extern "C"`.
  - `libcascci.so` therefore exports `cci_xa_prepare(int, xid_t*, T_CCI_ERROR*)` mangled. There are 6 mangled `cci_*` exports in total, alongside 137 unmangled `cci_*`.
  - The server consumes them mangled: `src/query/dblink_2pc.c:33 #include <cci_xa.h>`, `:135 cci_xa_prepare(...)`, `:379 cci_xa_end_tran(...)`. `nm -D --undefined-only cubrid/libcubrid.so` and `sa/libcubridsa.so` list `cci_xa_prepare(int, xid_t*, T_CCI_ERROR*)` and `cci_xa_end_tran(int, xid_t*, char, T_CCI_ERROR*)`. These resolve only at runtime through `NEEDED libcascci.so.11.2`.
  - The mangled name encodes the struct tag `xid_t`, which is defined twice: `src/base/xa_xid.h:37-43` and `cubrid-cci/src/cci/cci_xa.h`. They are identical today.
- Evidence (cmstat): `libcmstat.so` has 15 mangled undefined references (`uc_br_info(t_br_info**, char*)`, `util_log_write_errid(int, ...)`, and others) that are resolved by `libbrokeradmin.so`.
- No `-Wl,--no-undefined` or `-z defs` appears anywhere: `grep` over all CMake files found nothing, and `build.ninja` has 0 matches. A linkage mismatch in a shared library is reported only at `dlopen` time or on first call.
- Why it is a C-vs-C++ problem: if the CCI client library (a C API) were ever built as C, or a C++ consumer changed, dblink 2PC would fail at runtime with "undefined symbol", not at link time.
- Fix:
  - Add `extern "C"` to `cci_xa.h` (submodule PR) and install it, or keep it private.
  - Link shared libraries with `-Wl,--no-undefined`, adding explicit link dependencies where needed.
  - Use a single shared XID definition.

### A-6: Medium, V. Utility functions are looked up by name with dlsym, and this works only because of the `extern "C"` block in `utility.h`

- Evidence:
  - `src/executables/util_admin.c:1047-1066` lists utility function names as strings, for example `{CREATEDB, SA_ONLY, 2, UTIL_OPTION_CREATEDB, "createdb", ...}`.
  - `util_admin.c:1220` and `util_support.c:121` resolve them with `dlsym (library_handle, symbol_name)` against libcubridsa or libcubridcs, which are compiled as C++.
  - The lookup works only because `src/executables/utility.h:1948-2069` wraps the declarations in `extern "C"`.
  - Of the 44 names in the map, 42 are exported unmangled. The other 2 (`estimatedb_data` and the misspelled `"edtimatedb_index"`, `util_admin.c:1065-1066`) are compiled out under `ENABLE_UNUSED_FUNCTION`. That is not a linkage bug.
- Other dlsym-by-name sites that depend on C linkage: `dynamic_load.c:1674`, `schema_manager.c:1483` (method libraries), `shard_metadata.c:930-933`, `language_support.c:7342`, `tz_support.c:183`.
- Why it is a C-vs-C++ problem: if a new utility is defined in a `.c` file (compiled as C++) without being declared inside that `extern "C"` block, nothing fails at link time and the utility fails at runtime with "symbol not found".
- Fix: add a ctest that dlsyms every `ua_Utility_Map` entry from the built libraries, or replace name lookup with a table of function pointers.

### A-7: Low-Medium, V. The public header gives C clients `bool` = `char` while the library uses C++ `bool`

- Evidence:
  - `src/compat/dbi_compat.h:30-32`: `#ifndef __cplusplus` / `#define bool char`.
  - `src/compat/dbtype_def.h:38-42`: `typedef bool need_clear_type;` (C++) versus `typedef char need_clear_type;` (C). It is used in `DB_VALUE` (`:1176`).
  - `dbtype_def.h:54-60`: `class JSON_DOC;` versus `typedef void JSON_DOC;`.
  - Internal C TUs instead get `_Bool` from `<stdbool.h>` (`include/system.h:84`, `config.h: HAVE_STDBOOL_H 1`).
- Checks:
  - Layout probe (`evidence/A/layout_probe.c`): sizeof and alignof of 31 public types plus 3 offsets, C view versus C++ view, gives **identical** results (67 values). So there is no size or layout break.
  - Value-domain ABI mismatch: in the C view, 20+ public functions take or return `char` where the library has `bool`. Examples: `db_value_is_null`, `db_set_keep_session (const char)`, `db_make_numeric (..., const char, const int, const char)`. `need_clear` is a `char` field in C. The x86-64 SysV ABI requires `bool` to be 0 or 1. A C client that stores or passes 2 hands the library a value it may not handle correctly (**S** for actual misbehavior).
  - `#include <stdbool.h>` followed by `#include "dbi.h"` gives `warning: "bool" redefined`. The C client's own `bool` silently becomes `char` for the rest of that TU, including in C23 mode with GCC 16, where it shadows the keyword without a diagnostic.
  - `dbi.h:638` `db_query_is_plan_dump_opened ()` is an old-style declaration with no prototype in C, but means `(void)` in C++.
- Fix: in C mode, `#include <stdbool.h>` instead of `#define bool char`, and use `bool` for `need_clear_type` in both languages.

### A-8: Low, V. Headers that true-C TUs see add C++-only members, and many `.c` files silently depend on them; the `.c` extension does not mean "C"

- Evidence:
  - `src/parser/parse_tree.h:4524-4546`: `struct pt_coll_infer` gets a C++-only constructor (`coll_id (-1), codeset (INTL_CODESET_NONE), coerc_level (PT_COLLATION_NOT_APPLICABLE), can_force_cs (true)`).
  - The struct is visible to `csql_grammar.c` (C). Local `PT_COLL_INFER x;` declarations that rely on that constructor are in `.c` files: `type_checking.c:19375,22619,22960,24023,24628,24688`, `semantic_check.c:71`, `query_rewrite_term.c:2066,4963`. Compiled as C, these would be silently uninitialized.
  - Other C++-only additions inside headers that C TUs include:
    - `query_list.h:649-731`: a struct with a constructor and `std::atomic` members, and class `sector_page_iterator`. They are only referenced through C++-only headers (`list_file.h:134`), so the C-visible layout is unaffected.
    - `oid.h:128-149`: `std::hash<OID>` and `operator==`.
    - `work_space.h:688-712`: class `ws_repl`.
    - `error_manager.h:372+`: namespace `cuberr`.
    - `dbtype.h:215+`: `pr_share_value`.
    - `numeric_opfunc.h:213-260,414-548`: templates and constexpr.
    - `porting.h:330-345`: `strncpy_bufsize` with a `static_assert` in C++ only.
    - `thread_compat.hpp:30-56`: `THREAD_ENTRY` is `cubthread::entry` in C++ but `void` in C, and `thread_id_t` is `std::thread::id` in C++ but `unsigned long` in C. Only pointers cross the boundary: a grep of the 69 C-seen headers found no by-value use.
- Internal layout probe (`evidence/A/layout_internal.c`), using the real cubridsa flags, C versus C++, for 28 types plus 2 offsets (`PT_NODE` 528, `PARSER_CONTEXT` 2680, `TP_DOMAIN` 104, `SM_CLASS` 344, `QFILE_LIST_ID` 184, `LANG_LOCALE_DATA` 704, and others): **identical**. No layout ODR break was found.
- Scale: 213 of the 338 tracked `src/**/*.c` files use C++-only constructs:

  | Construct | `.c` files using it |
  |---|---|
  | `std::` | 71 |
  | `template<` | 15 |
  | `namespace` | 10 |
  | `#include` of a `.hpp` | 210 |
  | C++ casts | 10 |
  | `new` / `delete` | 25 |

  Of 340 `src/**/*.h` files (excluding heaplayers), 60 contain `class`, `template`, `namespace` or `std::`, 27 include C++ standard headers, and 8 use default arguments (for example `schema_manager.h:117`). Only 67 have a `__cplusplus` guard and 57 have `extern "C"`.
- Fix: treat `.c` files as C++ (see the roadmap below). Keep the small set of headers that the 6 true-C TUs reach (69 headers, listed in `evidence/A/c_seen_headers.txt`) free of semantics-changing C++ additions. Use explicit initializers instead of constructors in structs that C can see.

### A-9: Low, V. The C-only flags never reach the 947 `.c` files compiled as C++

- Evidence:
  - `CMakeLists.txt:239` (`CMAKE_C_DEBUG_FLAGS`) and `:249` (OptDebug) contain `-fstack-protector-strong`. `CMAKE_CXX_DEBUG_FLAGS` (`:241`) and OptDebug (`:251`) do not.
  - `-Wmissing-prototypes` is C-only (`:643,646`).
  - Compile DB: 0 of 1533 g++ entries have either flag; 12 of 12 gcc entries have both.
  - The C++ equivalent, `-Wmissing-declarations`, is not enabled. A sample of 8 TUs gave 11 hits: `log_manager.c:10953,10984,11357,11376,11401,11418,11443,15988`, `btree.c:1848`, `object_primitive.c:11125`. These are external-linkage functions without declarations, which pollute the symbol namespace.
- Why it is a C-vs-C++ problem: the flag policy was written for C, but almost nothing compiles as C anymore.
- Fix: move `-fstack-protector-strong` into the common flags, and add `-Wmissing-declarations` to the CXX flags.

### A-10: Low, V. Thread-local variables are shared between `_Thread_local` (C) and `thread_local` (C++) in `cubridcs_mc`

- Evidence:
  - `src/compat/db_multi_threads_connections.h:32-44`: `THREAD_LOCAL` is `thread_local` (C++) or `_Thread_local` (C11).
  - `:65-71`: `CUB_THREAD_LOCAL` is set to `THREAD_LOCAL` under `CS_MODE && MULTI_CONN_TO_A_SERVER`.
  - In cubridcs_mc, the three true-C objects (`dbtype_function.c.o`, `csql_grammar.c.o`, `csql_lexer.c.o`) access `sysprm_Sub_client_session_params` directly (`R_X86_64_TLSGD`). The variable is declared at `system_parameter.h:805-807` and defined at `system_parameter.c:6062 ... = NULL`.
  - `libcubridcs_mc.so` has 29 weak-undefined `TLS init function for ...` (`_ZTH`) references on the C++ side.
  - Today every `CUB_THREAD_LOCAL` variable that C can reach is constant-initialized, so this works. However, `locator_cl.h:170` `extern CUB_THREAD_LOCAL class locator_repl __gv_locator_repl;` shows that class-type TLS is used. If such a variable became reachable from a C TU, the C code would bypass C++ dynamic initialization.
- Fix: keep any TLS variable that C can see trivially initialized, and say so in a comment next to `CUB_THREAD_LOCAL`.

### A-11: Low, V. Duplicate `porting.c` in CCI and the engine: identical strong symbols in two DSOs with different code

- Evidence:
  - `libcascci.so` builds `cubrid-cci/src/base/porting.c` (2680 lines). `libcubridcs.so` builds `src/base/porting.c` (2578 lines).
  - Their exported strong symbols overlap in 22 names. 21 of them are mangled, for example `stristr(char const*, char const*)`, `getuserid(char*, int)`, `os_set_signal_handler(int, void (*)(int))` and `msleep(long)`; `parse_int` is `extern "C"`.
  - Most bodies are identical, but `stristr` differs: `cubrid-cci/src/base/porting.c:1242` uses `if ((c = *find++) != '0')`, which compares against the digit `'0'` instead of NUL and looks like a bug, while the engine version at `src/base/porting.c:1244` uses `toupper(*find)) != '\0'`.
  - `broker/CMakeLists.txt:494,534,590` link `broker_log_runner`, `broker_tester` and `cubrid_replay` against both `cubridcs` and `cascci`. Which copy runs depends on the order the libraries are loaded.
  - `libcascci.so` exports 7738 mangled C++ symbols (out of 17371 dynamic symbols, including `std::` instantiations), and there is no visibility control.
- This is mostly independent of the C/C++ question, but it is an ODR violation by C++ rules.
- Fix: build libcascci with `-fvisibility=hidden` or a version script, exporting only the `cas_cci.h` API, and remove the duplicate `porting.c`.

### A-12: Info, V. Why each of the 6 true-C TUs is C (constraints a C→C++ migration must keep or replace)

| TU | Reason it is C | Evidence |
|---|---|---|
| `cm_broker_jni.c` | JNI needs unmangled `Java_*` names. | `cm_broker_jni.c:98-101,261` |
| `timezones.c` (+ locale libs) | const external linkage and dlsym, see A-4. It is also not valid C++. | above |
| `dbtype_function.c` | Emits the unmangled out-of-line `db_get_*`/`db_make_*` API. The C++ TUs use the inline copies. | A-2; `ee0cb3b5b4` (2018-02-19, CBRD-20588) introduced `COMPAT_SOURCES_C` |
| `csql_grammar.c`, `csql_lexer.c` | Bison and flex output for C. Of their 158 and 40 undefined symbols, every one that is not from libc resolves to an unmangled export through `extern "C"` in `parser.h`, `csql_grammar_scan.h:31-84`, `parse_tree.h`, `memory_alloc.h:241-284`, `language_support.h:296`, `system_parameter.h`, `db_function.hpp:79-88`, and others. In the other direction, C++ users of grammar globals re-declare them in local `extern "C"` blocks (`parse_tree_cl.c:503-507`, `name_resolution.c:64-68`). Global *variables* are not mangled, so a type mismatch between a C definition and a C++ declaration would not be caught at link time. I checked the 19 shared globals by hand, and they agree today. | `evidence/A/undef_*.txt`, `def_*.txt` |
| `gencat.c` | Uses no project symbols on Linux. Its undefined references are libc only. | `nm -u gencat.c.o` |

When the 6 C TUs were compiled with `-fsyntax-only -Wall -Wextra`, they produced 0 warnings.

### A-13: Info, V. `extern "C"` usage across the tree

- 57 `src/**/*.h` files have `extern "C"`. Almost all of the definitions behind them are in C++-compiled `.c` files. In those files `extern "C"` is not needed for the C++ side; it exists only to (a) let the 3 parser/compat C TUs link, (b) make dlsym-by-name work (A-6), or (c) keep the public API unmangled (A-1).
- 3 `.c` files contain ad-hoc `extern "C"` blocks: `heaplayers/malloc_2_8_3.c:678`, `parser/name_resolution.c:64`, `parser/parse_tree_cl.c:503`. Also 4 `.cpp` and 8 `.hpp` files.
- `porting.h` wraps only `parse_int` (`:1056-1063`). Every other `porting.c` function is C++-linked, so no C TU can call it. That is safe today (no C TU does), but it is a trap.
- The CCI public header `cas_cci.h` compiles as C99 with no diagnostics, and all 113 declared `cci_*` functions are exported unmangled. The exceptions are the XA functions in `cci_xa.h` (A-5) and `cci_log_add`, `cci_url_match` and `cci_conn_set_properties`, which are internal and mangled.

### A-14: cross-reference only (exceptions/RAII team)

`parse_tree.c:268,379` and `parse_tree_cl.c:574,588` call `longjmp (parser->jmp_env)`. The matching `setjmp` is armed by `PT_SET_JMP_ENV` (`parse_tree.h:92-107`) in C++ TUs (`compile.c`, `view_transform.c`, `method_transform.c`, `parse_tree_cl.c`; 8 uses). That is UB if any skipped frame has non-trivial destructors.

---

## Roadmap context (git history)

- Start: `4feb3eb3a6` (2017-08-01, CBRD-21142, "Compile CUBRID code using C++ compiler (#719)") touched 317 files and added `c_to_cpp.sh`, a bulk `git mv *.c → *.cpp` helper. There has been no change to `c_to_cpp.sh` since, and it was never applied in bulk.
- Since then, 10 `.c` files have become `.cpp` at the same path (9 detected by git rename detection):

  | Date | Commit | Files |
  |---|---|---|
  | 2018-04-25 | c26695c0cf | `base/perf` |
  | 2023-03-16 | 353e85d178 | `executables/loadjava` |
  | 2024-12-12 | 1ea4a86e0a | `sp/jsp_cl` (and `jsp_sr.c` became `pl_sr_jvm.cpp`) |
  | 2025-08-08 | 31bb216ae7 | `storage/double_write_buffer` |
  | 2026-02-27 | 4d078e6e47 | `communication/network_interface_sr`, `connection/connection_support` |
  | 2026-03-23 | 8a3ff8901b | `connection/{client_support,connection_cl,connection_less,connection_list_cl}` |

  Also `3b1c362225` (2018-09-21) turned `executables/loader.c` into `loaddb/load_sa_loader.cpp`.
- Renames happen only opportunistically, inside refactors. Meanwhile, 32 `.c` files that still exist were added after 2025-01-01 (for example `optimizer/rewriter/query_rewrite_*.c`, `query/expr_compile.c`, `query/parallel/px_sort.c`, `storage/btree_sort.c`), against 237 new `.cpp`/`.hpp` files. New C++ code is still being written in `.c` files.
- `CMakeLists.txt:649-651` (added in `16eb8474d7`, CBRD-26726) states the policy: *"CUBRID compiles its .c sources as C++ on purpose, so the C variable length arrays in them are a deliberate use of a compiler extension."*

---

## (c) Commands run (all read-only; outputs went to stdout, /dev/null, or `~/.local/state/c-as-cpp-survey/evidence/A/`)

```bash
cd /home/vimkim/gh/cb/develop
# matrix
python3 (json over build_preset_debug_gcc/compile_commands.json: count by ext x compiler, by CMakeFiles/<target>.dir, by src dir, mixed-language check)
grep -oE "Building (C|CXX) object [^ ]+" build_preset_debug_gcc/build.log | awk '{print $2}' | sort | uniq -c
grep -rn "LANGUAGE" --include=CMakeLists.txt --include=*.cmake .
sed -n ... cs/CMakeLists.txt sa/CMakeLists.txt cubrid/CMakeLists.txt cm_common/CMakeLists.txt timezones/CMakeLists.txt broker/CMakeLists.txt util/CMakeLists.txt CMakeLists.txt
awk WIN32-branch scan over git ls-files '*CMakeLists.txt'
comm -23 <(git ls-files 'src/*.c'|sort) compiled_files.txt          # not built on Linux
# true-C TU header closure (compile-DB command, -o/-MD/-MF/-MT/-c stripped)
/usr/bin/gcc <flags> -M -MG <tu> > evidence/A/deps_<tu>.txt          # dependency list only
/usr/bin/gcc <flags> -fsyntax-only -Wall -Wextra <tu>
/usr/bin/gcc <flags> -E -dM <tu> | grep static_assert
grep -cE '#\s*(if|ifdef|ifndef|elif).*__cplusplus' <69 C-seen headers>
# symbols
nm -u / nm --defined-only on build_preset_debug_gcc/{sa,cs}/CMakeFiles/*/__/{csql_grammar,csql_lexer,src/compat/dbtype_function}.c.o, gencat.c.o
nm -D --defined-only build_preset_debug_gcc/{sa/libcubridsa.so,cs/libcubridcs.so,cubrid-cci/cci/libcascci.so,cm_common/libcmstat.so,timezones/libcubrid_timezones.so}
nm -D --undefined-only <each .so> | grep '^_Z' | c++filt
readelf -d <so> | grep NEEDED ; readelf -rW cubridcs_mc.dir/... .o | grep TLS
for o in sa/cs/cubrid objects: nm | grep ' [WT] char_isspace$'
# layout and linkage probes (scratch copies of installed headers in evidence/A/inc)
gcc -x c / g++ -x c++ -S -o - layout_probe.c | awk (.long values); diff
gcc/g++ with cubridsa flags -S -o - layout_internal.c; diff
gcc -x c -aux-info pubapi.aux pubapi.c ; comm against unmangled exports
gcc -x c  linktest.c -Lbuild_preset_debug_gcc/cs -lcubridcs -o /dev/null   # fails: db_date_to_string, db_elo_size
g++ -x c++ linktest.c ... -o /dev/null                                       # links
gcc -x c / g++ -x c++ [-fpermissive -w] -S -o - build_preset_debug_gcc/timezones/tzlib/timezones.c | grep -c .globl
<csql_grammar/lexer gcc cmd without -fno-inline> -S -o - -O0 | -O2 -DNDEBUG | grep -c 'call char_'
printf '#include <stdbool.h>\n#include "dbi.h"...' | gcc -fsyntax-only ; gcc-16 -std=c23
<8 sampled TUs' g++ cmd> -fsyntax-only -Wmissing-declarations
# history
git log --diff-filter=R --name-status -M --format='COMMIT %h %ad %s'      # .c -> .cpp renames
git log --diff-filter=D --name-only -- 'src/*.c' ∩ git ls-files 'src/*.cpp'
git log --since=2025-01-01 --diff-filter=A --name-only -- 'src/*.c' / 'src/*.cpp' 'src/*.hpp'
git log -S"COMPAT_SOURCES_C" ; git log -S'The C build of this file cannot call' ; git show 29ee98f611 -- src/compat/dbi_compat.h
```

Scratch artifacts referenced above, all in `evidence/A/`:
- `deps_*.txt`, `c_seen_headers.txt`, `c_seen_headers_cplusplus.txt`
- `undef_*.txt`, `def_*.txt`, `sa_dyn_defs.txt`, `cs_dyn_defs.txt`, `cci_dyn.txt`
- `layout_c.txt`, `layout_cxx.txt`, `layint_c.txt`, `layint_cxx.txt`
- `pubapi_missing_detail2.txt`, `linktest.c`, `outofline_callers.txt`
- `renames_c_to_cpp.txt`, `c_became_cpp_dated.txt`, `new_c_since_2025.txt`, `cci_cs_overlap.txt`
