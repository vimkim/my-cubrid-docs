#!/bin/bash
# Values are random base64 (incompressible), so they are not shrunk by string compression.
# probe-oos2: as probe-oos, but gdb stays on csql (follow-fork-mode parent) for the restart step, so restart postpones are counted.
# Usage: env.sh probe-oos.sh <workdir> <dbname> <inject_row|0> <kill: none|a|b|c|d>
# Rows have an OOS column w (dropped by ALTER, so the rewrite logs RVOOS_RECLAIM_POSTPONE for its chain) and an inline
# 3500-char column v that the rewrite must demote to OOS after ALTER adds a 1000-char default column (RVOOS_INSERT).
# Row 5 references a deleted object, so its index key on rf changes (btree writes). Injection: ER_INTERRUPTED right
# after locator_update_index () (locator_sr.c:8004) for row <inject_row>.
# Before each kill the log is flushed (logpb_force_flush_pages), so the records up to the kill point are durable.
# kill: a = SIGKILL before log_sysop_abort of the injected row; b = right after it; c = at log_commit entry;
#       d = at the 2nd RVOOS_RECLAIM_POSTPONE run during commit.
set -u
work=${1:?}; db=${2:?}; hit=${3:?}; kill=${4:?}
export CUBRID_DATABASES=/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-27924-pr-8845/1baaa6ea-3aab-4082-b9e6-e238efe3edf6/scratchpad/dbs
export CUBRID_TMP=/run/user/1000/rv8845/coord
echo "CUBRID=$CUBRID"; echo "head=$(git -C ~/gh/cb/CBRD-27924 rev-parse HEAD) inject_row=$hit kill=$kill"
case $kill in none) k=0;; a) k=1;; b) k=2;; c) k=3;; d) k=4;; esac
mkdir -p "$work/$db" && cd "$work" || exit 1
cubrid deletedb $db >/dev/null 2>&1 </dev/null
(cd "$work/$db" && cubrid createdb --db-volume-size=64M --log-volume-size=64M $db en_US.utf8) > createdb.$db.log 2>&1 || { cat createdb.$db.log; exit 1; }
rnd() { head -c $(( $1 * 2 )) /dev/urandom | base64 -w0 | tr -d '+/=' | head -c $1; }
zdef=$(rnd 1000)
ins=""; for i in 1 2 3 4 5; do ins="$ins insert into t (id, v, w, rf) select $i, '$i$(rnd 3500)', '$i$(rnd 6000)', x from r x where x.id = $i;"; done
csql -S -udba $db -c "create table r (id int) dont_reuse_oid; insert into r values (1),(2),(3),(4),(5);
create table t (id int primary key, v varchar, w varchar, rf r); create index i_t_rf on t(rf);
$ins commit;
delete from r where id = 5; commit;
alter table t drop column w; commit;
alter table t add column z varchar(2000) default '$zdef'; commit;"
echo "setup exit=$?"
Q="select id, length(v), md5(v), rf is null, length(z), md5(z) from t order by id"
csql -S -udba $db -c "$Q"
common() {
cat <<'G'
set breakpoint pending on
set pagination off
set follow-fork-mode child
set debuginfod enabled off
set $n = 0
set $posp = 0
set $skips = 0
set $c = 0
define pt
set $T = log_Gl.trantable.all_tdes[log_Tran_index]
printf "  tdes: topops.last=%d tail=%lld|%d tail_topresult=%lld|%d posp_nxlsa=%lld|%d ppcache_cursor=%d\n", $T->topops.last, $T->tail_lsa.pageid, $T->tail_lsa.offset, $T->tail_topresult_lsa.pageid, $T->tail_topresult_lsa.offset, $T->posp_nxlsa.pageid, $T->posp_nxlsa.offset, (int) $T->m_log_postpone_cache.m_cursor
end
break log_do_postpone
commands
silent
printf "LOG_DO_POSTPONE start=%lld|%d state=%d\n", start_postpone_lsa->pageid, start_postpone_lsa->offset, (int) tdes->state
continue
end
break log_postpone_cache::do_postpone
commands
silent
printf "PPCACHE do_postpone start=%lld|%d cursor=%d\n", start_postpone_lsa.pageid, start_postpone_lsa.offset, (int) this->m_cursor
continue
end
break oos_file.cpp:4146
commands
silent
printf "  oos_delete ref=%d|%d|%d outcome=%d error=%d\n", ref.head_oid.volid, ref.head_oid.pageid, ref.head_oid.slotid, (int) outcome, error
continue
end
break heap_oos_diagnose_skipped_cleanup
commands
silent
set $skips = $skips + 1
printf "SKIP_DIAG owner=%d|%d|%d outcome=%d count=%d\n", owner_oid.volid, owner_oid.pageid, owner_oid.slotid, (int) first_outcome, skipped_count
continue
end
break oos_insert_many
commands
silent
printf "  OOS_INSERT_MANY\n"
continue
end
G
}
{ common; cat <<G
break locator_sr.c:8004
commands
silent
set \$n = \$n + 1
printf "ROW %d oid %d|%d|%d err=%d\n", \$n, oid->volid, oid->pageid, oid->slotid, error_code
pt
if \$n == $hit
call (void) er_set (ER_ERROR_SEVERITY, "gdb-inject", 1, ER_INTERRUPTED, 0)
set var error_code = ER_INTERRUPTED
printf "INJECTED ER_INTERRUPTED after index update\n"
end
continue
end
break compactdb_sr.c:611
commands
silent
printf "BEFORE_SYSOP_ABORT\n"
pt
if $k == 1
printf "KILL-A (log flushed first)\n"
call (void) logpb_force_flush_pages (thread_p)
kill
quit
end
continue
end
break compactdb_sr.c:619
commands
silent
printf "ROW_END error_code=%d\n", error_code
pt
if $k == 2 && error_code != 0
printf "KILL-B (log flushed first)\n"
call (void) logpb_force_flush_pages (thread_p)
kill
quit
end
continue
end
break log_commit
commands
silent
set \$c = \$c + 1
printf "LOG_COMMIT %d\n", \$c
pt
if $k == 3 && \$c == 3
printf "KILL-C (log flushed first)\n"
call (void) logpb_force_flush_pages (thread_p)
kill
quit
end
continue
end
break oos_rv_reclaim_on_postpone
commands
silent
set \$posp = \$posp + 1
printf "RECLAIM_POSTPONE_RUN %d ref_lsa=%lld|%d\n", \$posp, rcv->reference_lsa.pageid, rcv->reference_lsa.offset
if $k == 4 && \$posp == 2
printf "KILL-D (log flushed first)\n"
call (void) logpb_force_flush_pages (thread_p)
kill
quit
end
continue
end
run
printf "RUN1 ROWS_SEEN=%d RECLAIM_RUNS=%d SKIPS=%d\n", \$n, \$posp, \$skips
G
} > gdb1.$db.cmds
F='^\[New Thread|^\[Thread|libthread_db|^Using host|^\[Detaching|^\[Inferior|^Breakpoint .* at |^Downloading|^No source|pending\.|^Function|^Make breakpoint|^Warning|^Use .set|^$|Missing separate|^\[New inferior|^\[Attaching|is executing new|^\[Switching'
echo "=== compactdb #1 (gdb)"
gdb -batch -x gdb1.$db.cmds --args $CUBRID/bin/cubrid compactdb -S -v $db dba.t 2>&1 | grep -Ev "$F"
echo "=== after compactdb #1 (restart recovery runs here if killed)"
{ common; cat <<'G'
set follow-fork-mode parent
set detach-on-fork on
break oos_rv_reclaim_on_postpone
commands
silent
set $posp = $posp + 1
printf "RECLAIM_POSTPONE_RUN %d ref_lsa=%lld|%d\n", $posp, rcv->reference_lsa.pageid, rcv->reference_lsa.offset
continue
end
break log_recovery_finish_postpone
commands
silent
printf "RESTART finish_postpone\n"
continue
end
run
printf "RESTART-SELECT RECLAIM_RUNS=%d SKIPS=%d\n", $posp, $skips
G
} > gdbr.$db.cmds
gdb -batch -x gdbr.$db.cmds --args $CUBRID/bin/csql -S -udba $db -c "$Q" 2>&1 | grep -Ev "$F"
cubrid checkdb -S $db; echo "checkdb1 exit=$?"
echo "=== compactdb #2 (gdb, counts reclaim runs and skip diagnostics)"
{ common; cat <<'G'
break oos_rv_reclaim_on_postpone
commands
silent
set $posp = $posp + 1
printf "RECLAIM_POSTPONE_RUN %d ref_lsa=%lld|%d\n", $posp, rcv->reference_lsa.pageid, rcv->reference_lsa.offset
continue
end
run
printf "RUN2 RECLAIM_RUNS=%d SKIPS=%d\n", $posp, $skips
G
} > gdb2.$db.cmds
gdb -batch -x gdb2.$db.cmds --args $CUBRID/bin/cubrid compactdb -S -v $db dba.t 2>&1 | grep -Ev "$F"
csql -S -udba $db -c "$Q"; echo "select2 exit=$?"
csql -S -udba $db -c "select count(*) from t where rf is null using index i_t_rf(+)"; echo "idx exit=$?"
cubrid checkdb -S $db; echo "checkdb2 exit=$?"
cubrid deletedb $db </dev/null; echo "deletedb exit=$?"
