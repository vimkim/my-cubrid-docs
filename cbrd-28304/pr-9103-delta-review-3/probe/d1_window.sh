#!/bin/bash
# Usage: d1_window.sh <fixed|counterfactual|completed|chkpt-fails|no-u>  (independent cases, run side by side)
# D1: a crash between the end of media recovery and the deferred checkpoint of restoredb -u.
#   fixed:          the start is refused, A is untouched, restoredb again works.
#   counterfactual: the mark is cleared as the code before a95cc939b8 did; shows that the window is real.
#   completed:      a restoredb -u that runs to its end leaves no mark.
#   chkpt-fails:    the deferred checkpoint fails; log_final () still moves the redo point and clears the mark.
#   no -u:          the mark is cleared at the end of recovery as before.
. "$(dirname "$0")/lib.sh"
case_name=$1
setup "d1_$case_name" dbw1
crash_after_auto_extend
save_logs
log "A/x001 before: $(fp)"

STATE='printf "STATE deferred=%d mark_until=%d is_shutdown=%d is_restore_incomplete=%d chkpt=%lld|%d\n", (int) log_Restart_chkpt_deferred, (int) log_Restore_mark_until_chkpt, (int) log_Gl.hdr.is_shutdown, log_Gl.hdr.is_restore_incomplete, (long long) log_Gl.hdr.chkpt_lsa.pageid, (int) log_Gl.hdr.chkpt_lsa.offset'
kill_at_deferred () # <gdb file> <extra commands>
{
  { echo 'set pagination off'; echo 'set breakpoint pending on'
    echo 'break log_run_deferred_restart_checkpoint'; echo run; echo "$STATE"; echo "$2"; echo kill; } > "$1"
}

case $case_name in
fixed)
log "--- fixed: kill restoredb -u in the window"
to_b
kill_at_deferred "$W/k1.gdb" ''
run_gdb "$W/k1.gdb" "$W/k1.log" "$CUBRID/bin/cub_admin" restoredb -u -B "$BK" "$db"
grep STATE "$W/k1.log"; ls "$B" | grep _x00
count_rows start_after_kill
log "A/x001 after start: $(fp)"
cubrid restoredb -u -B "$BK" "$db" > "$W/again.log" 2>&1 < /dev/null; log "restoredb again rc=$?"
count_rows start_after_again
check_db checkdb_after_again
vols
log "A/x001 after second restore: $(fp)"
;;
counterfactual)
log "--- counterfactual: same kill, mark cleared as before a95cc939b8"
to_b
kill_at_deferred "$W/k2.gdb" 'set var log_Gl.hdr.is_restore_incomplete = 0
call (void) logpb_flush_header (thread_p)'
run_gdb "$W/k2.gdb" "$W/k2.log" "$CUBRID/bin/cub_admin" restoredb -u -B "$BK" "$db"
grep STATE "$W/k2.log"
cp -p "$A/${db}_x001" "$W/x001.orig"
count_rows counterfactual_start
log "A/x001 after counterfactual start: $(fp)"
cp -p "$W/x001.orig" "$A/${db}_x001"
;;
completed)
log "--- completed restoredb -u"
to_b
cubrid restoredb -u -B "$BK" "$db" > "$W/full.log" 2>&1 < /dev/null; log "restoredb rc=$?"
count_rows start_after_full
;;
chkpt-fails)
log "--- deferred checkpoint fails, log_final clears the mark"
to_b
cat > "$W/k3.gdb" <<G
set pagination off
set breakpoint pending on
break log_run_deferred_restart_checkpoint
run
$STATE
tbreak logpb_checkpoint
continue
return (LOG_PAGEID) -1
printf "FORCED checkpoint failure\n"
tbreak log_final
continue
$STATE
continue
G
run_gdb "$W/k3.gdb" "$W/k3.log" "$CUBRID/bin/cub_admin" restoredb -u -B "$BK" "$db"
grep -E 'STATE|FORCED|exited|rror' "$W/k3.log" | head
count_rows start_after_failed_chkpt
;;
no-u)
log "--- without -u, in place at A"
cat > "$W/k4.gdb" <<G
set pagination off
set breakpoint pending on
break log_run_deferred_restart_checkpoint
run
$STATE
kill
G
to_b
sed -i "/^$db[[:space:]]/s|$B|$A|g" "$CUBRID_DATABASES/databases.txt"
cp -p "$SAVED"/* "$A/"
run_gdb "$W/k4.gdb" "$W/k4.log" "$CUBRID/bin/cub_admin" restoredb -B "$BK" "$db"
grep STATE "$W/k4.log"
count_rows start_after_kill_no_u
;;
esac
