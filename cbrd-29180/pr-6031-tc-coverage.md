# Coverage Table — CUBRID/cubrid-testcases-private-ex#6031 (Final)

- **Comparison:** `merge-base..head` (`7a4d14bab017d068b5cc8a2b6c61b118594a95f4`..`103554d08fba1488c0380bfea9a163534db4b04f`)
- **Patch SHA-256:** `be12e0d49a6d2371476d954796d6fe8fbbd8126c57cfefbe1bce7848c2eac374` (`shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh`, +211/-0)

| Area / Invariant | Primary Owner | Secondary / Challenge | Source Paths | Verification Executed | Result | Remaining Action |
|---|---|---|---|---|---|---|
| Placement, naming, PR/commit metadata, heredocs, cleanup order | `reviewer-tc-rulebook` | `reviewer-shell-runtime` | `cbrd_29180.sh:1-211`, `shell/AGENTS.md`, `writing-rules.md` | `cubrid-tc-rules-check` (0 errors), rulebook audit | **Passed** | None |
| Test perspectives: live-holder negative control, concurrent-mount mutual exclusion (`#9392` `F-01`), bug-path overlap, recovery value check | `reviewer-tc-rulebook` | `reviewer-shell-runtime` | `cbrd_29180.sh:129-208`, `test-perspectives.md`, `writing-rules.md:133` | Deterministic rulebook/script audit + corroborated with `#9392` `csql -S` probes | **Confirmed `TC-01` (P1), `TC-02` (P2), `TC-04` (P2)** | Add live-holder `ER_IO_MOUNT_LOCKED` negative control, concurrent-mount & post-start `holds_lock` checks, overlap sampling + range comment, payload value / `checkdb` check |
| Shell runtime, CTP `init.sh`, `start_load`/`stop_load`, `get_pid`/`holds_lock`, error logs, shellcheck | `reviewer-shell-runtime` | `reviewer-tc-rulebook` | `cbrd_29180.sh:29-191`, CTP `init.sh`, `Test.java` | `bash -n`, `sh -n`, `shellcheck`, Linux `/proc/locks` check, `sh -c` POSIX-mode check | **Confirmed `TC-03` (P2), `TC-04` (P2), `TC-05` (P3)** | Signal `stop_load` immediately after `xkill_pid`, bound `cleanup` wait, scan all new `.err` files, fix `cd $db` & `[ ]` command substitutions |
| Full live CTP run (`release` + `debug` on fixed engine) & CI pod `tmpfs` / runtime measurement | Deferred | — | `cbrd_29180.sh` | Not executed locally (companion `#9392` has `CHANGES_REQUESTED`) | **Unverified Risks `TC-U01`, `TC-U02`** | Re-run CTP after `#9392` fixes `F-01`–`F-03` and TC updates land |
