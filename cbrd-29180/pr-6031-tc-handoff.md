# Review Handoff — CUBRID/cubrid-testcases-private-ex#6031 (CBRD-29180)

1. **Goal and Reason for Follow-up:**
   - Review of `https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6031` (`tc/pr-9392`) completed on snapshot `7a4d14bab0`..`103554d08f` with verdict `changes-required` (`blocking_count = 4`: `TC-01` P1, `TC-02` P2, `TC-03` P2, `TC-04` P2). Follow-up review and live CTP verification are required once TC edits land and companion engine PR `CUBRID/cubrid#9392` fixes `F-01`–`F-03`.
2. **Pinned Snapshot & Locations:**
   - **Repository:** `CUBRID/cubrid-testcases-private-ex`
   - **PR:** https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6031
   - **Base / Merge-base / Head SHAs:** `7a4d14bab017d068b5cc8a2b6c61b118594a95f4` / `103554d08fba1488c0380bfea9a163534db4b04f`
   - **Patch SHA-256:** `be12e0d49a6d2371476d954796d6fe8fbbd8126c57cfefbe1bce7848c2eac374`
   - **Published docs:** `cbrd-29180/pr-6031-tc-code-review.md`, `cbrd-29180/pr-6031-tc-coverage.md`, `cbrd-29180/pr-6031-tc-handoff.md` in `vimkim/my-cubrid-docs` (`main`)
3. **Blocking Findings & Deferred Checks:**
   - `TC-01` (`P1`): Add live-holder `ER_IO_MOUNT_LOCKED` negative control, post-start `holds_lock` verification, and concurrent-mount check (`#9392` `F-01`).
   - `TC-02` (`P2`): Fix `holds_lock` overlap verification (`wait_until` ordering in Section 3, background mounter sampling), split or clarify Section 2 vs Section 3 lock-hit tracking, and add reason comment for `-ge`.
   - `TC-03` (`P2`): Signal `stop_load` right after `xkill_pid`, mute `set -x` inside `start_load`, and avoid unbounded `wait $load_pid` before `cubrid server stop` in `cleanup()`.
   - `TC-04` (`P2`): Verify `b` payload values or `checkdb` in Section 5; baseline `.err` files in `add_server_err` and invoke it on `start0`/`sa_start` failures.
   - `TC-U01` / `TC-U02` (unverified): Run focused shell TC (`cubrid-test-shell-run` / CTP) on updated `#9392` (`debug` + `release`) and verify bounded `t` growth / elapsed time.
4. **Resumption:**
   - Do **not** manually merge or close `tc/pr-9392` (`tc-pin` manages it after `#9392` merges). Invoke `cubrid-code-review` on the next `tc/pr-9392` head with reference to `cbrd-29180/pr-6031-tc-code-review.md` (`TC-01`–`TC-05`, `TC-U01`–`TC-U02`).
