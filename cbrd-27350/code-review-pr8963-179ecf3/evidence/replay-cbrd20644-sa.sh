#!/usr/bin/env bash
# Direct SA-mode replay of the data steps of shell/_06_issues/_17_1h/cbrd_20644 on a disposable
# copy of the review install, to capture the "spacedb -p" file rows that its analyze_result reads.
# Usage (from the review worktree): direnv exec . bash replay-cbrd20644-sa.sh
set -euo pipefail
D="$HOME/tk/r8963-direct"
TC=/home/vimkim/gh/cubrid-testcases-private-ex/CBRD-27350/shell/_06_issues/_17_1h/cbrd_20644/cases
EVID=/home/vimkim/.local/state/cubrid-code-review/runs/pr-8963-179ecf35a1/evidence
if [ -e "$D" ]; then echo "exists: $D" >&2; exit 2; fi
mkdir -p "$D"
cp -a "$CUBRID" "$D/cubrid"
rm -rf "${D:?}/cubrid/databases"; mkdir -p "$D/cubrid/databases" "$D/cubrid/tmp" "$D/work/db"
echo "enable_string_compression=no" >> "$D/cubrid/conf/cubrid.conf"
cp "$TC/insert.sql" "$D/work/insert.sql"
unset CUBRID_BROKER_CONF_FILE CUBRID_BUILD_DIR CUBRID_CONF_FILE CUBRID_CUBRID_PORT_ID CUBRID_RUNTIME_READY
export CUBRID="$D/cubrid" CUBRID_DATABASES="$D/cubrid/databases" CUBRID_TMP="$D/cubrid/tmp"
export PATH="$D/cubrid/bin:$PATH" LD_LIBRARY_PATH="$D/cubrid/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
cd "$D/work/db"
{
  echo "cubrid_rel: $(cubrid_rel | tr '\n' ' ')"
  echo "tc_head: $(git -C /home/vimkim/gh/cubrid-testcases-private-ex/CBRD-27350 rev-parse HEAD)"
  cubrid createdb db20644 en_US < /dev/null
  csql -u dba -S -i ../insert.sql db20644 > ../insert.log 2>&1; echo "insert exit=$?"; tail -2 ../insert.log
  for args in "-p" "-s -p" "--size-unit=PAGE -p" "--size-unit=PAGE -s -p"; do
    echo "===== cubrid spacedb -S $args db20644"
    cubrid spacedb -S $args db20644 < /dev/null
  done
  cubrid deletedb db20644 < /dev/null
} > "$EVID/replay-cbrd20644-sa.txt" 2>&1
echo done
