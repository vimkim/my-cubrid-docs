#!/usr/bin/env bash
set -euo pipefail

export CUBRID="/home/vimkim/.cub/install/CBRD-28268-pr-8849/debug_gcc"
export PATH="$CUBRID/bin:$PATH"

probe_dir=$(mktemp -d "${TMPDIR:-/tmp}/pr8849-sbf1.XXXXXX")
trap 'rm -rf "${probe_dir:?}"' EXIT

export CUBRID_DATABASES="$probe_dir/registry"
export CUBRID_CONF_FILE="$probe_dir/cubrid.conf"
export CUBRID_TMP="$probe_dir/tmp"
unset CUBRID_OOS_TRIGGER_THRESHOLD || true
mkdir -p "$CUBRID_DATABASES" "$CUBRID_TMP" "$probe_dir/db"

# Step 1: Create an existing 4K DB with valuable row
printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$probe_dir/db" db4k en_US.utf8 < /dev/null > "$probe_dir/out" 2>&1
csql -S -u dba -c "create table keep_me (a int); insert into keep_me values (777)" db4k < /dev/null > "$probe_dir/out" 2>&1
echo "=== Before createdb -r ==="
ls -la "$probe_dir/db"
cat "$CUBRID_DATABASES/databases.txt"

# Step 2: Configure [common]=8192 (out of range for 4K) and [@db4k]=2000 (in range for 4K: 988..3948)
printf '[common]\noos_trigger_threshold=8192\n[@db4k]\noos_trigger_threshold=2000\n' > "$CUBRID_CONF_FILE"
rc=0
cubrid createdb -r --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$probe_dir/db" db4k en_US.utf8 < /dev/null > "$probe_dir/out" 2>&1 || rc=$?
echo "=== createdb -r rc=$rc ==="
cat "$probe_dir/out"
echo "=== db dir after failed createdb -r ==="
ls -la "$probe_dir/db"
echo "=== Try opening db4k after failed createdb -r ==="
rc_open=0
csql -S -u dba -c "select a from keep_me" db4k < /dev/null > "$probe_dir/open_out" 2>&1 || rc_open=$?
echo "open rc=$rc_open"
cat "$probe_dir/open_out"
