#!/usr/bin/env bash
set -euo pipefail

export CUBRID="/home/vimkim/.cub/install/CBRD-28268-pr-8849/debug_gcc"
export PATH="$CUBRID/bin:$PATH"

d=$(mktemp -d "${TMPDIR:-/tmp}/pr8849-a2.XXXXXX")
trap 'rm -rf "${d:?}"' EXIT

export CUBRID_DATABASES="$d/reg"
export CUBRID_CONF_FILE="$d/cubrid.conf"
export CUBRID_TMP="$d/tmp"
unset CUBRID_OOS_TRIGGER_THRESHOLD || true
mkdir -p "$CUBRID_DATABASES" "$CUBRID_TMP" "$d/db4k" "$d/src16" "$d/dst16"

echo "=== 1. Replay Attempt 1 F-01: [common]=8192 + [@db4k]=2000 on createdb -r --db-page-size=4K ==="
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$d/db4k" db4k en_US.utf8 < /dev/null > "$d/out" 2>&1
csql -S -u dba -c "create table keep_me (a int); insert into keep_me values (777)" db4k < /dev/null > "$d/out" 2>&1

printf '[common]\noos_trigger_threshold=8192\n[@db4k]\noos_trigger_threshold=2000\n' > "$CUBRID_CONF_FILE"
rc=0
cubrid createdb -r --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$d/db4k" db4k en_US.utf8 < /dev/null > "$d/out" 2>&1 || rc=$?
echo "F-01 replay createdb -r rc=$rc"
csql -S -u dba -c "select count(*) from db_class where class_name='keep_me'" db4k < /dev/null > "$d/out" 2>&1 && cat "$d/out"

echo "=== 2. Probe copydb -r src16k dst16k with [@src16k]=8192 [@dst16k]=2000 ==="
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=16K -F "$d/src16" src16k en_US.utf8 < /dev/null > "$d/out" 2>&1
csql -S -u dba -c "create table t_src (a int); insert into t_src values (55)" src16k < /dev/null > "$d/out" 2>&1
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=16K -F "$d/dst16" dst16k en_US.utf8 < /dev/null > "$d/out" 2>&1
csql -S -u dba -c "create table t_dst (a int); insert into t_dst values (100)" dst16k < /dev/null > "$d/out" 2>&1

printf '[common]\noos_trigger_threshold=0\n[@src16k]\noos_trigger_threshold=8192\n[@dst16k]\noos_trigger_threshold=2000\n' > "$CUBRID_CONF_FILE"
rc_c=0
cubrid copydb -r -F "$d/dst16" src16k dst16k < /dev/null > "$d/copy_out" 2>&1 || rc_c=$?
echo "4d404dfcdf copydb -r src16k dst16k rc=$rc_c"
cat "$d/copy_out"
echo "dst16 dir after copydb -r:"
ls -la "$d/dst16"
echo "Try opening dst16k with [common]=0:"
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
rc_o=0
csql -S -u dba -c "select a from t_dst" dst16k < /dev/null > "$d/open_out" 2>&1 || rc_o=$?
echo "open dst16k rc=$rc_o"
cat "$d/open_out"

echo "=== 3. Probe deletedb with [@db4k]=3949 (out-of-range for 4K) ==="
printf '[common]\noos_trigger_threshold=0\n[@db4k]\noos_trigger_threshold=3949\n' > "$CUBRID_CONF_FILE"
rc_d=0
cubrid deletedb db4k < /dev/null > "$d/del_out" 2>&1 || rc_d=$?
echo "deletedb rc=$rc_d"
cat "$d/del_out"
