# Coverage: cubrid-testcases-private-ex#5492 delta (head b8da39e734303bd9650d6c46f2b1cd44c8adc71e)

| Path / invariant | Reviewer | Evidence | Result | Remaining |
|---|---|---|---|---|
| `cbrd_28496.sh` stop wait (line 87) | TC (Sonnet) | source level 3, CTP `wait_until` semantics | correct | none |
| Scenario 3 Invalid conjunct (line 107) vs engine output at 5897202a | TC + coordinator replay | `git grep` log_manager.c:6479; base rc 1 | matches; no effect on old-engine NOK | runtime run (U-1) optional |
| `log.dump` lifetime and NOK message (lines 110-112) | TC | source | correct | none |
| Shell writing rules (`shell/rules/writing-rules.md` at base) | TC | read in full | compliant | none |
| Engine PR #8982 | n/a | already APPROVED at 5897202a | out of scope | none |
