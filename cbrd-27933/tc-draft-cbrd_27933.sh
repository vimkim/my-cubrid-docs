#!/bin/bash
:<<'DESCRIPTION'
Issue: CBRD-27933
Test: when vacuum cannot look up the OOS file of a heap because the heap
  header is busy, it leaves the log block for a later run (error -1402), and
  that run reclaims the OOS values; the server keeps running.
  Vacuum reads the OOS file id from the heap header when it reclaims the OOS
  values that a committed UPDATE dropped (an UPDATE logs no OOS file id) and
  when it removes a deleted row with an OOS value. Before the fix, a failed
  lookup (a latch timeout or a read error on the header) was cleared and
  taken as "no OOS file", so the OOS values leaked for good. After the fix,
  the lookup error leaves the block for a later run, which finishes it.
  The TC takes the UPDATE path: there vacuum holds no page when it looks the
  header up, so the TC can keep the header busy at that moment.
Setup:
  enable_string_compression=no, so that the 40000 repeated characters go to
  OOS (3 chunks a value). auto_restart_server=no, so that a stopped server
  stays down.
  Debug and optdebug builds have fault injections 800000 and 100002, which
  release builds compile out. With 800000, vacuum fails its lookup at once as
  a latch timeout when the header is busy, instead of waiting for it. With
  100002, each disk sector reservation stops for 3 s. Session B inserts rows
  of 12000 bytes (STORAGE FORCE_INLINE, one row a page) into t, so the heap of
  t grows by a new sector again and again, and each time it holds the heap
  header of t for 3 s. A "show heap capacity of t" that is still running
  after 1 s waits for that header, so the TC ends transaction A, which keeps
  vacuum away from the UPDATE, only while the header is held.
  Release builds run the same steps without the faults.
Test:
  1. Debug: while the header is busy, vacuum logs error -1402 for the heap of
     t, and the server that started the test is still running.
     Release: the server is still running after the UPDATE.
  2. After session B ends, vacuum reclaims the OOS values that the UPDATE
     dropped: t has 60 OOS records (20 rows x 3 chunks), not 120.
  3. t holds the 20 updated rows and the 256 rows of session B.
  Before the fix, check 2 is NOK in debug builds: the dropped values leak.
DESCRIPTION

. $init_path/init.sh
init test

db=db27933
fi_lookup_nowait=800000
fi_reservation_hold=100002
b_rows=256
is_debug=$(cubrid_rel | grep -c debug)

do_cleanup()
{
    exec 3>&- 2> /dev/null
    for p in $a_pid $b_pid $d_pid
    do
        kill -0 $p 2> /dev/null && xkill_pid $p
    done
    cubrid server stop $db > /dev/null 2>&1
    cubrid deletedb $db < /dev/null
    rm -rf $db
    rm -f *.log *.out *.txt a.fifo b_input.sql
}

abort_test()
{
    write_nok "$1"
    do_cleanup
    finish
    exit 1
}

server_pid()
{
    pgrep -u "$(id -u)" -f "^cub_server $db\$"
}

# the server error logs of this database, each followed by its .bak, the name that the
# server moves a log to when the log grows over error_log_size; a .bak may not exist
errlog_files()
{
    for f in $CUBRID/log/server/${db}_[0-9]*.err
    do
        [ -f $f ] && echo $f $f.bak
    done
}

# prints the inode and the size of each server error log, as the mark for errlog_after
errlog_mark()
{
    for f in $(errlog_files)
    do
        [ -f $f ] && stat -c '%i %s' $f
    done
}

# $1: the output of errlog_mark; prints what the server logged after the mark.
# A log moved to .bak keeps its inode, so the lines after the mark are read there.
# A log with an inode that the mark does not have, or that is smaller than at the
# mark, was made after the mark and is read whole.
errlog_after()
{
    for f in $(errlog_files)
    do
        st=$(stat -c '%i %s' $f 2> /dev/null) || continue
        old=$(echo "$1" | awk -v ino=${st% *} '$1 == ino { print $2 }')
        if [ -n "$old" ] && [ ${st#* } -ge $old ]
        then
            tail -c +$((old + 1)) $f
        else
            cat $f
        fi
    done
}

# prints the number of OOS records of table t
oos_num_recs()
{
    csql -u dba -l -c "show heap oos of t" $db 2> /dev/null | sed -n "s/^.*[[:space:]]Oos_num_recs *: *//p" | head -1
}

# prints the number of csql transactions of this database
csql_trans()
{
    cubrid tranlist -s $db 2> /dev/null | grep -cw csql
}

# sets fault_injection_ids on the server; $1: the list, 0 for none
set_fault()
{
    csql -u dba -c "set system parameters 'fault_injection_ids=$1'" $db > set_fault.log 2>&1
}

# succeeds when the heap header of t is held: a "show heap capacity of t" that still runs after 1 s waits for it.
# A statement that waits is left running in $d_pid.
header_busy()
{
    csql -u dba -c "show heap capacity of t" $db > show_capacity.out 2>&1 &
    d_pid=$!
    sleep 1  # the statement returns in milliseconds unless it waits for the header latch
    kill -0 $d_pid 2> /dev/null && return 0
    wait $d_pid
    d_pid=
    return 1
}

rm -rf $db
mkdir $db
cd $db
cubrid_createdb $db --db-volume-size=20M --log-volume-size=20M > ../createdb.log 2>&1
rc=$?
cd ..
[ $rc -eq 0 ] || abort_test "setup: createdb failed: $(tail -3 createdb.log)"

change_db_parameter "auto_restart_server=no"
change_db_parameter "enable_string_compression=no"
change_db_parameter "call_stack_dump_on_error=no"
cubrid server start $db > server_start.log 2>&1 || abort_test "setup: the server did not start: $(tail -3 server_start.log)"
pid=$(server_pid)
[ -n "$pid" ] || abort_test "setup: no cub_server process for $db"

csql -u dba $db > setup.log 2>&1 <<'EOF'
create table blk (i int);
create table f (id int, v varchar(1000));
create table t (id int, v varchar, w varchar(12000) storage force_inline);
insert into t (id, v) select rownum, repeat('a', 40000) from db_class a, db_class b limit 20;
commit;
EOF
recs=$(oos_num_recs)
[ "${recs:-0}" -eq 60 ] || abort_test "setup: t has ${recs:-no} OOS records, expected 60 (20 rows x 3 chunks): $(grep -i error setup.log | head -3)"

# A keeps a transaction open, so that vacuum cannot take the UPDATE before the header is busy
rm -f a.fifo
mkfifo a.fifo
csql -u dba --no-auto-commit $db < a.fifo > a.out 2>&1 &
a_pid=$!
exec 3> a.fifo
echo "insert into blk values (1);" >&3
wait_until 60 eval '[ "$(csql_trans)" -ge 1 ]' || abort_test "setup: the transaction of A did not start: $(cat a.out)"

# the UPDATE drops the 20 old values; the inserts into f fill the log, so that the log block of the UPDATE ends
mark=$(errlog_mark)
csql -u dba $db > update.log 2>&1 <<'EOF'
update t set v = repeat('b', 40000);
commit;
insert into f select rownum, repeat('x', 1000) from db_class a, db_class b, db_class c limit 3000;
commit;
EOF
grep -q "20 rows affected" update.log || abort_test "the UPDATE did not change 20 rows: $(grep -i error update.log | head -3)"

# B grows the heap of t, one page a row
for i in $(seq 1 $b_rows)
do
    echo "insert into t (id, w) values (-$i, repeat('w', 12000));"
done > b_input.sql
if [ $is_debug -ne 0 ]
then
    set_fault "$fi_lookup_nowait,$fi_reservation_hold" || abort_test "setup: setting fault injection failed: $(cat set_fault.log)"
fi
csql -u dba -i b_input.sql $db > b.out 2>&1 &
b_pid=$!

# vacuum may take the UPDATE once A ends; in debug builds A ends while B holds the header
if [ $is_debug -ne 0 ]
then
    wait_until 60 header_busy || abort_test "the heap header of t was never busy in 60 s: $(tail -3 b.out)"
fi
echo "rollback;" >&3
exec 3>&-
wait $a_pid
a_pid=

# 1. the lookup of the OOS file of t
if [ $is_debug -ne 0 ]
then
    wait_until 60 eval 'errlog_after "$mark" | grep -q "CODE = -1402," || ! kill -0 $pid 2> /dev/null'
    errlog_after "$mark" > lookup_errlog.txt
    if ! kill -0 $pid 2> /dev/null || [ "$(server_pid)" != "$pid" ]
    then
        abort_test "1. cub_server $pid stopped: $(grep -m1 -A1 "FATAL ERROR\|ASSERTION" lookup_errlog.txt | tr -d '*' | tr '\n' ' ')"
    elif grep -q "CODE = -1402," lookup_errlog.txt
    then
        write_ok "1. vacuum left the block of the UPDATE for a later run while the heap header of t was busy, and the server kept running"
    else
        abort_test "1. vacuum logged no -1402 in 60 s while the heap header of t was busy: $(grep "ERROR CODE" lookup_errlog.txt | sed 's/.*ERROR CODE/CODE/' | sort | uniq -c | head -3 | tr '\n' ' ')"
    fi
else
    if [ "$(server_pid)" = "$pid" ]
    then
        write_ok "1. the server kept running after the UPDATE"
    else
        abort_test "1. cub_server $pid is gone after the UPDATE"
    fi
fi

wait $b_pid
b_pid=
if [ -n "$d_pid" ]
then
    wait $d_pid
    d_pid=
fi
if [ $is_debug -ne 0 ]
then
    set_fault 0 || abort_test "clearing fault injection failed: $(cat set_fault.log)"
fi

# 2. the OOS values that the UPDATE dropped
if wait_until 120 eval '[ "$(oos_num_recs)" = 60 ]'
then
    write_ok "2. vacuum reclaimed the values that the UPDATE dropped: t has 60 OOS records"
else
    write_nok "2. t has $(oos_num_recs) OOS records after 120 s, expected 60; server pid now '$(server_pid)'"
fi

# 3. the rows
csql -u dba -t $db > rows.log 2>&1 <<'EOF'
select sum(decode(v, repeat('b', 40000), 1, 0)), sum(decode(w, repeat('w', 12000), 1, 0)) from t;
EOF
if grep -qE "^[[:space:]]*20[[:space:]]+$b_rows[[:space:]]*$" rows.log
then
    write_ok "3. t holds the 20 updated rows and the $b_rows rows of B"
else
    write_nok "3. expected 20 updated rows and $b_rows rows of B: $(tr '\n' ' ' < rows.log) B: $(grep -i error b.out | head -3)"
fi

do_cleanup
finish
