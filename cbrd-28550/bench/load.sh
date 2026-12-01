#!/usr/bin/env bash
# CBRD-28550: create table t_oos_fetch in the running `oosbench` server with <rows> rows whose BIT VARYING
# payload (<bytes> bytes) is stored in OOS. Each row expands past the one-page (16K) client copy area.
# usage: load.sh [rows] [bytes]
set -euo pipefail
rows=${1:-100}
bytes=${2:-65536}
sql=$(mktemp)
trap 'rm -f "$sql"' EXIT
{
  echo "DROP TABLE IF EXISTS t_oos_fetch;"
  echo "CREATE TABLE t_oos_fetch (id INT PRIMARY KEY, payload BIT VARYING);"
  for i in $(seq 1 "$rows"); do
    printf "INSERT INTO t_oos_fetch VALUES (%d, REPEAT(X'%02X', %d));\n" "$i" $((i % 256)) "$bytes"
  done
  echo "COMMIT;"
  echo "SELECT COUNT(*), SUM(BIT_LENGTH(payload)) FROM t_oos_fetch;"
} > "$sql"
csql -C -u dba -i "$sql" oosbench < /dev/null
