#!/bin/bash
# D4 (candidate R1): a permanent volume with temporary purpose added after the backup, then media recovery.
# Usage: d4_temp_purpose.sh <case> <db> <-u|none>
. "$(dirname "$0")/lib.sh"
setup "$1" "$2"
cubrid addvoldb -S -p temp --db-volume-size=64M "$db" > "$W/add.log" 2>&1 < /dev/null; log "addvoldb -p temp rc=$?"
csql -S -u dba "$db" >> "$W/prep.log" 2>&1 <<'SQL'
insert into t select 1000 + rownum, 'after backup' from db_class a, db_class b, db_class c limit 30000;
SQL
count_rows original
save_logs
log "A/x001 before: $(fp)"
if [ "$3" = "-u" ]; then to_b; opt=-u; else opt=; fi
cat > "$W/r.gdb" <<'G'
set pagination off
run
bt 14
G
run_gdb "$W/r.gdb" "$W/restore.log" "$CUBRID/bin/cub_admin" restoredb $opt -B "$BK" "$db"
grep -E 'exited|Assert|assert|SIGABRT|^#|rror' "$W/restore.log" | cut -c1-220 | head -24
count_rows restored
vols
log "A/x001 after: $(fp)"
