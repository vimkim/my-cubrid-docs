# Coverage: PR #8839 at head `3480a79914` (minor-verification round)

Snapshot: base and merge base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`, previous head `ca127dd6ed8299fe5844b3c47ffc44c6d8f1cfc1`, head `3480a79914409749eaa9c6e1e9f022042d638fa3`.

| Path / hunk | Invariant | Primary owner | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|---|
| `locator_sr.c:16925-16938` `has_errors_filtered_for_insert ()` | Correct, compiles; `-886` handled like `-670` | Loader-locator | Coordinator | Level 4 (standalone compile); level 5 (`-886` probe on head and base) | Pass. M2 resolved. | None |
| `load_server_loader.cpp:405-407` comment | Accurate for root and partition loads | Loader-locator | Coordinator | Level 2 (`heap_file.c:13539-13544`, `:905-911`) | Pass. M3 resolved. | None |
| `flush_records ()` batch branch (`:1004-1066`, from `1200a78d99`) | A filtered error skips only the failing row | Coordinator | Loader-locator (SR-1) | Level 5: function-index probe on head and base | **F2 confirmed (P2)** | Fix and delta review |
| `flush_records ()` per-row branch with `-886` | Unique statistics exact | Loader-locator | Coordinator | Level 3; level 5 | Pass | None |
| `finish_line ()` checks (`-1109`, `-631`, `-1395`) | Never reach the batch path | Loader-locator | none | Level 3 | Pass | None |
| HA with `-886` filtered | Replication independent of `op_type` | Loader-locator | none | Level 3 (attempt 2 SF6) | Pass (source only) | Optional |
| PR description | Matches code | Coordinator | | Level 2 | M1 (stale) | Update |

**Shared challenge question.** None this round. One reviewer seat covered the 10-line cleanup. The coordinator's head-versus-base runtime probes were the independent check, and they turned the reviewer's source-only SR-1 into F2.
