#!/usr/bin/env bash
P=/home/vimkim/temp/cbrd-28274-r2/probe
export INST=/home/vimkim/.cub/install/CBRD-28274-r2-develop-repro/debug_gcc_nounit PORT=41303
G=$P/hdr_develop.gdb
export HDRCHECK=$P/hdr_c.sql PRE_GDB=$G RESTART_GDB=$G AFTER_GDB=$G POST_SLEEP=5
# control 1: same as dev_c_compact, clean shutdown instead of kill -9 -> on-disk header of the redistributed HOME rows
NO_KILL=1 MID_SA_CMD="cubrid compactdb -S -v r1109 dba.t dba.t__p__p0" $P/crash_case.sh dev_c_compact_nokill $P/c_compact_setup.sql $P/reorg.sql $P/check_c.sql
# control 2: no compactdb (rows stay HOME in the old representation) -> kill -9 must recover
$P/crash_case.sh dev_c_nocompact $P/c_compact_setup.sql $P/reorg.sql $P/check_c.sql
echo ALL_DONE
