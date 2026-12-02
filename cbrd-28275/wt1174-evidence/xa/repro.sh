#!/bin/bash
# WT-1174 concern (2): in-doubt XA branch across a stand-alone (SA) boot, which runs xvacuum.
# Run from the probe worktree: direnv exec /home/vimkim/gh/cb/CBRD-28275-probe bash repro.sh <outdir> <step...>
set -u
OUT=${1:?outdir}; shift
CLS=/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-28275/11a03683-3d88-4594-a90e-4faf824110a7/scratchpad/cls
JAR=/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-28275/11a03683-3d88-4594-a90e-4faf824110a7/scratchpad/cubrid_jdbc.jar
DB=xadb; PORT=41101
mkdir -p "$OUT"
run() { # name cmd...
  local n=$1; shift
  echo "+ $*" > "$OUT/$n.out"
  setsid -w timeout 600 "$@" </dev/null >>"$OUT/$n.out" 2>&1
  local rc=$?; echo "$n exit=$rc" | tee -a "$OUT/steps.txt"
}
for step in "$@"; do
  case $step in
    create) mkdir -p "$CUBRID_DATABASES/$DB"; (cd "$CUBRID_DATABASES/$DB" && run createdb cubrid createdb --db-volume-size=64M --log-volume-size=64M $DB en_US.utf8) ;;
    start) run server_start cubrid server start $DB; run broker_start cubrid broker start ;;
    setup) run setup java -cp "$CLS:$JAR" XaProbe $PORT $DB setup ;;
    prepare) run prepare java -cp "$CLS:$JAR" XaProbe $PORT $DB prepare ;;
    tranlist) run tranlist cubrid tranlist -s $DB ;;
    stop) run broker_stop cubrid broker stop; run server_stop cubrid server stop $DB ;;
    sa_checkdb) run sa_checkdb cubrid checkdb -S $DB ;;
    sa_csql) run sa_csql csql -S -u dba -c "select a, b, length(c) from t order by a" $DB ;;
    select) run select java -cp "$CLS:$JAR" XaProbe $PORT $DB select ;;
    rollback) run recover_rollback java -cp "$CLS:$JAR" XaProbe $PORT $DB recover-rollback ;;
    commit) run recover_commit java -cp "$CLS:$JAR" XaProbe $PORT $DB recover-commit ;;
    cs_checkdb) run cs_checkdb cubrid checkdb -C $DB ;;
    *) echo "unknown step $step"; exit 2 ;;
  esac
done
