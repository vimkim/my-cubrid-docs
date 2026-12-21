# Code Review Handoff — CUBRID PR #9285 (`CBRD-29070`, Attempt 1)

## 1. Review Goal & Stop Reason
- **Goal**: Review `CUBRID/cubrid#9285` (`[CBRD-29070] Stop test-started cub_master in OOS concurrent insert test`) at pinned head `d5c564d050066a029082b0ba2c3cb1a6d8b87221` (base `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c`).
- **Reason Follow-Up Is Required**: Verdict is `changes-required` with **3 confirmed `P2` blocking defects** (`REV-01`, `REV-02`, `REV-03`). Once the author pushes fixes, a delta review of the new PR head is required to verify all three fixes and rerun driver + live binary checks.

## 2. Pinned Snapshot Identity
- **Repository**: `CUBRID/cubrid`
- **PR URL**: `https://github.com/CUBRID/cubrid/pull/9285`
- **Comparison Mode**: `merge-base..head`
- **Base SHA**: `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c`
- **Head SHA**: `d5c564d050066a029082b0ba2c3cb1a6d8b87221`
- **Merge-Base SHA**: `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c`

## 3. Artifacts & Policy Locations
- Published report (`my-cubrid-docs/main`): `cbrd-29070/code-review.md`
- Published coverage (`my-cubrid-docs/main`): `cbrd-29070/code-review-coverage.md`
- Local run directory: `/tmp/cubrid-code-review-pr-9285-d5c564d050/` (`manifest.json`, `report.md`, `coverage.md`, `coordinator-evidence/`)
- Ticket spec: `/home/vimkim/gh/my-cubrid-jira/issues/CBRD-29070-oos-ctest-cub-master-cleanup.md`
- Policies: `/home/vimkim/my-cubrid/CUBRID.md`, `AGENTS.md`, `unit_tests/oos/AGENTS.md`

## 4. Confirmed Findings & Unresolved Questions
- **`REV-01` (`P2`, Level 5)**: `SERVER_ENTRY_RE` / `running_servers()` misses `HA-Server` entries (`master_request.c:73`), and `cub_commdb -P` omits `HA-copylogdb`/`HA-applylogdb`, killing `cub_master` and live HA processes.
- **`REV-02` (`P2`, Level 5)**: `MASTER_NOT_RUNNING_RE` fails under `CUBRID_MSG_LANG=ko_KR.euckr`, misdetecting `master_was_running = True` and silently leaking `cub_master`.
- **`REV-03` (`P2`, Level 5)**: Shared 35s `cleanup_deadline` starves `status-stopped`/`status-stopped-master`/`cub_commdb -A` to `0.01s` when `cubrid server stop` stalls, leaking `cub_master`.
- **`REV-04` (`P3`, Level 5)** & **`REV-05` (`P3`, Level 3/4)**: Mock `stop` exit-code fidelity + untested branches; residual `stop`-fail / `start`-timeout / CTest `TIMEOUT 60` boundaries.
- **`RISK-01` (Level 3)**: Potential `master.c` LIFO `css_Master_socket_anchor` EOF reap lag if `status-stopped` runs once right after `cubrid server stop`.

## 5. Inspected Scope & Remaining Work
- Inspected all changed files (`unit_tests/oos/scripts/test_oos_concurrent_insert.py`, `test_oos_concurrent_insert_driver.py`), upstream C executables/messages, `unit_tests/oos/CMakeLists.txt`, and both empty `tc/pr-9285` PRs (`#5143`, `#5893`).
- Remaining work after author fix commit:
  1. Pin new base/head SHAs and verify delta diff for `REV-01`, `REV-02`, `REV-03` (and any updates to `REV-04`/`REV-05`/`RISK-01`).
  2. Re-run `python3 -B unit_tests/oos/scripts/test_oos_concurrent_insert_driver.py -v` and isolated `/tmp` real-binary probes for `HA-Server`/`HA-copylogdb`/`HA-applylogdb`, `CUBRID_MSG_LANG=ko_KR.euckr`, and `cleanup_deadline` starvation.
  3. Re-check linked TC PRs `#5143` and `#5893` in case any TC changes are added.

## 6. Next Commands & Environment
```bash
python3 -B unit_tests/oos/scripts/test_oos_concurrent_insert_driver.py -v
# Plus isolated /tmp CUBRID scratch probes (custom free cubrid_port_id, stdin </dev/null)
# verifying HA-Server/cub_commdb -O preservation, ko_KR.euckr cleanup, and master sub-deadline.
```

## 7. Resumable Request
Resume with `cubrid-code-review` on `CUBRID/cubrid#9285` using manifest `/tmp/cubrid-code-review-pr-9285-d5c564d050/manifest.json` (previous pinned snapshot `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c..d5c564d050066a029082b0ba2c3cb1a6d8b87221`) to verify fixes for `REV-01`, `REV-02`, `REV-03` (and check `RISK-01`).
