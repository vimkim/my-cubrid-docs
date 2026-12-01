#!/usr/bin/env bash
# CBRD-28550: one retained native-testkit shell attempt over OOS shell cases exported from
# cubrid-testcases-private-ex origin/develop (git archive of the case directories only), following the
# cubrid-test-shell-run contract. The exported partial corpus is made read-only.
# usage: shell_attempt.sh <attempt_dir> <case dir in private-ex>...
#   e.g. shell/_06_issues/_26_2h/cbrd_28166
# Run from the CUBRID worktree with its environment loaded (direnv exec . ...).
set -euo pipefail
A=${1:?attempt dir}
shift
[ "$#" -gt 0 ] || { echo "case dirs required" >&2; exit 2; }
TC_REPO=/home/vimkim/gh/cubrid-testcases-private-ex/develop
TKF=/home/vimkim/.agents/skills/cubrid-common/scripts/testkit-focused.py
[ ! -e "$A" ] || { echo "attempt exists: $A" >&2; exit 2; }
mkdir -p "$A/home" "$A/conf" "$A/tc"
TC_REV=$(git -C "$TC_REPO" rev-parse origin/develop)
echo "tc_rev=$TC_REV cases=$*" > "$A/identity.txt"
git -C "$TC_REPO" archive "$TC_REV" "$@" | tar -x -C "$A/tc"
chmod -R a-w "$A/tc/shell"
python3 "$TKF" preflight --suite shell --selection "$A/tc/shell" > "$A/preflight.txt" 2>&1
pf () { sed -n "s/^$1=//p" "$A/preflight.txt"; }
TESTKIT=$(pf testkit); ENV_UNSET=$(pf env_unset); JAVA8=$(pf java_home); CJAVA8=$(pf cubrid_java_home)
CJAVA8=${CJAVA8:-$JAVA8}
cp -a "$CUBRID" "$A/cubrid"
cp -a "$CTP_HOME" "$A/CTP"
rm -rf "${A:?}/CTP/result"
if [ -d "$A/cubrid/databases" ]; then mv "$A/cubrid/databases" "$A/cubrid/databases.copied"; fi
mkdir -p "$A/cubrid/databases"
python3 "$TKF" quarantine-crash-artifacts --attempt-dir "$A" > "$A/quarantine.txt" 2>&1
python3 "$TKF" prepare-config --suite shell --base-conf "$A/CTP/conf/shell_ci.conf" --output-conf "$A/conf/shell.conf" \
  --scenario "$A/tc/shell" --selection "$A/tc/shell" --output-expected-list "$A/expected-cases.txt" \
  > "$A/prepare-config.txt" 2>&1
set +e
env $(for v in $ENV_UNSET; do printf -- '-u %s ' "$v"; done) \
  CCACHE_DISABLE=1 HOME="$A/home" CUBRID="$A/cubrid" CUBRID_DATABASES="$A/cubrid/databases" \
  CUBRID_TMP="$A/cubrid/tmp" CTP_HOME="$A/CTP" JAVA_HOME="$JAVA8" CUBRID_JAVA_HOME="$CJAVA8" \
  PATH="$A/CTP/bin:$A/CTP/common/script:$A/cubrid/bin:$PATH" \
  LD_LIBRARY_PATH="$A/cubrid/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
  TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1 "$TESTKIT" shell -c "$A/conf/shell.conf" > "$A/run.log" 2>&1
RC=$?
set -e
echo "$RC" > "$A/exit.status"
RES="$A/CTP/result/shell/current_runtime_logs"
set +e
python3 "$TKF" verify --suite shell --result-dir "$RES" --expected-list "$A/expected-cases.txt" \
  --run-log "$A/run.log" --runner-exit "$RC" > "$A/verify.txt" 2>&1
echo "verify_rc=$?" >> "$A/verify.txt"
cat "$A/verify.txt"
