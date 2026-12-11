Probe: TRANSIENT_DELETED LOB entry survives statement (partial) rollback; COMMIT deletes the committed file.
Install: /home/vimkim/.cub/install/develop/debug_gcc = CUBRID 11.5.0.2704-cc94778 debug (Oct 20 2026). SA mode, scratch DB.
cc94778..bb59e59b diff of transaction_transient.cpp/lob_locator.cpp touches only key validation, not the TD rollback branch (base line 452 identical).
Commands: csql -S --no-auto-commit -i p1.sql; csql -S --no-auto-commit -e -i p2.sql; csql -S -i p3.sql  (see probe-develop.txt)
Expected: (1,X'aa'),(2,X'bb') after failed UPDATE + COMMIT. Actual: ERROR External file ".../ces_129/dba.t...2533" was not found; lob dir empty after p2.
Head build not available (no compile allowed) -> head not replayed; head code for tx_lob_locator_clear unchanged (diff only adds xtx_has_lob_locator).
Existing issue: CBRD-28725 [Develop/Unresolved] matches this mechanism (LOB_TRANSIENT_DELETED survives savepoint rollback).
