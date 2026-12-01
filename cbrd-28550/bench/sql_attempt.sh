#!/usr/bin/env bash
# CBRD-28550: one retained native-testkit SQL attempt for a testcase group exported from
# cubrid-testcases origin/develop (git archive), following the cubrid-test-sql-run contract.
# usage: sql_attempt.sh <attempt_dir> <group path in cubrid-testcases, e.g. sql/_36_guava/cbrd_26659>
# Run from a shell that already loaded the CUBRID worktree environment (direnv exec <worktree> ...).
set -euo pipefail
A=${1:?attempt dir}
GROUP=${2:?group}
TC_REPO=/home/vimkim/gh/cubrid-testcases/develop
TKF=/home/vimkim/.agents/skills/cubrid-common/scripts/testkit-focused.py
[ ! -e "$A" ] || { echo "attempt exists: $A" >&2; exit 2; }
mkdir -p "$A/home" "$A/conf" "$A/tc"
python3 "$TKF" preflight --suite sql > "$A/preflight.txt" 2>&1
pf () { sed -n "s/^$1=//p" "$A/preflight.txt"; }
TESTKIT=$(pf testkit); ENV_UNSET=$(pf env_unset); JAVA8=$(pf java_home); CJAVA8=$(pf cubrid_java_home)
CJAVA8=${CJAVA8:-$JAVA8}
TC_REV=$(git -C "$TC_REPO" rev-parse origin/develop)
echo "tc_rev=$TC_REV group=$GROUP" > "$A/identity.txt"
git -C "$TC_REPO" archive "$TC_REV" "$GROUP" | tar -x -C "$A/tc"
cp -a "$CUBRID" "$A/cubrid"
cp -a "$CTP_HOME" "$A/CTP"
if [ -d "$A/cubrid/databases" ]; then mv "$A/cubrid/databases" "$A/cubrid/databases.copied"; fi
mkdir -p "$A/cubrid/databases"
python3 "$TKF" quarantine-crash-artifacts --attempt-dir "$A" > "$A/quarantine.txt" 2>&1
python3 "$TKF" prepare-config --suite sql --base-conf "$A/CTP/conf/sql.conf" --output-conf "$A/conf/sql.conf" \
  --scenario "$A/tc/$GROUP" --selection "$A/tc/$GROUP/cases" --output-expected-list "$A/expected-cases.txt" \
  > "$A/prepare-config.txt" 2>&1
set +e
env $(for v in $ENV_UNSET; do printf -- '-u %s ' "$v"; done) \
  CCACHE_DISABLE=1 HOME="$A/home" CUBRID="$A/cubrid" CUBRID_DATABASES="$A/cubrid/databases" \
  CUBRID_TMP="$A/cubrid/tmp" CTP_HOME="$A/CTP" JAVA_HOME="$JAVA8" CUBRID_JAVA_HOME="$CJAVA8" \
  PATH="$A/CTP/bin:$A/CTP/common/script:$A/cubrid/bin:$PATH" \
  LD_LIBRARY_PATH="$A/cubrid/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
  TESTKIT_NATIVE=sql TESTKIT_CONTAIN=1 "$TESTKIT" sql -c "$A/conf/sql.conf" > "$A/run.log" 2>&1
RC=$?
set -e
echo "$RC" > "$A/exit.status"
RES=$(sed -n 's/.*Result Root Dir:[[:space:]]*//p' "$A/run.log" | tail -n 1)
echo "result_dir=$RES" >> "$A/identity.txt"
set +e
python3 "$TKF" verify --suite sql --result-dir "$RES" --expected-list "$A/expected-cases.txt" \
  --run-log "$A/run.log" --runner-exit "$RC" > "$A/verify.txt" 2>&1
echo "verify_rc=$?" >> "$A/verify.txt"
cat "$A/verify.txt"
