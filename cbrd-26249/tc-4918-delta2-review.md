# Second delta TC review — CUBRID/cubrid-testcases-private-ex#4918 (`[CBRD-26249]`) at `43803d24e4`

- **Review date (`Asia/Seoul`):** 2026-12-12
- **Engine PR:** [CUBRID/cubrid#8544](https://github.com/CUBRID/cubrid/pull/8544) at `7f4485d0c6`, reviewed in [pr8544-delta3-review.md](pr8544-delta3-review.md)
- **Earlier reports:** [tc-4918-review.md](tc-4918-review.md) (`793740d9ee`), [tc-4918-delta-review.md](tc-4918-delta-review.md) (`04e2e546309f`; GitHub `APPROVE` there)
- **Verdict:** **`no-confirmed-findings`**. `Follow-up review required: no`. GitHub review: `APPROVE`.

**Main result.** The author changed one check, and the change makes it stricter. `prompt_other_answer_asks_again_then_yes_deletes` answers `x` and then `YES` to the confirmation prompt. It now also requires the prompt text `Do you wish to delete the volume` to appear exactly twice in the output. Before, a `delvoldb` that treated `x` as "yes" would also have passed; now that behavior fails the check. The check matches the engine at `7f4485d0c6`: the confirmation loop in `util_sa.c` prints `DELVOLDB_MSG_VERIFY` (`$set 54`, message 23 in `msg/en_US.utf8/utils.msg`) on each pass, treats `n`/`no`/EOF as cancel and `y`/`yes` (case-insensitive) as yes, and asks again for any other answer. No other message contains that text. `grep -o … | wc -l` counts both prompts even though the prompts end without a newline and therefore share a line. The TC passed in gha-ci at the exact pair.

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid-testcases-private-ex`, PR [#4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918) (`app/cubrid-tc-sync-bot`, `tc/pr-8544` → `develop`) |
| Comparison | `git diff f71c562ca0c75482e89a3b5dc386d27085337b18 43803d24e4f61af75b758521588bff91e15e55d5` (2 files, `+313/-0`) |
| Base = merge base | `f71c562ca0c75482e89a3b5dc386d27085337b18` |
| Head | `43803d24e4f61af75b758521588bff91e15e55d5` (checked again on GitHub before publishing) |
| Approved snapshot | `04e2e546309fe3be21b66947e7cfaf5fa526504f` |
| Delta commits | `8f5275f6c2` (`cases/cbrd_26249.sh` `+1/-1`), `43803d24e4` (merge of `develop` `f71c562ca0`, which matches engine base `2c1abdaaf4`) |
| PR files at this head | `shell/_06_issues/_26_1h/cbrd_26249/cases/cbrd_26249.sh` (`+312`), `shell/_06_issues/_15_1h/bug_bts_15912/cases/cubrid.answer` (`+1`). The answer file did not change in the delta. |

## The delta

```sh
 o=`dv "${T}\nx\nYES\n" 2>&1`; rc=$?; echo "$o" >> ${LOG}
-check "prompt_other_answer_asks_again_then_yes_deletes" eval '[ $rc -eq 0 ] && ! volfile ${T} && [ `nvols` -eq ${T} ]'
+check "prompt_other_answer_asks_again_then_yes_deletes" eval '[ $rc -eq 0 ] && [ `echo "$o" | grep -o "Do you wish to delete the volume" | wc -l` -eq 2 ] && ! volfile ${T} && [ `nvols` -eq ${T} ]'
```

| `delvoldb` behavior on `x` | Before | Now |
|---|---|---|
| asks again (intended) | PASS | PASS (2 prompts) |
| treats `x` as yes | PASS (missed) | **FAIL** (1 prompt) |
| treats `x` as no | FAIL (`rc != 0`) | FAIL |

The other checks in this section already match English messages (`The volume was not deleted`, `Invalid volume id`), so the new English match adds no new dependence on the message language.

## Checks run

| Check | Command | Result |
|---|---|---|
| Rulebook | `cubrid-tc-rules-check --repo . --branch 43803d24e4f6… --base f71c562ca0c7…` | PASS: 0 errors, 1 warning (`sql/rules/writing-rules.md` missing from the base; not about this PR); both files skipped because no rules exist for the shell suite |
| CI at the exact pair | `cubrid-tcc history --engine 7f4485d0c6… shell/_06_issues/_26_1h/cbrd_26249/cases/cbrd_26249.sh` | **PASS** in gha-ci run [48703162853](https://github.com/CUBRID/cubrid/actions/runs/48703162853) (engine `7f4485d0c6`, TC `43803d24e4`, optdebug shell, shard 45) |
| `bug_bts_15912` answer | not changed since the approved snapshot | — |
| Local run | not run (no local engine build for this review) | — |

## Findings

None. The nits of the earlier TC reviews are unchanged and need no action.

## Merge note

Keep this TC PR open until the final merge handoff of #8544. `Check TC PRs` on the engine PR fails while the TC PRs are open, which is expected.
