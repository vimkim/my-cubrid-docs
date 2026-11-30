#!/usr/bin/env bash
set -euo pipefail

export CUBRID="/home/vimkim/.cub/install/CBRD-28268-pr-8849/debug_gcc"
export PATH="$CUBRID/bin:$PATH"

d=$(mktemp -d "${TMPDIR:-/tmp}/pr8849-a4.XXXXXX")
trap 'rm -rf "${d:?}"' EXIT

export CUBRID_DATABASES="$d/reg"
export CUBRID_CONF_FILE="$d/cubrid.conf"
export CUBRID_TMP="$d/tmp"
unset CUBRID_OOS_TRIGGER_THRESHOLD || true
mkdir -p "$CUBRID_DATABASES" "$CUBRID_TMP" "$d/f03" "$d/db4k" "$d/src16" "$d/dst16" "$d/src4" "$d/dst4"

echo "=== 1. F-03 fix check (4K -> 16K): createdb -r with [@mydb] index_scan_oid_buffer_size=256K ==="
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$d/f03" mydb en_US.utf8 < /dev/null > "$d/out" 2>&1
printf '[common]\noos_trigger_threshold=0\n[@mydb]\nindex_scan_oid_buffer_size=256K\n' > "$CUBRID_CONF_FILE"
cubrid createdb -r --db-volume-size=20M --log-volume-size=20M --db-page-size=16K --log-page-size=16K -F "$d/f03" mydb en_US.utf8 < /dev/null > "$d/out" 2>&1
echo "F-03 4K->16K createdb -r rc=$?"
csql -S -u dba -c "select count(*) from db_root" mydb < /dev/null > "$d/out" 2>&1 && cat "$d/out"

echo "=== 2. F-03 pre-removal protection check (16K -> 4K): createdb -r with [@mydb] index_scan_oid_buffer_size=256K ==="
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
csql -S -u dba -c "create table t_f03 (a int); insert into t_f03 values (16)" mydb < /dev/null > "$d/out" 2>&1
printf '[common]\noos_trigger_threshold=0\n[@mydb]\nindex_scan_oid_buffer_size=256K\n' > "$CUBRID_CONF_FILE"
rc=0
cubrid createdb -r --db-volume-size=20M --log-volume-size=20M --db-page-size=4K --log-page-size=4K -F "$d/f03" mydb en_US.utf8 < /dev/null > "$d/out" 2>&1 || rc=$?
echo "F-03 16K->4K createdb -r rc=$rc"
cat "$d/out"
[ "$rc" -ne 0 ] && [ "$rc" -lt 128 ]
grep -qi 'index_scan_oid_buffer_size' "$d/out"
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
csql -S -u dba -c "select a from t_f03" mydb < /dev/null > "$d/out" 2>&1 && cat "$d/out"

echo "=== 3. F-01 preservation: [common]=8192 + [@db4k]=2000 on createdb -r --db-page-size=4K ==="
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$d/db4k" db4k en_US.utf8 < /dev/null > "$d/out" 2>&1
printf '[common]\noos_trigger_threshold=8192\n[@db4k]\noos_trigger_threshold=2000\n' > "$CUBRID_CONF_FILE"
cubrid createdb -r --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$d/db4k" db4k en_US.utf8 < /dev/null > "$d/out" 2>&1
echo "F-01 createdb -r rc=$?"
csql -S -u dba -c "select count(*) from db_root" db4k < /dev/null > "$d/out" 2>&1 && cat "$d/out"

echo "=== 4a. F-02 preservation (16K): copydb -r src16k dst16k with [@src16k]=8192 [@dst16k]=2000 ==="
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=16K -F "$d/src16" src16k en_US.utf8 < /dev/null > "$d/out" 2>&1
csql -S -u dba -c "create table t16 (a int); insert into t16 values (55)" src16k < /dev/null > "$d/out" 2>&1
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=16K -F "$d/dst16" dst16k en_US.utf8 < /dev/null > "$d/out" 2>&1
printf '[common]\noos_trigger_threshold=0\n[@src16k]\noos_trigger_threshold=8192\n[@dst16k]\noos_trigger_threshold=2000\n' > "$CUBRID_CONF_FILE"
cubrid copydb -r -F "$d/dst16" src16k dst16k < /dev/null > "$d/out" 2>&1
echo "F-02 16K copydb -r rc=$?"
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
csql -S -u dba -c "select a from t16" dst16k < /dev/null > "$d/out" 2>&1 && cat "$d/out"

echo "=== 4b. F-02 preservation (4K): copydb -r src4k dst4k with [@src4k]=2000 [@dst4k]=8192 ==="
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$d/src4" src4k en_US.utf8 < /dev/null > "$d/out" 2>&1
csql -S -u dba -c "create table t4 (a int); insert into t4 values (66)" src4k < /dev/null > "$d/out" 2>&1
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$d/dst4" dst4k en_US.utf8 < /dev/null > "$d/out" 2>&1
printf '[common]\noos_trigger_threshold=0\n[@src4k]\noos_trigger_threshold=2000\n[@dst4k]\noos_trigger_threshold=8192\n' > "$CUBRID_CONF_FILE"
cubrid copydb -r -F "$d/dst4" src4k dst4k < /dev/null > "$d/out" 2>&1
echo "F-02 4K copydb -r rc=$?"
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
csql -S -u dba -c "select a from t4" dst4k < /dev/null > "$d/out" 2>&1 && cat "$d/out"

echo "=== 5. deletedb with [@db4k]=3949 ==="
printf '[common]\noos_trigger_threshold=0\n[@db4k]\noos_trigger_threshold=3949\n' > "$CUBRID_CONF_FILE"
cubrid deletedb db4k < /dev/null > "$d/out" 2>&1
echo "deletedb rc=$?"
