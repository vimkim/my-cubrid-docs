#!/bin/bash
# matrix.sh <worktree> <label>: serial deferred/after trigger matrix, one scenario per csql session, server check after each
W=$1; L=$2; E=$(dirname $(readlink -f $0)); cd $W || exit 1
D="direnv exec ."
up () { timeout 20 $D cubrid server status </dev/null 2>/dev/null | grep -q "Server testdb"; }
start () { timeout 60 setsid -w $D cubrid server start testdb </dev/null >> $E/matrix-$L-start.out 2>&1; }
up || start
OUT=$E/matrix3-$L.txt; : > $OUT
run () { # name type partitioned trigger-time body
  local n=$1 ty=$2 part=$3 tr=$4 body=$5 lit="CHAR_TO_CFILE('x')" p=""
  [ $ty = INT ] && lit=9
  [ $part = P ] && p="PARTITION BY RANGE (id) (PARTITION p0 VALUES LESS THAN (10), PARTITION p1 VALUES LESS THAN MAXVALUE)"
  local t=m_$n
  printf '%s\n' "DROP TABLE IF EXISTS $t, l_$t;" "CREATE TABLE $t (id INT PRIMARY KEY, v INT, c $ty) $p;" "CREATE TABLE l_$t (id INT, v INT);" \
   "CREATE TRIGGER tr_$t $tr UPDATE ON $t EXECUTE INSERT INTO l_$t VALUES (obj.id, obj.v);" \
   "INSERT INTO $t VALUES (1, 1, $lit), (2, 2, $lit);" "COMMIT;" "${body//@/$t}" "COMMIT;" \
   "SELECT 'T', id, v FROM $t ORDER BY id;" "SELECT 'L', id, v FROM l_$t ORDER BY id, v;" > $E/m_${L}_$n.sql
  timeout 40 $D csql -C -u dba --no-auto-commit -e -i $E/m_${L}_$n.sql testdb </dev/null > $E/m-$L-$n.out 2>&1; local rc=$?
  local s=up; up || { s=SERVER-DOWN; start; }
  printf '%-28s csql=%s server=%s rows=[%s] %s\n' "$n" $rc $s "$(grep -E "^ +'[TL]' +[0-9]" $E/m-$L-$n.out | sed -E "s/ +/ /g; s/^ //" | tr '\n' ';')" "$(grep -E 'Assert|ERROR' $E/m-$L-$n.out | cut -c1-120 | head -1)" | tee -a $OUT
}
run int_np_up2_del INT N DEFERRED "UPDATE @ SET v = v + 1; UPDATE @ SET v = v + 100; DELETE FROM @ WHERE id = 2;"
run cfile_np_up2_del CFILE N DEFERRED "UPDATE @ SET v = v + 1; UPDATE @ SET v = v + 100; DELETE FROM @ WHERE id = 2;"
