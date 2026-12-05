#!/usr/bin/env bash
# Focused native shell run of one case, per cubrid-common testkit-focused contract.
# Usage: run-shell-case.sh <attempt-name> <absolute-case-dir>
# Must be invoked through: cd <review worktree> && direnv exec . bash run-shell-case.sh ...
set -euo pipefail
NAME="${1:?attempt name}"
SELECTION="${2:?case dir}"
TF=/home/vimkim/.claude/skills/cubrid-common/scripts/testkit-focused.py
TC_ROOT=/home/vimkim/gh/cubrid-testcases-private-ex/CBRD-27350
ATTEMPT_DIR="$HOME/tk/r8963a2-${NAME:?}"
EVID=/home/vimkim/.local/state/cubrid-code-review/runs/pr-8963-179ecf35a1-a2/evidence

if [ -e "$ATTEMPT_DIR" ]; then echo "attempt exists: $ATTEMPT_DIR" >&2; exit 2; fi
mkdir -p "$ATTEMPT_DIR/home" "$ATTEMPT_DIR/conf"

python3 "$TF" preflight --suite shell --selection "$SELECTION" > "$ATTEMPT_DIR/preflight.txt" 2>&1
TESTKIT=$(sed -n 's/^testkit=//p' "$ATTEMPT_DIR/preflight.txt")
ENV_UNSET=$(sed -n 's/^env_unset=//p' "$ATTEMPT_DIR/preflight.txt")
JAVA_HOME_8=$(sed -n 's/^java_home=//p' "$ATTEMPT_DIR/preflight.txt")
CUBRID_JAVA_HOME_8=$(sed -n 's/^cubrid_java_home=//p' "$ATTEMPT_DIR/preflight.txt")
CUBRID_JAVA_HOME_8="${CUBRID_JAVA_HOME_8:-$JAVA_HOME_8}"
: "${TESTKIT:?}" "${JAVA_HOME_8:?}"

cp -a "$CUBRID" "$ATTEMPT_DIR/cubrid"
cp -a "$CTP_HOME" "$ATTEMPT_DIR/CTP"
if [ -d "$ATTEMPT_DIR/cubrid/databases" ]; then mv "$ATTEMPT_DIR/cubrid/databases" "$ATTEMPT_DIR/copied-databases"; fi
mkdir -p "$ATTEMPT_DIR/cubrid/databases" "$ATTEMPT_DIR/cubrid/tmp"
python3 "$TF" quarantine-crash-artifacts --attempt-dir "$ATTEMPT_DIR" > "$ATTEMPT_DIR/quarantine.txt" 2>&1
rm -rf "${ATTEMPT_DIR:?}/CTP/result"

python3 "$TF" prepare-config --suite shell \
  --base-conf "$ATTEMPT_DIR/CTP/conf/shell_ci.conf" \
  --output-conf "$ATTEMPT_DIR/conf/shell.conf" \
  --scenario "$TC_ROOT/shell" \
  --selection "$SELECTION" \
  --output-expected-list "$ATTEMPT_DIR/expected-cases.txt" > "$ATTEMPT_DIR/prepare-config.txt" 2>&1

{
  echo "engine_head=$(git -C /home/vimkim/gh/cb/CBRD-27350-pr-8963 rev-parse HEAD)"
  echo "tc_head=$(git -C "$TC_ROOT" rev-parse HEAD) tc_dirty=$(git -C "$TC_ROOT" status --porcelain | wc -l)"
  echo "selection=$SELECTION"
} > "$ATTEMPT_DIR/identity.txt"

set +e
env $(for v in $ENV_UNSET; do printf -- '-u %s ' "$v"; done) \
  CCACHE_DISABLE=1 \
  HOME="$ATTEMPT_DIR/home" \
  CUBRID="$ATTEMPT_DIR/cubrid" \
  CUBRID_DATABASES="$ATTEMPT_DIR/cubrid/databases" \
  CUBRID_TMP="$ATTEMPT_DIR/cubrid/tmp" \
  CTP_HOME="$ATTEMPT_DIR/CTP" \
  JAVA_HOME="$JAVA_HOME_8" \
  CUBRID_JAVA_HOME="$CUBRID_JAVA_HOME_8" \
  PATH="$ATTEMPT_DIR/CTP/bin:$ATTEMPT_DIR/CTP/common/script:$ATTEMPT_DIR/cubrid/bin:$PATH" \
  LD_LIBRARY_PATH="$ATTEMPT_DIR/cubrid/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
  TESTKIT_NATIVE=shell \
  TESTKIT_CONTAIN=1 \
  "$TESTKIT" shell -c "$ATTEMPT_DIR/conf/shell.conf" \
  > "$ATTEMPT_DIR/run.log" 2>&1
RUNNER_EXIT=$?
set -e
echo "$RUNNER_EXIT" > "$ATTEMPT_DIR/exit.status"

set +e
python3 "$TF" verify --suite shell \
  --result-dir "$ATTEMPT_DIR/CTP/result/shell/current_runtime_logs" \
  --expected-list "$ATTEMPT_DIR/expected-cases.txt" \
  --run-log "$ATTEMPT_DIR/run.log" \
  --runner-exit "$RUNNER_EXIT" > "$ATTEMPT_DIR/verify.txt" 2>&1
VERIFY_EXIT=$?
set -e
echo "runner_exit=$RUNNER_EXIT verify_exit=$VERIFY_EXIT attempt=$ATTEMPT_DIR"
cp "$ATTEMPT_DIR/verify.txt" "$EVID/shell-${NAME}-verify.txt"
cp "$ATTEMPT_DIR/identity.txt" "$EVID/shell-${NAME}-identity.txt"
