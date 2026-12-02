#!/usr/bin/env bash
# Round 2 (do not edit probe files while this runs). Ports 41371 (develop) / 41372 (11.4).
P=/home/vimkim/temp/cbrd-28274-r2/probe
DEV=/home/vimkim/.cub/install/CBRD-28274-r2-develop-repro/debug_gcc_nounit
R114=/home/vimkim/.cub/install/CBRD-28274-d2b-114-repro/debug_gcc
# develop: DROP route (11.4 F1 shape) -- CHAR is variable on develop, so no REC_BIGONE expected
INST=$DEV PORT=41371 HDRCHECK=$P/hdr.sql PRE_GDB=$P/hdr_develop.gdb RESTART_GDB=$P/hdr_develop.gdb AFTER_GDB=$P/hdr_develop.gdb POST_SLEEP=5 \
  $P/crash_case.sh dev_a_drop $P/a_drop_setup.sql $P/reorg.sql $P/check_small.sql
# develop: FORCE_INLINE incompressible 17000B value -> bigone guard rejects the INSERT
INST=$DEV PORT=41371 HDRCHECK=$P/hdr.sql PRE_GDB=$P/hdr_develop.gdb RESTART_GDB=$P/hdr_develop.gdb AFTER_GDB=$P/hdr_develop.gdb POST_SLEEP=5 \
  $P/crash_case.sh dev_b_oos $P/b_oos_setup.sql $P/reorg.sql $P/check_b.sql
# develop D-2b: compactdb REC_BIGONE (INSID flag, ALL_VISIBLE) -> ALTER CHANGE v bigint (in-place, HOME keeps INSID flag) -> REORGANIZE + filler -> vacuum passes -> kill -9
INST=$DEV PORT=41371 HDRCHECK=$P/hdr_d2.sql PRE_GDB=$P/hdr_develop.gdb RESTART_GDB=$P/hdr_develop.gdb AFTER_GDB=$P/hdr_develop.gdb POST_SLEEP=15 \
  MID_SA_CMD="cubrid compactdb -S -v r1109 dba.t dba.t__p__p0" MID_SQL=$P/d2_change.sql CRASH_SLEEP=20 \
  $P/crash_case.sh dev_d2_compact_change $P/d2_compact_setup.sql $P/d_reorg_fill.sql $P/check_d2.sql
# release/11.4 D-2b: CHAR(17000) REC_BIGONE vacuumed -> ALTER CHANGE c int (HOME, INSID flag) -> REORGANIZE + filler -> kill -9
INST=$R114 PORT=41372 HDRCHECK=$P/hdr.sql PRE_GDB=$P/hdr_114.gdb RESTART_GDB=$P/hdr_114.gdb AFTER_GDB=$P/hdr_114.gdb POST_SLEEP=15 \
  PRESLEEP=20 MID_SQL=$P/d_change.sql CRASH_SLEEP=20 \
  $P/crash_case.sh r114_d $P/d_setup.sql $P/d_reorg_fill.sql $P/check_d.sql
echo ALL_DONE
