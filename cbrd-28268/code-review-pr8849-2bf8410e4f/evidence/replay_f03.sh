#!/usr/bin/env bash
set -euo pipefail

export CUBRID="/home/vimkim/.cub/install/CBRD-28268-pr-8849/debug_gcc"
export PATH="$CUBRID/bin:$PATH"

d=$(mktemp -d "${TMPDIR:-/tmp}/pr8849-f03.XXXXXX")
trap 'rm -rf "${d:?}"' EXIT

export CUBRID_DATABASES="$d/reg"
export CUBRID_CONF_FILE="$d/cubrid.conf"
export CUBRID_TMP="$d/tmp"
unset CUBRID_OOS_TRIGGER_THRESHOLD || true
mkdir -p "$CUBRID_DATABASES" "$CUBRID_TMP" "$d/db"

printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$d/db" mydb en_US.utf8 < /dev/null > "$d/out" 2>&1
csql -S -u dba -c "create table t_f03 (a int); insert into t_f03 values (123)" mydb < /dev/null > "$d/out" 2>&1

printf '[common]\noos_trigger_threshold=0\n[@mydb]\nindex_scan_oid_buffer_size=256K\n' > "$CUBRID_CONF_FILE"
rc=0
cubrid createdb -r --db-volume-size=20M --log-volume-size=20M --db-page-size=16K --log-page-size=16K -F "$d/db" mydb en_US.utf8 < /dev/null > "$d/out" 2>&1 || rc=$?
echo "F-03 createdb -r 4K->16K with [@mydb] index_scan_oid_buffer_size=256K rc=$rc"
cat "$d/out"
echo "db dir after failed createdb -r:"
ls -la "$d/db"
