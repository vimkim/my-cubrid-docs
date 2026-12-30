#!/bin/bash
# D2: an add-volume that is undone, then a volume with the same volid and file name but another size, all after the
# backup; then restoredb -u. Usage: d2_readd.sh <case> <db> <first size> <second size> [expected rows inserted]
. "$(dirname "$0")/lib.sh"
first=$3 second=$4 rows=$5
setup "$1" "$2"

# first add: die before the system operation commits, with the log on disk
cat > "$W/add1.gdb" <<'G'
set pagination off
set breakpoint pending on
break boot_dbparm_save_volume
run
call (void) logpb_flush_pages_direct (thread_p)
call (void) logpb_flush_header (thread_p)
printf "FIRST ADD killed before commit\n"
kill
G
run_gdb "$W/add1.gdb" "$W/add1.log" "$CUBRID/bin/cub_admin" addvoldb -S -p data --db-volume-size="$first" "$db"
grep -E 'FIRST|rror' "$W/add1.log" | head -3
ls -l "$A" | awk '/_x00/ {print "after first add:", $5, $9}'
count_rows restart_undo
ls -l "$A" | awk '/_x00/ {print "after undo:", $5, $9}'
cubrid addvoldb -S -p data --db-volume-size="$second" "$db" > "$W/add2.log" 2>&1 < /dev/null; log "second addvoldb rc=$?"
ls -l "$A" | awk '/_x00/ {print "after second add:", $5, $9}'
csql -S -u dba "$db" >> "$W/prep.log" 2>&1 <<SQL
insert into t select 1000 + rownum, repeat ('after backup ', 20) from db_class a, db_class b, db_class c, db_class d limit $rows;
SQL
count_rows original
save_logs
log "A/x001 before: $(fp)"
# NO_U=1: restore in place at A; SKIP_VERIFY=1: skip the debug-only header check, as a release build does
opt=-u; if [ -n "${NO_U:-}" ]; then opt=; B=$A; else to_b; fi
cat > "$W/restore.gdb" <<'G'
set pagination off
set breakpoint pending on
break disk_rv_redo_dboutside_newvol
commands
silent
printf "NEWVOL redo volid=%d nsect_total=%d\n", (int) ((DISK_VOLUME_HEADER *) rcv->data)->volid, ((DISK_VOLUME_HEADER *) rcv->data)->nsect_total
continue
end
break fileio_expand_to
commands
silent
printf "EXPAND volid=%d to %d pages\n", (int) vol_id, size_npages
continue
end
G
[ -n "${SKIP_VERIFY:-}" ] && printf 'break disk_verify_volume_header\ncommands\nsilent\nreturn\ncontinue\nend\n' >> "$W/restore.gdb"
echo run >> "$W/restore.gdb"
run_gdb "$W/restore.gdb" "$W/restore.log" "$CUBRID/bin/cub_admin" restoredb $opt -B "$BK" "$db"
grep -E 'NEWVOL redo|EXPAND|exited|Assert|SIGABRT|rror' "$W/restore.log" | head -20
ls -l "$B" | awk '/_x00/ {print "restored:", $5, $9}'
count_rows restored
check_db checkdb_restored
vols
log "A/x001 after: $(fp)"
