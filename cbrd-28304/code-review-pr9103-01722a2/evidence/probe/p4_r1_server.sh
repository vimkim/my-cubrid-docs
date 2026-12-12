#!/bin/bash
# P4 (R-1/H-1): original runs in server mode, addvoldb -C commits (log flushed), cub_server is kill -9'd
# (is_shutdown=0, chkpt before NEWVOL). restoredb -u is killed after media recovery at the deferred checkpoint;
# then a normal start (SA, gdb-traced) shows whether NEWVOL redo formats the old path A.
set -u
. <run>/probe/env.sh
W=$1; db=db28304s; A=$W/vol_a; B=$W/vol_b; BK=$W/bk; S=$W/saved
mkdir -p $CUBRID_DATABASES; touch $CUBRID_DATABASES/databases.txt
sed -i "/^$db[[:space:]]/d" $CUBRID_DATABASES/databases.txt
rm -rf "${W:?}"; mkdir -p $A $BK $S; cd $W
log(){ echo "== $*"; }
(cd $A && cubrid createdb --db-volume-size=20M --log-volume-size=20M $db en_US > $W/createdb.log 2>&1 < /dev/null); log createdb rc=$?
cubrid server start $db > $W/start0.log 2>&1 < /dev/null; log "server start rc=$?"
csql -u dba $db > $W/prep.log 2>&1 <<'SQL'
create table t (id int primary key, v varchar(200));
insert into t select rownum, 'before backup' from db_class a, db_class b limit 1000;
SQL
cubrid backupdb -C -D $BK $db > $W/backup.log 2>&1 < /dev/null; log backupdb rc=$?
cubrid addvoldb -C -F $A -p data --db-volume-size=20M $db > $W/addvol.log 2>&1 < /dev/null; log addvoldb rc=$?
csql -u dba $db >> $W/prep.log 2>&1 <<'SQL'
insert into t select 1000 + rownum, 'after backup' from db_class a, db_class b, db_class c limit 30000;
SQL
csql -u dba $db -c "select count(*) from t" < /dev/null 2>&1 | grep -E '^\s+[0-9]+'
SPID=$(pgrep -u "$USER" -f "^cub_server $db\$" | head -1); ps -p "$SPID" -o pid,cmd; kill -9 "$SPID"; log "killed cub_server $SPID"; sleep 3; pgrep -u "$USER" -fa "cub_server $db" && log "SERVER RESTARTED - abort" && exit 3; . /dev/null
ls -la $A | grep -E '_x0'
cp -p $A/${db}_lg* $A/${db}_bkvinf $S/
sed -i "/^$db[[:space:]]/s|$A|$B|g" $CUBRID_DATABASES/databases.txt
rm -rf $B; mkdir -p $B; cp -p $S/* $B/
SENT() { echo "A/x001 inode/mtime/md5: $(stat -c '%i %Y' $A/${db}_x001 2>&1) $(md5sum < $A/${db}_x001 2>/dev/null | cut -c1-12)"; }
log "before restore: $(SENT)"
cat > $W/gdb.cmd <<'G'
set pagination off
set breakpoint pending on
break disk_rv_redo_dboutside_newvol
commands
silent
printf "RESTORE NEWVOL redo\n"
continue
end
break log_recovery_relocate_volume_label
commands
silent
printf "RESTORE relocate %s\n", logged_label
continue
end
break log_run_deferred_restart_checkpoint
run
printf "deferred=%d\n", (int) (bool) log_Restart_chkpt_deferred
printf "hdr.chkpt_lsa=%lld|%d is_shutdown=%d is_restore_incomplete=%d\n", log_Gl.hdr.chkpt_lsa.pageid, log_Gl.hdr.chkpt_lsa.offset, log_Gl.hdr.is_shutdown, log_Gl.hdr.is_restore_incomplete
call (void) _exit(9)
G
gdb -batch -x $W/gdb.cmd --args $CUBRID/bin/cub_admin restoredb -u -B $BK $db > $W/gdb_restore.log 2>&1 < /dev/null; log "gdb restore rc=$?"
grep -E 'RESTORE|deferred=|hdr.chkpt_lsa' $W/gdb_restore.log | sort | uniq -c
log "after killed restore: $(SENT)"; ls $B | grep x00
cat > $W/gdb_start.cmd <<'G'
set pagination off
set breakpoint pending on
break disk_rv_redo_dboutside_newvol
commands
silent
printf "START NEWVOL redo label=%s\n", (char *) rcv->data + ((DISK_VOLUME_HEADER *) rcv->data)->offset_to_vol_fullname + offsetof (DISK_VOLUME_HEADER, var_fields)
continue
end
break fileio_format
commands
silent
printf "START fileio_format label=%s volid=%d\n", vol_label_p, vol_id
continue
end
break vacuum_boot
commands
printf "START reached vacuum_boot; stopping\n"
call (void) _exit(7)
end
run
G
timeout 300 gdb -batch -x $W/gdb_start.cmd --args $CUBRID/bin/csql -S -u dba $db -c "select count(*) from t" > $W/gdb_start.log 2>&1 < /dev/null; log "normal start (gdb) rc=$?"
grep -E 'START|exited|rror' $W/gdb_start.log | grep -v 'Error in sourced' | head -20
log "after normal start: $(SENT)"; ls -la $A $B | grep x00
