#!/usr/bin/env bash
# CBRD-28550: data page fetches the oosbench server spends on one client command, repeated.
# Server statistics are tracked only while a watcher is attached, so a `cubrid statdump -i 1 -c` watcher
# runs in the background for the whole measurement; each run's figure is the difference of the cumulative
# counter sampled after a quiet period before and after the command.
# usage: pagefetch_bench.sh <label> <outdir> <repeats> <command...>   (worktree environment selected)
#   The command's output of run N goes to <outdir>/<label>-<N>.out; results to <outdir>/<label>.tsv.
set -euo pipefail
label=${1:?label}
outdir=${2:?outdir}
repeats=${3:?repeats}
shift 3
[ "$#" -gt 0 ] || { echo "command required" >&2; exit 2; }
mkdir -p "$outdir"
res="$outdir/$label.tsv"
watch="$outdir/statdump-$label.log"
cubrid statdump -i 1 -c -s Num_data_page oosbench < /dev/null > "$watch" 2>&1 &
watcher=$!
trap 'if ps -p "$watcher" > /dev/null 2>&1; then kill "$watcher"; fi' EXIT
sleep 3
last () { sleep 2.5; awk -v k="$1" '$1 == k { v = $3 } END { print v }' "$watch"; }
printf 'label\trun\trc\tdata_page_fetches\tcommand\n' > "$res"
for run in $(seq 1 "$repeats"); do
  f0=$(last Num_data_page_fetches)
  set +e
  "$@" < /dev/null > "$outdir/$label-$run.out" 2>&1
  rc=$?
  set -e
  f1=$(last Num_data_page_fetches)
  printf '%s\t%s\t%s\t%s\t%s\n' "$label" "$run" "$rc" "$((f1 - f0))" "$*" >> "$res"
done
cat "$res"
