# CUBRID/cubrid#9537 code review (CBRD-29106)

Goal: decide whether compiling `dbtype_function.c` as C++ keeps the C API of the client libraries intact, and whether the exported and inline copies of the `db_*` value functions now behave the same.

**Result:** no confirmed defect. The three client libraries still define the same 84 C names. The exported copy changes behaviour only for a fixed NUMERIC whose header says 0 digits, or whose digit count is wrong in a debug build. Both are inputs that the engine's own copy already rejects.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/9537 (author YeunjunLee) |
| Base = merge base | `a48d55a0a35492f8342dd3a8e08a8077f2f4f7e1` (develop) |
| Head | `88764b1d6baa409e8f223b867ccb4c66fa9615f8` |
| Comparison | `git diff a48d55a0a35492f8342dd3a8e08a8077f2f4f7e1 88764b1d6baa409e8f223b867ccb4c66fa9615f8`: 5 files, +21/-25 |
| Specification | [CBRD-29106](https://jira.cubrid.org/browse/CBRD-29106) acceptance criteria |
| Date | 2026-12-30 (Asia/Seoul) |

## Verdict

- **Verdict:** `no-confirmed-findings`. Blocking count 0 (P0 0, P1 0, P2 0, P3 0).
- **Follow-up review required:** no. No material risk is open.
- This result covers the inspected scope only. It does not cover CI or merge readiness.

## Acceptance criteria

| Criterion | Result |
|---|---|
| No `__cplusplus` branch in `dbtype_function.i` that changes behaviour | Met. No `__cplusplus` is left in the file. |
| Exported `db_get_numeric_precision_and_scale` and `db_make_numeric` match the engine copy, apart from the `API_ACTIVE_CHECKS` argument checks | Met |
| Exported `db_*` names of `libcubridcs` and `libcubridsa` unchanged | Met |
| GitHub Actions CI passes | Open: `test_shell` failed, see [CI](#ci) |

## What makes the change safe

| # | Safety fact | Evidence |
|---|---|---|
| F1 | All three targets that build `dbtype_function.c` (`cubridsa`, `cubridcs`, `cubridcs_mc`) now use `g++`, once each. The file stays in `COMPAT_SOURCES`, and nothing refers to `COMPAT_SOURCES_C` any more. | Executed: head compile database and build |
| F2 | The base object built as C and the head object built as C++ define the same 84 global names in `cubridsa` and `cubridcs`. No API name is mangled. All 84 are exported by the linked head libraries. | Executed: `nm`, debug and release flags |
| F3 | `cubridcs_mc` gains one weak symbol, `_ZTW32sysprm_Sub_client_session_params`, in the debug object. It is the C++ wrapper for a `thread_local` variable that starts as NULL. | Executed: `nm`. Source: `system_parameter.c:6139` |
| F4 | Every user of `numeric_get_precision_digits ()` follows the new C name. In 1593 head objects there are 0 references to the old mangled name and 45 to the C name. | Executed: reviewer scan |
| F5 | The csql grammar still compiles as C. It emits no reference to the counter. | Executed: both revisions compiled |
| F6 | `DB_VALUE` has the same layout in both languages: 64 bytes, `need_clear` at offset 56, 1 byte. The base C build already used `_Bool` for `bool`. | Executed: reviewer layout dump, probe |
| F7 | No engine, broker, CAS or utility object calls the exported numeric functions. The new asserts can only be reached from an external C client. | Executed: reviewer object scan |
| F8 | Zero does not trip the new asserts, because the counter returns 1 for zero. | Executed: probe. Source: `numeric_opfunc.c:7834-7862` |

## Client probe

A program compiled as C includes `dbtype_def.h` and `dbtype_function.h` and calls the exported functions. It ran against the head debug libraries, and against `dbtype_function.c` objects of base (C) and head (C++) with debug and release flags linked in front of them. `cubridsa` and `cubridcs` gave the same results.

| Input | Base copy | Head copy |
|---|---|---|
| Fixed (positive, negative, zero, 20 digits), float, float zero, NULL | correct | same |
| NULL pointer arguments | `-204`, or 0 / true by function | same |
| CHAR value: codeset, collation, size, type, precision, text | correct | same |
| BIGINT, DOUBLE | correct | same |
| Fixed 12345, header digits set to 0, release flags | `digits=0` | `digits=5` |
| Fixed 0, header digits set to 0, release flags | `digits=0` | `digits=1` |
| Fixed, header digits set to 0, debug | `digits=0` | assert at `dbtype_function.i:1077` |

This reproduces the change that the PR describes. The reviewer's separate probe agreed. It also showed that in debug `db_make_numeric ()` now asserts at `dbtype_function.i:1700` when `digits` does not match the coefficient. Release still accepts that input, as before.

## Other checks

| Check | Result |
|---|---|
| Full `debug_gcc` build of the head (GCC) | Passed, no warning from the changed files |
| Release flags (`-O2 -DNDEBUG` added to the debug flags) for `dbtype_function.c`, `numeric_opfunc.c` and `csql_grammar.c`, base and head, three libraries | Passed, no warnings |
| Clang compile of the head file | Passed, same names (reviewer) |
| Release disassembly, base against head | Three functions differ: the intended one, a renamed local symbol, and `db_value_need_clear ()` below |
| `cubrid-static-check` | 0 new items |

`db_value_need_clear ()` now treats any nonzero `need_clear` as true, where the C copy compared with 1. This differs only if a client writes a value other than 0 or 1 into the struct. The engine already reads the field as `bool`.

## CI

In [run 52473256764](https://github.com/CUBRID/cubrid/actions/runs/52473256764), `build (debug)`, `build (release)`, `test_sql`, `test_medium` and `test_sql_by_cci` passed. `test_shell` failed in two cases. `cubrid-tc-health` classes both as flaky, with no likely new failure:

- `shell/_37_elderberry/cbrd_23842_cdc/ddl/view/view03` (39 failures in 1371 runs over 14 days, 29 PRs)
- `shell/_40_guava/cbrd_28971` (97 failures in 981 runs over 14 days, 61 PRs)

This review did not examine those two failures itself.

## Coverage

| Path | Question | Result |
|---|---|---|
| `cs/CMakeLists.txt`, `sa/CMakeLists.txt` | Language per target, lost or doubled sources | Complete |
| `src/compat/dbtype_function.c` | C linkage, matching declarations | Complete |
| `src/compat/dbtype_function.i` | Same behaviour in both copies | Complete |
| `src/query/numeric_opfunc.h` | All users of the new C name | Complete |

One systems reviewer (Opus) and the coordinator checked linkage and behaviour independently. The change touches no shared state, page or disk format, log record, or replication data, so concurrency, storage, recovery and HA do not apply.

Limits:

- No build with the project's release preset was made here. CI built it.
- The unit test that calls `numeric_get_precision_digits ()`, `test_radix_sort.cpp`, was not built. It includes `numeric_opfunc.h`, so it picks up the C name.
- The release cases ran release-flag objects on top of debug libraries.
- An out-of-tree program that links to the old mangled name `_Z28numeric_get_precision_digitsPh` would no longer link. It is an internal function, and no such user was found in the tree.

## Note for the author

Not a defect: the PR description says that the exported `db_get_string_codeset ()` is "now defined with the return type `int`". The base already defines it that way, since `ba3bd0ef6c` (#9436).

## Budget

Bounded mode with a target of about 25 minutes for the one reviewer, who took about 9. No hard cap was enforced.
