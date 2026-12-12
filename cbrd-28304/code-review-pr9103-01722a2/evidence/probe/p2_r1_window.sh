#!/bin/bash
# P2 (R-1): kill restoredb -u after media recovery cleared is_restore_incomplete but before the deferred
# restart checkpoint, then start normally (SA) and see whether NEWVOL redo touches the old path A.
set -u
. <run>/probe/env.sh
W=$1; db=db28304q; A=$W/vol_a; B=$W/vol_b; BK=$W/bk; S=$W/saved
mkdir -p $CUBRID_DATABASES; touch $CUBRID_DATABASES/databases.txt
sed -i "/^$db[[:space:]]/d" $CUBRID_DATABASES/databases.txt
rm -rf "${W:?}"; mkdir -p $A $BK $S; cd $W
log(){ echo "== $*"; }
(cd $A && cubrid createdb --db-volume-size=20M --log-volume-size=20M $db en_US > $W/createdb.log 2>&1); log createdb rc=$?
csql -S -u dba $db > $W/prep.log 2>&1 <<'SQL'
create table t (id int primary key, v varchar(200));
insert into t select rownum, 'before backup' from db_class a, db_class b limit 1000;
SQL
cubrid backupdb -S -D $BK $db > $W/backup.log 2>&1; log backupdb rc=$?
cubrid addvoldb -S -F $A -p data --db-volume-size=20M $db > $W/addvol.log 2>&1; log addvoldb rc=$?
csql -S -u dba $db >> $W/prep.log 2>&1 <<'SQL'
insert into t select 1000 + rownum, 'after backup' from db_class a, db_class b, db_class c limit 30000;
SQL
cp -p $A/${db}_lg* $A/${db}_bkvinf $S/
sed -i "/^$db[[:space:]]/s|$A|$B|g" $CUBRID_DATABASES/databases.txt
rm -rf $B; mkdir -p $B; cp -p $S/* $B/
SENT() { echo "A/x001 inode/mtime/md5: $(stat -c '%i %Y' $A/${db}_x001) $(md5sum < $A/${db}_x001 | cut -c1-12)"; }
log "before restore: $(SENT)"
cat > $W/gdb.cmd <<'G'
set pagination off
set breakpoint pending on
break log_run_deferred_restart_checkpoint
run
printf "deferred=%d\n", log_Restart_chkpt_deferred
printf "hdr.chkpt_lsa=%lld|%d is_shutdown=%d is_restore_incomplete=%d\n", log_Gl.hdr.chkpt_lsa.pageid, log_Gl.hdr.chkpt_lsa.offset, log_Gl.hdr.is_shutdown, log_Gl.hdr.is_restore_incomplete
call (void) _exit(9)
G
gdb -batch -x $W/gdb.cmd --args $CUBRID/bin/cub_admin restoredb -u -B $BK $db > $W/gdb_restore.log 2>&1; log "gdb restore rc=$?"
grep -E 'deferred=|hdr.chkpt_lsa|Breakpoint 1,|exited' $W/gdb_restore.log
# volume-creation LSA for reference
cubrid diagdb -S -d 9 $db 2>/dev/null | grep -m3 -n "RVDK_NEWVOL" > $W/newvol_lsa.txt 2>&1 || true
log "after killed restore: $(SENT)"; ls $B
# normal start (SA) -> restart recovery with relocation off
csql -S -u dba $db -c "select count(*) from t" > $W/start_after_kill.log 2>&1; log "normal start rc=$?"; grep -E '^\s+[0-9]+|ERROR|rror' $W/start_after_kill.log | head -5
log "after normal start: $(SENT)"
cubrid spacedb -S $db 2>&1 | grep _x00
cat $B/${db}_vinf
grep -rh "x001" $W/*.err $B/*.err 2>/dev/null | head; ls $CUBRID/log/server 2>/dev/null | tail -3
