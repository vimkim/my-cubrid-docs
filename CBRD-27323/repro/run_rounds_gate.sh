#!/usr/bin/env bash
# usage: run_rounds_gate.sh <evidence_dir> <N> <max_rounds> <tag>
# All N children block on opening a FIFO for read; the parent opens+closes the write end once
# after all are spawned, so every child starts csql at the same instant.
E=$1; N=$2; R=$3; TAG=$4
SP=$(cat "$E/server.pid")
OUT="$E/rounds-$TAG"; mkdir -p "$OUT"
LOG="$E/rounds-$TAG.log"
echo "start $(date -Is) N=$N R=$R server=$SP (gated)" >> "$LOG"
for r in $(seq 1 "$R"); do
  RD="$OUT/r$r"; mkdir -p "$RD"; : > "$RD/pids"
  GATE="$RD/gate"; mkfifo "$GATE"
  for i in $(seq 1 "$N"); do
    bash -c 'cat "$1" >/dev/null; exec timeout 900 csql -u dba ttdb -c "insert into ttbl values ('"'"'a'"'"')"' _ "$GATE" </dev/null >"$RD/c$i.out" 2>&1 &
    echo "$! $i" >> "$RD/pids"
  done
  sleep 2
  t0=$(date +%s.%N)
  exec 3>"$GATE"; exec 3>&-
  fail=0; ok=0
  while read -r pid i; do
    wait "$pid"; rc=$?
    echo "$i $rc" >> "$RD/rc"
    if [ "$rc" -eq 0 ]; then ok=$((ok+1)); else fail=$((fail+1)); fi
  done < "$RD/pids"
  t1=$(date +%s.%N)
  rm -f "$GATE"
  alive=yes; ps -p "$SP" >/dev/null 2>&1 || alive=no
  echo "round $r done $(date -Is) elapsed=$(echo "$t1-$t0"|bc) ok=$ok fail=$fail server_alive=$alive" >> "$LOG"
  if [ "$alive" = no ]; then echo "SERVER DIED in round $r" >> "$LOG"; break; fi
done
echo "end $(date -Is)" >> "$LOG"
