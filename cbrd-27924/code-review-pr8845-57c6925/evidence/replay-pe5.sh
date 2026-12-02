#!/bin/bash
# PE5 replay: compactdb_page_reclaim_only=2 on a fresh DB at the head install
export CUBRID_DATABASES=<scratchpad>/dbs-c57 CUBRID_TMP=/run/user/1000/rv8845c/coord
W=~/.local/state/cubrid-code-review/runs/pr-8845-57c6925c23/coordinator/env.sh; DB=rvc57pe5
cd $CUBRID_DATABASES
$W cubrid deletedb $DB >/dev/null 2>&1
$W cubrid createdb --db-volume-size=64M --log-volume-size=64M $DB en_US.utf8 >/dev/null 2>&1; echo createdb_rc=$?
$W cubrid_rel | grep -o '(11[^)]*)'
for n in 2 1; do
  cp <scratchpad>/inst-57c6925/conf/cubrid.conf <scratchpad>/dbs-c57/pe5-$n.conf; printf "\n[common]\ncompactdb_page_reclaim_only=$n\n" >> <scratchpad>/dbs-c57/pe5-$n.conf
  CUBRID_CONF_FILE=<scratchpad>/dbs-c57/pe5-$n.conf bash -c "export CUBRID=<scratchpad>/inst-57c6925 PATH=<scratchpad>/inst-57c6925/bin:\$PATH LD_LIBRARY_PATH=<scratchpad>/inst-57c6925/lib JAVA_HOME=~/.local/share/mise/installs/java/temurin-8.0.462+8; cub_admin compactdb -S -v $DB" > pe5-$n.out 2>&1; echo "page_reclaim_only=$n rc=$?"; tail -2 pe5-$n.out
done
$W cubrid deletedb $DB; echo deletedb_rc=$?
