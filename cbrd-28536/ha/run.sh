#!/usr/bin/env bash
# usage: TOGGLE=0|1 SERIAL_INLINE=0|1 run.sh RUNNAME  -- fresh HA pair, workload on master, wait for apply, compare
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
RUN=${1:?run name}
"$HERE/setup.sh" >/dev/null 2>&1 || { echo setup failed; exit 1; }
for n in 1 2; do podman exec "cbrd28536-ha$n" bash -c ". /env.sh && cubrid heartbeat start" >/dev/null 2>&1; done
"$HERE/gen.sh" "$HERE/node1/poc"; cp "$HERE/verify.sql" "$HERE/node1/poc/"; cp "$HERE/verify.sql" "$HERE/node2/poc/"
podman exec cbrd28536-ha1 bash -c ". /env.sh && csql -u dba hadb@localhost -i /poc/test.sql > /poc/test.out 2>/dev/null; echo csql_exit=\$?"
echo "master errors: $(grep -c 'ERROR' "$HERE/node1/poc/test.out")"
applied() { podman exec cbrd28536-ha2 bash -c ". /env.sh && cubrid applyinfo -L \$CUBRID_DATABASES/hadb_ha1 -r ha1 -a hadb" 2>&1 | grep -A1 "Delay in Applying" | grep -q "page count *: 0$"; }
for i in $(seq 1 ${WAIT_TICKS:-120}); do applied && break; sleep 10; done
applied && echo "apply: caught up" || echo "apply: NOT caught up after 20 min"
podman exec cbrd28536-ha2 bash -c ". /env.sh && cubrid applyinfo -L \$CUBRID_DATABASES/hadb_ha1 -r ha1 -a hadb" 2>&1 | grep -E "Fail count|Delayed log page"
"$HERE/verify-node.sh" 1 > "$HERE/node1/poc/verify.out"; "$HERE/verify-node.sh" 2 > "$HERE/node2/poc/verify.out"
diff "$HERE/node1/poc/verify.out" "$HERE/node2/poc/verify.out" >/dev/null && echo "verify: master == slave" || echo "verify: DIFFER"
A="$HERE/node2/CUBRID/log/hadb@localhost_applylogdb_hadb_ha1.err"
echo "applier ERROR lines: $(grep -c ' - ERROR' "$A")"; grep -A1 ' - ERROR' "$A" | grep -v -E '^Time|^--' | sort | uniq -c | head -5
for n in 1 2; do podman exec "cbrd28536-ha$n" bash -c ". /env.sh && cubrid checkdb hadb >/poc/checkdb.out 2>&1; echo node$n checkdb_exit=\$?"; done
for n in 1 2; do echo "node$n detector: non-root BIGONE=$(grep -c ' BIGONE\]' "$HERE/node$n/poc/bigone.log" 2>/dev/null) MVCC-BIGONE non-root=$(grep 'MVCC-BIGONE' "$HERE/node$n/poc/bigone.log" 2>/dev/null | grep -vc 'root=1')"; done
mkdir -p "$HERE/$RUN"; for n in 1 2; do rm -rf "${HERE:?}/${RUN:?}/node$n-poc" "${HERE:?}/${RUN:?}/node$n-log"; cp -a "$HERE/node$n/poc" "$HERE/$RUN/node$n-poc"; cp -a "$HERE/node$n/CUBRID/log" "$HERE/$RUN/node$n-log"; done
