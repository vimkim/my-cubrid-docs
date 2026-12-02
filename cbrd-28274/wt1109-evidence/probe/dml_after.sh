#!/usr/bin/env bash
# Follow-up DML on the redistributed HOME rows that keep VALID_DELID (flag 0xb) in dev_c_compact_nokill, then checkdb.
set -u
R=/home/vimkim/temp/cbrd-28274-r2; W=$R/run/dev_c_compact_nokill; O=$R/out/dev_c_compact_nokill_dml
INST=/home/vimkim/.cub/install/CBRD-28274-r2-develop-repro/debug_gcc_nounit
for v in $(env | sed -n 's/^\(CUBRID[A-Z0-9_]*\)=.*/\1/p'); do unset "$v"; done
export CUBRID=$INST CUBRID_DATABASES=$W/databases CUBRID_TMP=$W/tmp CUBRID_CONF_FILE=$W/cubrid.conf PATH=$INST/bin:/usr/bin:/bin LD_LIBRARY_PATH=$INST/lib
ulimit -c 0; rm -rf "${O:?}"; mkdir -p "$O"; sed -i "s#^error_log=.*#error_log=$O/cub.err#" "$W/cubrid.conf"
run() { local n=$1; shift; echo "### $n: $*" >> "$O/steps.log"; "$@" < /dev/null > "$O/$n.out" 2>&1; echo "$n exit=$?" >> "$O/steps.log"; }
cd "$W/db"
run master_start setsid -w cubrid service start
run server_start setsid -w cubrid server start r1109
run dml csql -C -u dba -i /home/vimkim/temp/cbrd-28274-r2/probe/dml_after.sql r1109
sleep 15
run checkdb cubrid checkdb -C r1109
run server_stop cubrid server stop r1109
run master_stop cubrid service stop
cat "$O/steps.log"
