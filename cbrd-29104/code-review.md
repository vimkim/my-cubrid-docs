# Code Review Report — CUBRID/cubrid#9534 (CBRD-29104)

**Question:** when parser memory runs short, does the new exception end the statement cleanly and leave the session usable, without changing anything when memory is fine?

**Result:** the memory shortage part works. In every injected failure where csql survived, the following statements ran correctly, which the base does not achieve. But the new nesting limit in `parser_main ()` changes behavior when memory is fine: some inputs with two SHOW statements in one buffer now abort a debug build, and a release build can lose the statements that follow and still report success.

| | |
|---|---|
| PR | [CUBRID/cubrid#9534](https://github.com/CUBRID/cubrid/pull/9534) |
| Head | `ca4dcaa5eb86f8a76fcdd44fa37711eea0a3d316` |
| Merge base | `746253cf29ce9867247c8796c132b577c72db087` |
| Base branch tip (GitHub) | `429bbcdc595930d94bf61b7fc33eb8c0d276365b` |
| Files | 12: `CMakeLists.txt`, `cs/CMakeLists.txt`, `sa/CMakeLists.txt`, and in `src/parser/`: `compile.c`, `csql_grammar.y`, `csql_lexer.l`, `method_transform.c`, `parse_tree.c`, `parse_tree.h`, `parse_tree_cl.c`, `parser.h`, `view_transform.c` |

Reviewed on 2026-12-30 (Asia/Seoul). Comparison: `git diff 746253cf29 ca4dcaa5eb` (patch SHA-256 `f418cf32b65817161821510d5f8f52a948c28909723e249bf4e809632e8ff92b`).

## Verdict and follow-up

- **Verdict:** `changes-required`. P0: 0, P1: 0, P2: 1, P3: 0.
- **Follow-up review required:** `yes`, only for the change that fixes R-1.

## R-1 (P2): the nesting limit of `parser_main ()` is too small for two SHOW statements in one buffer

[`src/parser/csql_grammar.y:24587-24588`](https://github.com/CUBRID/cubrid/blob/ca4dcaa5eb86f8a76fcdd44fa37711eea0a3d316/src/parser/csql_grammar.y#L24587-L24588) and [`:24631-24635`](https://github.com/CUBRID/cubrid/blob/ca4dcaa5eb86f8a76fcdd44fa37711eea0a3d316/src/parser/csql_grammar.y#L24631-L24635). No memory shortage is needed.

The comment says that `parser_main ()` "can run once inside itself", and `PARSER_MAIN_MAX_DEPTH` is 2. It can run deeper:

1. The action of `SHOW EXEC STATISTICS [ALL]` or `SHOW GRANTS` first calls `parser_parse_string (parser, ";")` (`parser_support.c:9064`, `:9152`, `:9453`). This is depth 2.
2. The flex buffer is global and still holds the rest of the user's text, because `parser_yyinput_multi_line ()` copies the input in one step. So the depth-2 parse reads the next statement of the user.
3. If that statement is one of these SHOW statements too, its action calls `parser_main ()` at depth 3.

The base kept the saved values in local variables, so any depth worked. The head refuses depth 3 with `assert (false); return 0;` and records no error.

### Reproduction

`csql -S -u dba <db> -c "<input>"`. `u1` and `u2` are users.

| Input | Base, debug | Head, debug | Base, release | Head, release |
|---|---|---|---|---|
| `show exec statistics; show exec statistics;` | one result, exit 0 | **abort**, exit 134 | one result, exit 0 | same as base |
| `show exec statistics; show grants for u2;` | one result, exit 0 | **abort**, exit 134 | one result, exit 0 | same as base |
| `select 1; show exec statistics; show exec statistics;` | one result, exit 0 | **abort**, exit 134 | one result, exit 0 | same as base |
| `show exec statistics; show grants for u1; insert into lost values (1);` | not run | **abort**, exit 134 | syntax error, exit 1 | **exit 0, no error, and the INSERT was not run** |

- The abort is `csql_grammar.c: parser_main: Assertion 'false' failed.`
- The last row gave the same result in 3 of 3 runs, and the table stayed empty.
- **The limit is the cause:** the head with only `PARSER_MAIN_MAX_DEPTH` changed to 16 gives the results of the base for all these inputs, in a debug build.

### Impact and limits

Several statements after such a SHOW were already unreliable before this PR. For example, the base silently loses the INSERT in `show exec statistics; insert into lost values (9);`, and `show exec statistics; select 1` fails another assertion (`pos <= g_original_buffer_len`) in debug builds of both versions. This PR did not cause that and does not need to fix it. What is new is the abort, and the silent success where the base reported an error.

### Possible fix

Let the caller own the saved values, so that no limit is needed. For example, `pt_run_parser_main ()` keeps a `struct parser_main_save` on its stack and passes it to `parser_main ()` and `parser_main_abort ()`. A larger constant only moves the limit, because the depth can grow with the number of consecutive SHOW statements. If a limit stays, it should record a parser error instead of returning 0 alone.

## What works, and why it is safe

| Behavior | Fact that makes it safe | Evidence |
|---|---|---|
| A failed allocation reaches `PT_CATCH_ALLOC ()` | The only C files on the way are the generated grammar and lexer, and all six compile commands (`cubridsa`, `cubridcs`, `cubridcs_mc`) have `-fexceptions`. No `noexcept` function or allocating destructor was found on these paths | Compile database; fault injection in debug and release builds |
| The process ends under a lasting shortage | `alloc_throws` is cleared before the error is recorded | Lasting failures from the n-th allocation on: no hang |
| The next statement starts clean | `csql_yyreset ()` empties the flex buffer and the start condition, `parser_main_abort ()` restores positions and `this_parser`, and the first grammar action of each statement resets the check flags | Follow-up statements in the tables below |
| The session keeps its user | The destructor of `state_guard` runs first, then `PT_CATCH_ALLOC ()` restores the user of the entry point | After each failure, `select user` gave the session user, and a table without a grant stayed refused |
| Threads | `applylogdb` compiles SQL under one mutex (`la_sql_compile_mutex`). The lexer and grammar already had global state | Source |

The parser is only in the client libraries, so the server, recovery, replication and disk formats are not affected.

## Fault injection

A preload library failed one chosen `malloc ()` or `realloc ()` of the parser in `csql -S`. The same session then ran ten follow-up statements, and their output was compared with a run without failures. "Broken" means that csql survived but a follow-up statement gave a different result.

To reach every node allocation, the debug runs used a test-only library whose node blocks hold one node instead of 16 to 256.

**Debug, one failure at each allocation**

| Failing statement | Allocations | Base: broken / crash | Head: broken / crash |
|---|---|---|---|
| SELECT from nested views of another owner | 455 | 19 / 18 | 0 / 16 |
| SELECT with hint, brackets, subqueries, GROUP BY | 116 | 59 / 2 | 0 / 0 |
| CONNECT BY | 52 | 20 / 3 | 0 / 3 |
| INSERT, UPDATE, DELETE | 123 | 41 / 6 | 0 / 1 |
| SHOW EXEC STATISTICS | 93 | 1 / 17 | 0 / 17 |
| SHOW CREATE TABLE | 18 | 1 / 1 | 0 / 0 |
| CREATE FUNCTION (PL/CSQL) | 8 | 5 / 0 | 0 / 0 |
| SHOW GRANTS | 1472 | 1 / 0 (every 12th) | 0 / 0 (all) |

**Release, unmodified library**

| Mode | Base | Head |
|---|---|---|
| One failure at each allocation, the first seven statements (95 allocations) | 20 broken, 1 crash | 0 broken, 1 crash |
| One failure at each allocation, SHOW GRANTS (158) | not run | 0 broken, 0 crashes |
| Lasting failure, all statements | not run | no hang, 0 broken, 14 crashes in 174 runs |

- **The remaining crashes with one failure are not new.** The base has the same number of them for the same statements, or more. They are code that uses a NULL result without a check.
- Some of them are inside `mq_translate ()`, not outside the entry points as the PR text says: the view has its own parser, whose `alloc_throws` is already 0, for example `mq_reset_all_ids ()` and `mq_class_lambda ()`. The issue does not ask for these to be fixed here.
- The crashes under a lasting failure were not compared one by one with the base.

## Other checks

| Check | Result |
|---|---|
| CI at the head | Builds, `test_sql`, `test_medium` and `test_sql_by_cci` passed. `test_shell` failed on `cbrd_28403`, which `cubrid-tc-health` classifies as flaky (33 PRs in 14 days) |
| Merge with `develop` | No conflict in `git merge-tree` |
| Static check | `cubrid-static-check`: no new clang-tidy, duplication or complexity flag. One cppcheck item, a possible NULL `parser` at `method_transform.c:267`, is a false positive: the callers pass a valid parser |

- Release builds used `-Wno-error=return-local-addr`, because the host GCC stops on `src/object/object_domain.c`, which this PR does not change.
- Two independent reviewers read the source: systems (opus) and state and authorization (sonnet). Both checked the question "is all global lexer and grammar state restored for the next statement?" and both answered yes. The systems reviewer found R-1; the coordinator reproduced it in csql against the base.
- Budget: bounded mode, two reviewers, no hard limit was enforced.

## Not verified

- **Windows:** no MSVC build was run, so the `/EHsc` to `/EHs` replacement is checked by source only. The PR says the same.
- **`loaddb -s`:** the earlier SHOW GRANTS regression was not run again. By source, the saved values are now kept for each depth.
- **Schema name:** `set_user ()` changes the user before `sc_set_current_schema ()`. If memory is still short at that moment, the session could keep the schema name of the view owner. The base restored neither the user nor the schema, so this is not a regression.

## For the follow-up review

Check the fix of R-1 with the inputs in the table above, in debug and release builds, and repeat one fault injection run of SHOW EXEC STATISTICS if `parser_main_abort ()` changes.
