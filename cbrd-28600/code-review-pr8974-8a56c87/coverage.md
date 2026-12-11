# Coverage — PR 8974 (engine 8a56c8717501) + PR 5481 (TC d162bbda8693)

| Path / invariant | Primary | Secondary | Verification | Result | Remaining |
|---|---|---|---|---|---|
| `src/storage/catalog_class.c` `catcls_get_or_value_from_buffer`: decode of 1/2/4-byte var-offset catalog rows | engine-core (opus) | engine-boundary (sonnet) | probes on production objects (L4); head gdb probe + TC run (L5) | safe | none |
| Shared Q1: no other server-side reader of a catalog instance row assumes 4-byte | engine-core (opus) | engine-boundary (sonnet) | independent source enumeration (L3), identical site lists | no such reader | none |
| Removed assert is not a corruption detector | engine-core | engine-boundary | exhaustive macro probe (L4) | cleared | none |
| Release build unchanged | engine-core | engine-boundary | preprocessed base/head diff, NDEBUG + debug (L4) | cleared | none |
| Write path: compactdb pass 1 → `object_disk_size` 1-byte offsets → commit → `catcls_update_instance` | engine-core | coordinator | source (L3) + gdb backtrace on head (L5) | confirmed | none |
| Class-record 4-byte-only asserts unreachable by compactdb rows | engine-boundary | engine-core | source (L3) | cleared | none |
| Recovery: heap undo/redo offset-agnostic; no restart-time 4-byte reader | engine-core | — | source (L2) | cleared | none |
| Concurrency | engine-boundary | — | code-based N/A (assert removal only) | N/A | none |
| HA: catalog rows not replicated; applier offset-agnostic; compactdb -S offline | engine-boundary | engine-core | source (L3) | N/A | none |
| CS-mode compactdb reachability | engine-boundary | tc | source only (L2) | informational (E-3/TC-3) | optional base CS run |
| `shell/_06_issues/_26_2h/cbrd_28600/cases/cbrd_28600.sh` rulebook | tc (sonnet) | coordinator (rule texts checked) | manual rulebook review; rules-check PASS (shell skipped) | P3/nits TC-1..TC-8 | title replacement before merge (TC-8) |
| TC robustness (grep patterns, cleanup, abort path) | tc | coordinator | source of csql line-mode output; head run | OK | none |
| TC bug-path adequacy | tc | coordinator | source (L3), CI optdebug pass, head run 6/6, `compactdb -v` shows `_db_domain` rewrite (L5); base = author + Jira + preprocessed assert | adequate | base run not repeated (not required) |

Static check: `cubrid-static-check` 0 new findings (owner engine-core path; nothing to route).
