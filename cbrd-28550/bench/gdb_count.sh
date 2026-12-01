#!/usr/bin/env bash
# CBRD-28550: count server calls of heap_record_replace_oos_oids, heap_oos_build_record and oos_read_many
# during one client command against oosbench. Attaches gdb to the running oosbench cub_server with
# never-stopping breakpoints (ignore counts), runs the command, interrupts gdb and prints the hit counts.
# usage: gdb_count.sh <label> <outdir> <command...>   (run with the worktree environment selected)
#   The command's stdout/stderr go to <outdir>/gdb-<label>.cmd.out.
set -euo pipefail
label=${1:?label}
outdir=${2:?outdir}
shift 2
[ "$#" -gt 0 ] || { echo "command required" >&2; exit 2; }
mkdir -p "$outdir"
pid=$(pgrep -u "$(id -u)" -f "^cub_server oosbench$" | head -n 1)
: "${pid:?cub_server oosbench not running}"
cmd="$outdir/gdb-$label.cmd"
log="$outdir/gdb-$label.log"
cat > "$cmd" <<GDB
set pagination off
set confirm off
handle SIGPIPE SIGUSR1 SIGUSR2 nostop noprint pass
break heap_record_replace_oos_oids
ignore 1 100000000
break heap_oos_build_record
ignore 2 100000000
break oos_read_many
ignore 3 100000000
continue
info breakpoints
detach
quit
GDB
gdb -q -batch -p "$pid" -x "$cmd" < /dev/null > "$log" 2>&1 &
gdb_pid=$!
# wait until gdb has resumed the inferior
for _ in $(seq 1 120); do grep -q "^Continuing" "$log" && break; sleep 0.5; done
set +e
"$@" < /dev/null > "$outdir/gdb-$label.cmd.out" 2>&1
echo "command: $* rc=$?" > "$outdir/gdb-$label.result"
set -e
sleep 1
kill -INT "$gdb_pid"
wait "$gdb_pid" || true
grep -E "^[0-9]+ +breakpoint|already hit" "$log" | tee -a "$outdir/gdb-$label.result"
