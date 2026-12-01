#!/usr/bin/env bash
# CBRD-28537: run bench.sh over page size x bucket count x storage variant, variants interleaved per cell.
#   A = REC_BIGONE/inline (baseline), B = OOS, C = OOS + early fit check (CUBRID_POC_OOS_EARLY_FIT=1)
# Usage: matrix.sh OUTROOT     (run inside the release_gcc CUBRID environment)
set -uo pipefail
OUTROOT=${1:?outroot}
BENCH=$(dirname "$(readlink -f "$0")")/bench.sh
export NTABLES=${NTABLES:-5} NROWS=${NROWS:-100000} READ_ITERS=${READ_ITERS:-300} UPD_ITERS=${UPD_ITERS:-5} SESS=${SESS:-30}
for page in 16K 4K; do
  for buckets in 300 1000; do
    for v in A B C; do
      case $v in
        A) mode=0; ef=0 ;;
        B) mode=1; ef=0 ;;
        C) mode=1; ef=1 ;;
      esac
      CUBRID_POC_OOS_EARLY_FIT=$ef "$BENCH" "$mode" "$page" "$buckets" "$OUTROOT/$v" || echo "FAILED $v $page $buckets"
      echo "DONE $v $page $buckets"
    done
  done
done
# summary table
{
  printf 'variant\tpage\tbuckets'
  keys="hist_avg_bytes heap_overflowed_after-create heap_pages_after-create oos_pages_after-create heap_pages_after-repeat oos_pages_after-repeat heap_pages_settled oos_pages_settled oos_recs_settled ups_create_ms ups_repeat_per_ms ups_repeat_wal_kb_per ups_repeat_wal_settled_kb_per read_full_ms read_noval_ms read_one_ms fetch_full fetch_noval fetch_one fetch_opt opt_session_us fetch_cold_full ioread_cold_full fetch_cold_opt ioread_cold_opt"
  for k in $keys; do printf '\t%s' "$k"; done; echo
  for page in 16K 4K; do for buckets in 300 1000; do for v in A B C; do
    m=$([ $v = A ] && echo 0 || echo 1)
    f="$OUTROOT/$v/h${page,,}m${m}b${buckets}/result.txt"
    printf '%s\t%s\t%s' "$v" "$page" "$buckets"
    for k in $keys; do printf '\t%s' "$(awk -F= -v k="$k" '$1==k{print $2}' "$f" 2>/dev/null)"; done; echo
  done; done; done
} > "$OUTROOT/summary.tsv"
column -t -s $'\t' "$OUTROOT/summary.tsv"
