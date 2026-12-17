# H1: ODR violations from headers compiled differently across TUs (CBRD-29099 follow-up)

- Repository: `/home/vimkim/gh/cb/develop`, HEAD `ee957d8b6339` (develop). Read-only: nothing under the repository was written, configured or built.
- `cubrid-cci` submodule: checked out at `ef5470ff` (the superproject records `979c91f3`, `git status` shows ` M cubrid-cci`). The CCI-side findings use the checked-out tree. The constructs they rely on (`DBDEF_HEADER_` switch, `CCI_U_TYPE_NCHAR = 3`, `cci_get_result_info`) are also in `979c91f3:src/cci/cas_cci.h` (lines 523, 344, 849).
- Toolchain: GCC 11.5.0 (Red Hat 11.5.0-5), linker = linuxbrew binutils 2.47 `ld`.
- Artifacts: `/home/vimkim/.local/state/c-as-cpp-survey/headers/H1/` (`scripts/`, `logs/`, `comdat/`, `sweep/`, `exp/`). The LTO objects (`obj/`, about 408 MB) were deleted after the analysis (see the end of this report).

## Summary

| ID | Severity | Status | What |
|---|---|---|---|
| H1-1 | Low | Verified | `DB_VALUE` is a different type in C TUs and C++ TUs: `need_clear_type` is `char` in C and `bool` in C++ (`src/compat/dbtype_def.h:37-42`). The 3 true-C TUs of cubridsa/cubridcs/cubridcs_mc (`dbtype_function.c`, generated `csql_grammar.c`, `csql_lexer.c`) and the C++ TUs disagree. LTO reports this as a type mismatch on `this_parser` and `parent_parser`. |
| H1-2 | Low | Verified | `struct find_id_info` has two different definitions: `src/parser/cnf.c:46` and `src/parser/view_transform.c:81`. Both are file-local C structs. In C++ they get one external-linkage name. |
| H1-3 | Low (test only) | Verified type; runtime Suspected | `unittests_lf` builds its own `lock_free.c` with `-DUNITTEST_LF`, which gives `struct lf_tran_entry` 2 more fields (`src/base/lock_free.h:147-150`). It also links `libcubrid`, which has the other layout. Both export the same 12 `LF_TRAN_SYSTEM` data symbols. |
| H1-4 | Low | Verified | `T_CCI_CUBRID_STMT` is `int` in the engine TUs that `#define DBDEF_HEADER_` before `cas_cci.h` (`dblink_scan.c:42`, `dblink_2pc.c:29`, `name_resolution.c:58`). It is an `enum` in libcascci. As a result, `cci_get_result_info` has an ODR violation in every process that loads an engine library (41 of 42 link units). |
| H1-5 | Low | Verified | The engine `src/broker/broker_cas_cci.h` and CCI `cas_cci.h` define `T_CCI_U_TYPE` with different enumerator names but the same values (`CCI_U_TYPE_NCHAR_DEPRECATED` vs `CCI_U_TYPE_NCHAR`). This is seen in the `cub_cas` process. |
| H1-6 | Info (latent) | Verified latent; Suspected reachability = none | If libcubridsa and libcubridcs are ever loaded into one process, there are 21 conflicting types (`xasl_node`, `access_spec_node`, `heap_cache_attrinfo`, ...) and 37 conflicting functions or variables. No production path loads both (see the analysis). |
| H1-7 | Low | Suspected | The installed public header `dbi.h` (= `src/compat/dbi_compat.h`) has `#define bool char` for C clients (`dbi_compat.h:30-32`). The library is compiled as C++ with a 1-byte `bool` whose only valid values are 0 and 1. |
| H1-8 | Info (latent) | Verified latent | If `csql_lexer.c` is moved to C++, cubridsa gets two different global `struct yy_buffer_state` types: `FILE *` (C flex) and `std::streambuf *` (C++ flex in `load_lexer.cpp`). |
| A-11 | Low | Confirmed (not re-investigated) | 22 identical strong symbols from the two `porting.c` copies are exported by `libcascci.so` and by each of `libcubrid.so`, `libcubridsa.so` and `libcubridcs.so`. |

Bottom line: no ODR violation with a real layout or behavior difference was found inside one production process. LTO `-Wodr` reports 0 warnings for libcubrid and libcascci, and 3 for each client library (cubridsa, cubridcs, cubridcs_mc). All 3 are nominal: either the layout is identical (H1-1) or nothing visible from outside the TU is shared (H1-2). The inline-function body check finds no semantic differences in COMDAT bodies in any of the 42 real link units. The violations that do exist are C++-only artifacts with low present risk. Fixing them is cheap. The two latent items (H1-6, H1-8) are the ones to guard while the C-to-C++ migration continues.

## Method

### 1. LTO `-Wodr` / `-Wlto-type-mismatch` (decisive check)

`scripts/compile_lto.py <targets...>` reads `build_preset_debug_gcc/compile_commands.json`. It selects the entries whose `-o` path has `CMakeFiles/<target>.dir/` and changes each command as follows:
- `-o <obj>` is replaced by `H1/obj/<target>/<flattened path>.o`
- `-MD/-MMD/-MF/-MT/-MQ` are dropped
- every `-O*` and `-g*` flag and `-fno-inline` is removed, and `-O0 -g0 -flto -fno-fat-lto-objects` is appended

The command then runs in the entry's `directory` with `CCACHE_DISABLE=1` and 32 threads. True-C entries (`/usr/bin/gcc -x c`) are compiled the same way, so they take part in the C-vs-C++ checks.

- The five library targets come to 1279 TUs (cubrid 328, cubridsa 393, cubridcs 272, cubridcs_mc 272, cascci 14). 0 compile failures (`logs/compile_cubrid_cubridsa_cubridcs_cubridcs_mc_cascci.log`).
- The 38 executable and helper targets (`logs/compile_batch38.log`) come to 264 TUs. 0 failures.

ODR/type-merge link for each library (`scripts/link_odr.sh`):

```
cd H1/obj/<t> && g++ -flto=8 -O0 -Wodr -Wlto-type-mismatch -fno-fat-lto-objects -shared -fPIC \
   -o H1/logs/<t>.so.tmp ./*.o -Wl,--unresolved-symbols=ignore-all     # output deleted afterwards
```

Link of each process (unit) (`scripts/link_unit.sh`, list in `scripts/units.txt`): the objects of every component that coexists in one process, from `target_link_libraries`. Examples: `cub_cas + cas_common_lib + cubridcs + cascci`, `cub_server + cubrid + cascci`, `csql + cubridsa|cubridcs + cascci`. Each library unit also includes the dlopen'ed `cubrid_timezones`. The same flags are used plus `-Wl,--allow-multiple-definition`, so the known duplicate strong symbols (A-11) do not stop the WPA stage. There are 42 real units plus 1 hypothetical unit (`X_proc_sa_plus_cs`, for H1-6).

Notes on the commands:
- `-shared -o <file> ... --unresolved-symbols=ignore-all` works with GCC 11.5 and binutils 2.47.
- 17 executable units end with `ld rc=1`. The cause is a final-link error after LTRANS: `R_X86_64_TPOFF32 ... local-exec is incompatible with -shared`, because the executable objects are `-fPIE` objects with TLS. The `-Wodr` / `-Wlto-type-mismatch` diagnostics come from the earlier WPA type/symbol merge and are printed before that point, so they are complete for these units. Example: `logs/unit_X_cub_cas.log`, where the warnings come first and the ld error is last.

### 2. Root-cause experiments
- `scripts/compile_src_with_flags.py` compiles a probe source (kept in `H1/exp/`, outside the repository) with the exact flags of one compile_commands entry.
- `exp/pc/{defs.c,uses.cpp}` declares one variable for each by-value member type of `struct parser_context`. It defines them in a C TU (flags of `csql_grammar.c`) and uses them from a C++ TU (flags of `scanner_support.c`). `exp/pc/{defs2.c,uses2.cpp}` does the same for each member type of `DB_VALUE`. Logs: `logs/exp_parser_context_fields.log`, `logs/exp_db_value_fields.log`.
- `gdb ptype /o` layouts of `struct parser_context` and `struct db_value` from `-g` compiles of `csql_grammar.c` (C) and `scanner_support.c` (C++): `logs/ptype_*`.

### 3. Inline/COMDAT body comparison (finds what `-Wodr` cannot)
GCC `-Wodr` compares types and vtables. It does not compare the bodies of inline functions or templates. To cover that gap, a COMDAT comparison runs on the objects of the existing debug build (`-O0 -ggdb3 -fno-inline`, read-only), where every inline function that is used is emitted out of line in its own `.text.<mangled>` group:
- `scripts/comdat_hash.py` hashes the normalized `objdump -d -r` disassembly of every weak (`W`) COMDAT section in every object. Normalization drops addresses, `<sym+off>` annotations, local label and section-relative relocation targets. It produces 3 hashes: full, instruction-only, and relocation-target sequence.
- `scripts/comdat_deep.py` computes a "deep reference signature": the ordered relocation targets of a function, where a call to a static (`STATIC_INLINE`) function of the same object is replaced, recursively, by that callee's own signature. This signature is not affected by `-fPIC`/`-fPIE` codegen differences. It does catch mode-dependent `STATIC_INLINE` helpers called from external-linkage inline functions, for example `log_postpone_cache::log_postpone_cache()` calls `prm_get_integer_value`, whose body depends on `SERVER_MODE`/`CS_MODE`/`MULTI_CONN_TO_A_SERVER` (`src/base/system_parameter.h:924-935`).
- `scripts/comdat_diff.py` and `scripts/comdat_deep_diff.py` report, for each unit, the symbols that have more than one variant. Outputs: `comdat/diff_<unit>.txt`, `comdat/deepdiff_<unit>.txt`, `logs/comdat_units_summary.txt`, `logs/comdat_deep_units_summary.txt`.

### 4. Static sweeps
- `scripts/sweep_predefines.py` finds every `#define`/`#undef` in a `.c`/`.cpp` that comes before a later `#include` of a project header, and the project headers that test that macro in `#if`. Outputs: `sweep/predefine_rows.tsv`, `sweep/macro_reactions.txt`.
- `scripts/macro_values.py` runs `-E -dM` on all 1545 TUs and records the final values of mode, bool and `PATH_MAX` macros (`logs/macro_values.tsv`). A `-E -dD` pass looks for the `PATH_MAX 256` fallback in `porting.h` (`logs/path_max_dD.txt`).
- `scripts/dup_local_tags.py` finds struct/union/enum/class tags that are defined in more than one `.c`/`.cpp` of the same target (`sweep/dup_local_tags.tsv`).
- `logs/target_flags.txt` lists the `-D`/`-f` flags of each target relative to cubridcs.

## Results: counts

### LTO, library alone (`logs/odr_<t>.log`)

| target | TUs | warnings | -Wodr | -Wlto-type-mismatch | distinct root causes |
|---|---|---|---|---|---|
| cubrid (SERVER_MODE) | 328 | 0 | 0 | 0 | 0 |
| cubridsa (SA_MODE) | 393 | 3 | 1 | 2 | 2 (H1-1, H1-2) |
| cubridcs (CS_MODE) | 272 | 3 | 1 | 2 | 2 (H1-1, H1-2) |
| cubridcs_mc | 272 | 3 | 1 | 2 | 2 (H1-1, H1-2) |
| cascci | 14 | 0 | 0 | 0 | 0 |

### LTO, process units (`logs/unit_<unit>.log`)

| warning | units hit | root cause |
|---|---|---|
| `cci_get_result_info` violates ODR (cas_cci.h:832 vs cas_cci.c:1076) | 41 / 42 (all except `cci_applier`) | H1-4 |
| type `struct find_id_info` violates ODR | 35 (every cubridsa/cubridcs/cubridcs_mc process) | H1-2 |
| type of `this_parser` / `parent_parser` does not match | 35 + 35 | H1-1 |
| type `T_CCI_U_TYPE` violates ODR | 1 (`X_cub_cas`) | H1-5 |
| type `struct lf_tran_entry` violates ODR | 1 (`X_unittests_lf`) | H1-3 |
| hypothetical cubridsa + cubridcs in one process | 64 warnings (60 -Wodr, 4 type mismatch): 21 types, 37 functions/vars | H1-6 |

In total there are 6 distinct warnings in real processes, from 5 root causes. No `virtual table` mismatch and no `enum` value mismatch was reported. The only enum issue is a name-only difference (H1-5).

### COMDAT body comparison
- Within libcubrid: 29,473 COMDAT symbols. 5 differ in the full hash. 2 differ in the deep signature, and both are cases of EH landing-pad variance (see below).
- All 42 real units: the deep signatures differ for 5 distinct symbols, and none of them is a semantic difference:
  - `std::_Optional_payload_base<...wrapped_task>::_Optional_payload_base(bool, ...)` and `std::__detail::_Hashtable_alloc<...db_identifier...>::_M_allocate_node`: in some TUs the compiler already knows a callee is nothrow and leaves out the cleanup pad (`_Unwind_Resume`, `__cxa_begin_catch`). This is TU-order-dependent codegen. The source is the same.
  - `mmon_add_stat`, `cubmem::memory_monitor::get_stat_id` (unittests vs libcubrid): the TLS model differs between `-fPIE` and `-fPIC` (`__tls_get_addr` vs `%fs:` GOTTPOFF).
  - `TLS wrapper function for sysprm_Sub_client_session_params` (cubridcs_mc): the TU that defines the variable (`system_parameter.c`) knows there is no `_ZTH` init function. This is standard `thread_local` behavior.
- 80 further symbols have different instructions but the same deep references. All the samples checked differ only by PIC/PIE codegen (`REX_GOTPCRELX` + dereference vs `PC32`). Examples: `char_isdigit` (cubrid_broker vs libcubridcs), `LOG_FIND_TDES` (unittests_snapshot vs libcubrid), `cubmethod::header::~header` (cub_pl vs libcubridsa), and 69 `std::regex` instances in `loadjava`.
- 4 symbols are reloc-only: `pr_share_value`, `qfile_col_read_body`, `qfile_value_body_size`, `log_postpone_cache::log_postpone_cache()`. These are external-linkage inline functions that call internal-linkage (`static inline`) helpers. By [basic.def.odr], each TU's copy refers to a different entity, which is formally a violation. The helper bodies are identical within each process (the deep signatures match), so this is Info only.

### Static sweep
- 65 define-before-include rows, 32 distinct macros. Only 3 of them are tested by project headers:
  - `SERVER_MODE` (`#undef` at `src/executables/unittests_area.c:37`, before `class_object.h`): 300+ header reactions, but LTO and COMDAT find no conflicting type or body in `X_unittests_area`.
  - `API_ACTIVE_CHECKS` (`src/compat/dbtype_function.c:21`): it is tested only in `src/compat/dbtype_function.i`, whose functions are all `STATIC_INLINE`, that is, internal linkage (`src/base/porting_inline.hpp:37`). So no ODR.
  - `DBDEF_HEADER_`: this is H1-4.
- Function-like macros defined before headers:
  - `#define strlen(s1) ((int) strlen(s1))` in `db_macro.c:56` (active because `porting.h:467-468` defines `SUPPRESS_STRLEN_WARNING`), `authenticate.c:75`, `parse_dbi.c:52`, `boot_cl.c:110`, `unittests_area.c:35`.
  - `pthread_mutex_*` stubs in `perf_monitor.c:89-93` and `log_tran_table.c:102-106` (non-SERVER_MODE).

  These would change the body of any later non-static inline function that uses `strlen` or `pthread_mutex_*`. The COMDAT check found no such body difference, so these are candidates only.
- `PATH_MAX`: 1517 TUs end with 4096 and 28 do not define it. The `porting.h:115-117` fallback to 256 is never active (`logs/path_max_dD.txt`). Negative result.
- Duplicate file-local tags in one target: `find_id_info` (H1-2); `extra_specs_frame` (`name_resolution.c:73`, `view_transform.c:206`), which has the same tokens in both and so is not a violation; `yy_buffer_state` / `yy_trans_info` (C `csql_lexer.c` vs C++ `load_lexer.cpp`), which is H1-8.

### Mixed-mode processes (step 2)
- Each executable links exactly one engine library (`util/CMakeLists.txt:73-299`, `broker/CMakeLists.txt`, `cm_common/CMakeLists.txt`). Every engine library links `cascci` PUBLIC (`sa/CMakeLists.txt:821-829`, `cs/CMakeLists.txt:633`, `cubrid/CMakeLists.txt:791`). So libcascci shares every engine process, which is where H1-4, H1-5 and A-11 come from.
- `csql` and `cub_admin` dlopen one library with `RTLD_NOW | RTLD_GLOBAL` (`src/executables/util_support.c:86`). `util_admin.c:1202-1246` can in theory load libcubridcs and then libcubridsa (`print_usage` after `utility_load_library`). In practice it cannot: `util_get_function_name` (`util_admin.c:1340`) cannot fail once `util_get_utility_index` (`util_admin.c:1360`) has succeeded, because both scan the same `ua_Utility_Map`. `csql_launcher.c` loads SA only before choosing (usage/version paths) or exactly one library. Hence H1-6 is latent.
- Executables are compiled with different macros than the library they link (`logs/target_flags.txt`). For example, `cub_cas` has `CAS_BROKER CAS_CUBRID ASYNC_MODE _XOPEN_SOURCE` and no `CS_MODE`/`_REENTRANT`, but links libcubridcs. LTO type merging over these units found only H1-4 and H1-5. The COMDAT deep check found no inline body that differs between the executable and the library.
- libcubrid links with `-Bsymbolic-functions` (`cubrid/CMakeLists.txt:784-786`), so its own function references cannot be taken over by an executable's COMDAT copy. Data references can still be interposed. libcubridsa and libcubridcs have no `-Bsymbolic`.

## Findings

### H1-1 (Low, Verified): `DB_VALUE` differs between C and C++ TUs (`need_clear_type`)
- Evidence:
  - `src/compat/dbtype_def.h:37-42`:
    ```
    #ifdef __cplusplus
      typedef bool need_clear_type;
    #else
      typedef char need_clear_type;
    #endif
    ```
  - The type is used as `DB_VALUE::need_clear` (`dbtype_def.h:1172-1177`).
  - The true-C TUs are `src/compat/dbtype_function.c`, `build_preset_debug_gcc/csql_grammar.c` and `csql_lexer.c` (`-x c`) in cubridsa, cubridcs and cubridcs_mc.
  - LTO, `logs/odr_cubridsa.log`:
    ```
    src/parser/parse_tree.h:4632:26: warning: type of 'parent_parser' does not match original declaration [-Wlto-type-mismatch]
    src/parser/parse_tree_cl.c:155:17: note: 'parent_parser' was previously declared here
    ... note: code may be misoptimized unless '-fno-strict-aliasing' is used
    src/parser/csql_grammar_scan.h:62:26: warning: type of 'this_parser' does not match original declaration [-Wlto-type-mismatch]
    src/parser/scanner_support.c:48:17: note: 'this_parser' was previously declared here
    ```
  - Bisection: in `logs/exp_parser_context_fields.log`, `QUERY_ID`, `EXECUTION_STATE_VALUES`, `PT_INCLUDE_OID_TYPE`, `COMPILE_CONTEXT`, `PT_PLAN_TRACE_INFO`, `HIDE_PWD_INFO` and `jmp_buf` all match. Only `DB_VALUE` and `PARSER_CONTEXT` mismatch. In `logs/exp_db_value_fields.log`, `DB_DATA`, `DB_DOMAIN_INFO` and `DB_JSON` match and `DB_VALUE` mismatches. That leaves `need_clear` as the only difference.
  - Layout: the `ptype /o` offsets and sizes of `parser_context` are identical in C and C++ (`logs/ptype_parser_context_*.txt`). The only differences are `_Bool` vs `bool` on 3 pointer members.
- Behavior: `char` and `bool` are both 1 byte at the same offset. The C TUs write `need_clear` only from `false`/`true` or from a `bool` parameter (`dbtype_function.i:1124…1322, 2218`; in C, `bool` is `_Bool`, so it is 0 or 1). No invalid `bool` value is produced today. Risk:
  - (a) A future C writer that stores a char other than 0 or 1 creates an invalid `bool` for the C++ readers. For example, `dbtype_function.i:2306` tests `need_clear == true`.
  - (b) Under LTO (not used by the CUBRID build today), the two record types do not merge for type-based alias analysis.
- Why C++-specific: in the C build every TU saw `char`. The `#ifdef __cplusplus` split only creates two definitions once part of the library is C++.
- Fix: use one type for both languages, `bool` (C has `<stdbool.h>`, and the C TUs already define `bool` as `_Bool`). Or move the 3 remaining C TUs to C++. Then `-flto -Wlto-type-mismatch` would stay clean.

### H1-2 (Low, Verified): `struct find_id_info` is defined twice in cubridsa/cubridcs
- Evidence:
  - `src/parser/cnf.c:45-53` has `struct find_id_info { UINTPTR id; UINTPTR join_spec; PT_NODE *in_query; bool found; bool tag_subqueries; };`
  - `src/parser/view_transform.c:81-98` has `typedef struct find_id_info { struct {...} in; FIND_ID_TYPE type; struct {...} out; } FIND_ID_INFO;`
  - LTO output: `cnf.c:46:8: warning: type 'struct find_id_info' violates the C++ One Definition Rule [-Wodr] ... first difference ... field 'id' ... a field with different name is defined in another translation unit` (`logs/odr_cubridsa.log`).
- Behavior: nominal. No external symbol is mangled with the type. `nm` of the real `cnf.c.o` shows 0 symbols with `12find_id_info`, and `view_transform.c.o` shows 2, both local (`t`). Only static functions use it.
- Why C++-specific: in C, struct tags have no linkage. In C++, a class at namespace scope has one name across the program, and two different definitions are UB (for example, if a template or inline function is ever instantiated on it).
- Fix: put each one in an anonymous namespace, or rename it (`cnf_find_id_info`, `mq_find_id_info`).

### H1-3 (Low, test-only; type Verified, runtime Suspected): `unittests_lf` vs `libcubrid` layout of `lf_tran_entry`
- Evidence:
  - `util/CMakeLists.txt:241-255`: `unittests_lf` compiles `porting.c lock_free.c memory_monitor_api.cpp memory_monitor_sr.cpp unittests_lf.c` with `UNITTEST_LF SERVER_MODE` and `target_link_libraries(unittests_lf LINK_PRIVATE cubrid)`.
  - `src/base/lock_free.h:147-150` adds `pthread_mutex_t *locked_mutex; int locked_mutex_line;` under `#if defined (UNITTEST_LF)`.
  - LTO output (`logs/unit_X_unittests_lf.log`): `lock_free.h:124:8: warning: type 'struct lf_tran_entry' violates the C++ One Definition Rule ... first difference ... field 'locked_mutex' ... different number of fields`.
  - The built binary `bin/unittests_lf` exports `D catalog_Ts`, `dwb_slots_Ts`, `fpcache_Ts`, ... (`nm -D`). These are the 12 `LF_TRAN_SYSTEM` globals of `src/base/lock_free.c:48-59`, which libcubrid also exports. Their entry arrays are sized by the `sizeof (LF_TRAN_ENTRY)` of the copy that initializes them.
- Behavior: libcubrid's `-Bsymbolic-functions` keeps its own `lf_*` calls inside libcubrid. Data references are not covered, so libcubrid code that touches those globals in this process uses the executable's copy. No crash is claimed. The test does not appear to start libcubrid's transaction systems. Runtime impact: Suspected, low.
- Why C++-specific: the lock-free API is C++-mangled (`_Z19lf_tran_system_initP14lf_tran_systemi`), so the type is part of the symbol identity. The type ODR rule applies across the executable and the DSO.
- Fix: do not compile `lock_free.c` twice. Either test libcubrid's copy (drop `UNITTEST_LF` from the struct and keep the debug fields in a side table), or do not link libcubrid into `unittests_lf`.

### H1-4 (Low, Verified): `T_CCI_CUBRID_STMT` is `int` in the engine and `enum` in libcascci
- Evidence:
  - `cubrid-cci/src/cci/cas_cci.h:513-516` (the line after the `#else` is `typedef enum`):
    ```
    #if !defined(CAS)
    #ifdef DBDEF_HEADER_
    typedef int T_CCI_CUBRID_STMT;
    #else
    ```
  - Engine TUs that define the macro first: `src/query/dblink_scan.c:42`, `src/query/dblink_2pc.c:29`, `src/parser/name_resolution.c:58`. libcascci TUs do not define it.
  - LTO output, in 41 units: `cas_cci.h:832:26: warning: 'cci_get_result_info' violates the C++ One Definition Rule [-Wodr] ... cas_cci.c:1076: note: 'cci_get_result_info' was previously declared here` (for example `logs/unit_L_cubrid.log`).
- Behavior: nominal on x86-64. The enum has `CUBRID_STMT_NONE = -1`, so its underlying type is `int`. The `T_CCI_CUBRID_STMT *` out-parameter has the same size and representation in both.
- Why C++-specific: the declaration is `extern "C"` (`cas_cci.h:812-817`), but the `int` vs `enum` parameter type is an ODR mismatch that only C++ type identity exposes. In C, `int` and the enum are compatible types.
- Fix: in the engine, use the CCI enum through a namespace or prefix, or give the CCI typedef a fixed underlying type and use the same typedef in both, instead of switching it with `DBDEF_HEADER_`.

### H1-5 (Low, Verified): `T_CCI_U_TYPE` enumerator names differ between the engine copy and the CCI copy
- Evidence: `src/broker/broker_cas_cci.h:133-134` has `CCI_U_TYPE_NCHAR_DEPRECATED = 3, CCI_U_TYPE_VARNCHAR_DEPRECATED = 4`, and `cubrid-cci/src/cci/cas_cci.h:337-338` has `CCI_U_TYPE_NCHAR = 3, CCI_U_TYPE_VARNCHAR = 4`. All other enumerators and values are the same (diff in the session). LTO output (`logs/unit_X_cub_cas.log`): `broker_cas_cci.h:169:3: warning: type 'T_CCI_U_TYPE' violates the C++ One Definition Rule ... name 'CCI_U_TYPE_NCHAR_DEPRECATED' differs from name 'CCI_U_TYPE_NCHAR'`.
- Behavior: nominal, because the values are identical.
- Why C++-specific: C++ ODR requires token-identical definitions, and the enum type is part of C++ symbol identity.
- Fix: have one source of truth. `broker_cas_cci.h:35` and `:254` (CAUTION comments) already say the two copies must be kept in sync.

### H1-6 (Info, latent): SA_MODE and CS_MODE objects must never share a process
- Evidence: `logs/unit_X_proc_sa_plus_cs.log` (hypothetical `cub_admin + cubridcs + cubridsa + cascci`): 64 warnings, for example `xasl.h:1397:8: type 'struct xasl_node' violates ... first difference ... field 'ordbynum_flag'`, plus `db_private_alloc_debug` and `xts_map_xasl_to_stream`. The layouts are switched by `#if defined (SERVER_MODE) || defined (SA_MODE)` in `src/query/xasl.h:44…1518` and similar headers (`sweep/macro_reactions.txt`).
- Reachability: none found (see "Mixed-mode processes" above). Both libraries are dlopen'ed with `RTLD_GLOBAL` and libcubridsa/libcubridcs have no `-Bsymbolic`, so a future path that loads both would bind one library's calls to the other's same-named, differently-laid-out functions.
- Why C++-specific: the C++-mangled entry points (for example `_Z22db_private_alloc_debug...`) and the class types (`xasl_node`) make the two builds one ODR domain. In C, the same names would still interpose, but there is no type-level contract to break.
- Guard: keep "exactly one engine library per process". Optionally, dlopen with `RTLD_LOCAL` and link each library with `-Bsymbolic-functions`, as libcubrid does.

### H1-7 (Low, Suspected): the public `dbi.h` redefines `bool` as `char` for C clients
- Evidence: `src/compat/dbi_compat.h:30-32` has `#ifndef __cplusplus / #define bool char`. `cubrid/CMakeLists.txt:838-842` installs it as `${CUBRID_INCLUDEDIR}/dbi.h`. Its prototypes take `bool` by value, for example `db_set_keep_session (const bool keep_session)` (`dbi_compat.h:155`) and `db_drop_class_ex (DB_OBJECT *, bool)` (`:275`).
- Behavior: a C client that passes a `char` other than 0 or 1 hands the C++ callee an invalid `bool` (UB; GCC computes `!b` as `b ^ 1`).
- LTO does not flag this. Experiment `exp/dbi/client.c` against the cubridcs LTO objects `db_admin.c.o` and `db_class.c.o` produced no warning (`logs/exp_dbi_compat_bool.log`). So this is ABI reasoning, not tool output.
- No in-tree C consumer: the 10 in-tree C TUs that define `bool` get `_Bool` from `<stdbool.h>` (`logs/macro_values.tsv`).
- Why (partly) C++-specific: with the library in C++, its `bool` is the 0/1-valued 1-byte type. A `char` there is only safe if the client passes 0 or 1. This is a cross-language ODR/ABI mismatch.
- Fix: `#include <stdbool.h>` for C in the public header instead of `#define bool char`.

### H1-8 (Info, latent): `yy_buffer_state` would collide if the C scanner is moved to C++
- Evidence: `build_preset_debug_gcc/csql_lexer.c:461-463` has `struct yy_buffer_state { FILE *yy_input_file; ...`. `build_preset_debug_gcc/load_lexer.cpp:210-213` has `struct yy_buffer_state { std::streambuf* yy_input_file; ...` (`%option c++`, `src/loaddb/load_lexer.l:84`). Both are in cubridsa (`sweep/dup_local_tags.tsv`).
- Today `csql_lexer.c` is C (`-x c`), so the types never meet. As soon as it is compiled as C++, cubridsa has two different global `yy_buffer_state` classes.
- Fix (when it is moved): use `%option prefix` / `YY_BUFFER_STATE` renaming or the reentrant C++ scanner for the csql lexer, then re-run the LTO check.

### A-11 (Low, confirmed only)
`comm` of the `T` symbols of the CCI and engine `porting.c.o` gives 22 names (`logs/a11_common_porting_symbols.txt`). `nm -D --defined-only` finds all 22 exported by `libcascci.so.11.2`, `libcubridcs.so`, `libcubrid.so` and `libcubridsa.so`. libcubrid binds its own copies (`-Bsymbolic-functions`). In libcubridsa/libcubridcs processes, one copy wins for every caller, and the bodies differ (CCI `stristr`, see A-11 in `cbrd-29099/evidence/A-build-matrix-abi.md:269`). Not re-investigated.

## Limitations
- `-Wodr` compares only types (and vtables) that reach the LTO IL of both TUs, and only C++ types with ODR names. C-vs-C++ mismatches are only seen through shared variable and function declarations. A type that is declared but never used in a TU's code is not checked. Inline function bodies are not checked by `-Wodr`; that part is covered by the COMDAT comparison.
- The COMDAT comparison runs on `-O0 -fno-inline` debug objects. It covers inline functions and templates that are emitted in at least two objects of a unit. An inline function that only one TU emits, or one whose differing part is a constant or field offset without a different reference, can only be caught by the instruction hash. In exe-vs-lib comparisons that hash is dominated by PIC/PIE noise. The deep signature follows static callees but treats data references by name only.
- Only the Linux debug-gcc preset is analyzed. Windows-only branches (for example `system_parameter.h:900-907`, `#if defined (WINDOWS)` extern vs static inline) and release flags (`NDEBUG` is never defined in this preset, `logs/macro_values.tsv`) are not covered.
- The executable units link with `-shared`, which differs from the real `-pie` link. The WPA diagnostics are not affected by this, but 17 units end with an ld error after WPA (explained above).
- The cubrid-cci submodule commit differs from the one the superproject records (see the top of this report).

## Disk and cleanup
- Peak usage under `H1/`: about 436 MB, of which `obj/` (LTO objects) was 408 MB. The LTO objects were deleted at the end. The kept logs, scripts, COMDAT caches and probes are listed in the final message.
