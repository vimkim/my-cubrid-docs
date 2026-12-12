#!/bin/bash
# P1: TC scenario in SA mode with PR head debug build. Usage: p1_purpose.sh <workdir>
set -u
. <run>/probe/env.sh
W=$1; db=db28304p; A=$W/vol_a; B=$W/vol_b; BK=$W/bk; S=$W/saved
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
csql -S -u dba $db -c "select count(*) from t" 2>&1 | grep -E '^\s+[0-9]+' ; ls $A
cp -p $A/${db}_lg* $A/${db}_bkvinf $S/; cp -p $A/${db}_x001 $W/x001.orig; stat -c '%i %Y' $A/${db}_x001 > $W/x001.stat
sed -i "/^$db[[:space:]]/s|$A|$B|g" $CUBRID_DATABASES/databases.txt; grep "^$db" $CUBRID_DATABASES/databases.txt
# scenario 1: A remains
rm -rf $B; mkdir -p $B; cp -p $S/* $B/
cubrid restoredb -u -B $BK $db > $W/restore1.log 2>&1; log "S1 restoredb rc=$?"; tail -3 $W/restore1.log
cmp -s $W/x001.orig $A/${db}_x001 && log "S1 A/x001 unchanged content" || log "S1 A/x001 CHANGED"
stat -c '%i %Y' $A/${db}_x001 | diff -q - $W/x001.stat >/dev/null && log "S1 A/x001 inode/mtime unchanged" || log "S1 A/x001 inode/mtime changed"
ls -la $B; cat $B/${db}_vinf 2>/dev/null
cubrid spacedb -S $db > $W/spacedb1.log 2>&1; log "S1 spacedb rc=$?"; grep -E "_x00" $W/spacedb1.log
csql -S -u dba $db -c "select count(*) from t" 2>&1 | grep -E '^\s+[0-9]+'
cat $B/${db}_vinf 2>/dev/null
cmp -s $W/x001.orig $A/${db}_x001 && log "S1 after start A/x001 unchanged" || log "S1 after start A/x001 CHANGED"
mv $A $A.gone
csql -S -u dba $db -c "select count(*) from t" > $W/s1_gone.log 2>&1; log "S1 A gone csql rc=$?"; grep -E '^\s+[0-9]+|ERROR' $W/s1_gone.log
# scenario 2: A gone
rm -rf $B; mkdir -p $B; cp -p $S/* $B/
cubrid restoredb -u -B $BK $db > $W/restore2.log 2>&1; log "S2 restoredb rc=$?"; tail -3 $W/restore2.log
ls $B; [ -e $A ] && log "S2 A recreated!" || log "S2 A absent"
csql -S -u dba $db -c "select count(*) from t" > $W/s2.log 2>&1; log "S2 csql rc=$?"; grep -E '^\s+[0-9]+|ERROR' $W/s2.log
cubrid spacedb -S $db 2>&1 | grep -E "_x00"
