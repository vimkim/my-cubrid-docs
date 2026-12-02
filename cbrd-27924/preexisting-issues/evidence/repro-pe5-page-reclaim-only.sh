#!/bin/bash
# PE5: compactdb -S with compactdb_page_reclaim_only=1 or 2 on a fresh database.
# Usage: repro-pe5-page-reclaim-only.sh DBNAME   (CUBRID environment loaded)
DB=${1:?db name}
cubrid deletedb "$DB" >/dev/null 2>&1
cubrid createdb --db-volume-size=64M --log-volume-size=64M "$DB" en_US.utf8 >/dev/null 2>&1 || { echo createdb_failed; exit 9; }
for n in 0 1 2; do
  conf=$PWD/$DB-pe5-$n.conf
  cp "$CUBRID/conf/cubrid.conf" "$conf"; printf '\n[common]\ncompactdb_page_reclaim_only=%s\n' "$n" >> "$conf"
  CUBRID_CONF_FILE=$conf cubrid compactdb -S -v "$DB" > "$DB-pe5-$n.out" 2>&1
  echo "compactdb_page_reclaim_only=$n cubrid_compactdb_rc=$?"; tail -n 2 "$DB-pe5-$n.out"
  # cub_admin is the process that the cubrid front end runs; its exit status shows the signal (139 = SIGSEGV).
  CUBRID_CONF_FILE=$conf cub_admin compactdb -S "$DB" > "$DB-pe5-$n-cub_admin.out" 2>&1
  echo "compactdb_page_reclaim_only=$n cub_admin_rc=$?"
done
cubrid deletedb "$DB"
