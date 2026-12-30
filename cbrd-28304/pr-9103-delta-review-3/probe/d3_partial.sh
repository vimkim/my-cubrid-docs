#!/bin/bash
# Usage: d3_partial.sh <time|backuptime|partial>
# D3: restoredb -u together with -d (stop at a time after the volume add) and -p (partial recovery). The PR body says
# these were not run. Expect: rc 0, the next start works, the volume is in B, A is untouched.
. "$(dirname "$0")/lib.sh"
case_name=$1
setup "d3_$case_name" dbw3
crash_after_auto_extend
save_logs
sleep 2
AT=$(date '+%d-%m-%Y:%H:%M:%S')
log "A/x001 before: $(fp)"

case $case_name in
time)
log "--- restoredb -u -d $AT"
to_b
cubrid restoredb -u -d "$AT" -B "$BK" "$db" > "$W/d.log" 2>&1 < /dev/null; log "restoredb -u -d rc=$?"; tail -3 "$W/d.log"
count_rows start_after_d
check_db checkdb_after_d
vols
;;
backuptime)
log "--- restoredb -u -d backuptime"
to_b
cubrid restoredb -u -d backuptime -B "$BK" "$db" > "$W/bt.log" 2>&1 < /dev/null; log "restoredb -u -d backuptime rc=$?"; tail -3 "$W/bt.log"
count_rows start_after_backuptime
;;
partial)
log "--- restoredb -u -p without the logs"
to_b
rm -f "${B:?}/${db:?}_lgat" "${B:?}/${db:?}_lgar_t"
cubrid restoredb -u -p -B "$BK" "$db" > "$W/p.log" 2>&1 < /dev/null; log "restoredb -u -p rc=$?"; tail -3 "$W/p.log"
count_rows start_after_p
;;
esac
log "A/x001 after: $(fp)"
