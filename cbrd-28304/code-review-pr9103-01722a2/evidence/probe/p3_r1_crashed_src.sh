#!/bin/bash
# P3 (R-1/H-1): like P2 but the copied log comes from a crashed original (is_shutdown=0) whose last checkpoint
# precedes the volume add (addvoldb -S killed at log_final after the volume add committed).
set -u
. <run>/probe/env.sh
W=$1; db=db28304r; A=$W/vol_a; B=$W/vol_b; BK=$W/bk; S=$W/saved
mkdir -p $CUBRID_DATABASES; touch $CUBRID_DATABASES/databases.txt
sed -i "/^$db[[:space:]]/d" $CUBRID_DATABASES/databases.txt
rm -rf "${W:?}"; mkdir -p $A $BK $S; cd $W
log(){ echo "== $*"; }
(cd $A && cubrid createdb --db-volume-size=20M --log-volume-size=20M $db en_US > $W/createdb.log 2>&1); log createdb rc=$?
csql -S -u dba $db > $W/prep.log 2>&1 <<'SQL'
create table t (id int primary key, v varchar(2000));
insert into t select rownum, 'before backup' from db_class a, db_class b limit 1000;
SQL
cubrid backupdb -S -D $BK $db > $W/backup.log 2>&1; log backupdb rc=$?
csql -S -u dba $db >> $W/prep.log 2>&1 <<'SQL'
insert into t select 1000 + rownum, 'after backup' from db_class a, db_class b, db_class c limit 30000;
SQL
cat > $W/gdb_crash.cmd <<'G'
set pagination off
set breakpoint pending on
break log_final
ignore 1 1
run
bt 3
printf "orig at log_final: chkpt_lsa=%lld|%d is_shutdown=%d\n", log_Gl.hdr.chkpt_lsa.pageid, log_Gl.hdr.chkpt_lsa.offset, log_Gl.hdr.is_shutdown
call (void) _exit(9)
G
gdb -batch -x $W/gdb_crash.cmd --args $CUBRID/bin/cub_admin addvoldb -S -F $A -p data --db-volume-size=20M $db > $W/gdb_crash.log 2>&1; log "crashed original session rc=$?"
grep -E 'orig at|Breakpoint 1,|exited' $W/gdb_crash.log; ls -la $A | grep -E '_x0|lgar'
[ -f $A/${db}_x001 ] || { log "no x001 auto-added; abort"; exit 2; }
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
printf "RESTORE NEWVOL redo volid=%d\n", ((DISK_VOLUME_HEADER *) rcv->data)->volid
continue
end
break disk_rv_undo_format
commands
printf "RESTORE FORMAT undo label=%s\n", (char *) rcv->data
continue
end
break log_run_deferred_restart_checkpoint
run
printf "deferred=%d\n", log_Restart_chkpt_deferred
printf "hdr.chkpt_lsa=%lld|%d is_shutdown=%d is_restore_incomplete=%d\n", log_Gl.hdr.chkpt_lsa.pageid, log_Gl.hdr.chkpt_lsa.offset, log_Gl.hdr.is_shutdown, log_Gl.hdr.is_restore_incomplete
call (void) _exit(9)
G
gdb -batch -x $W/gdb.cmd --args $CUBRID/bin/cub_admin restoredb -u -B $BK $db > $W/gdb_restore.log 2>&1; log "gdb restore rc=$?"
grep -E 'RESTORE|deferred=|hdr.chkpt_lsa|exited' $W/gdb_restore.log
log "after killed restore: $(SENT)"; ls $B
cat > $W/gdb_start.cmd <<'G'
set pagination off
set breakpoint pending on
break disk_rv_redo_dboutside_newvol
commands
printf "START NEWVOL redo volid=%d mounted_vdes=%d\n", ((DISK_VOLUME_HEADER *) rcv->data)->volid, fileio_get_volume_descriptor (((DISK_VOLUME_HEADER *) rcv->data)->volid)
continue
end
break fileio_format
commands
printf "START fileio_format label=%s volid=%d\n", vol_label_p, vol_id
continue
end
break disk_rv_undo_format
commands
printf "START FORMAT undo label=%s\n", (char *) rcv->data
continue
end
break vacuum_boot
commands
printf "START reached vacuum_boot; stopping\n"
call (void) _exit(7)
end
run
G
timeout 300 gdb -batch -x $W/gdb_start.cmd --args $CUBRID/bin/csql -S -u dba $db -c "select count(*) from t" > $W/gdb_start.log 2>&1 < /dev/null; log "normal start (gdb) rc=$?"; grep -E 'START|Breakpoint [0-9]+,|exited' $W/gdb_start.log | head -20
log "after normal start: $(SENT)"
cubrid spacedb -S $db 2>&1 | grep _x00
