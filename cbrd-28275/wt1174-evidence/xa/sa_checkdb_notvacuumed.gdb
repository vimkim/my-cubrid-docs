# Report every record checkdb finds below the vacuum horizon but not vacuumed, and go on as a release build does.
set pagination off
set breakpoint pending on
handle SIGPIPE nostop noprint
break vacuum.c:3721
commands
  silent
  printf "== SA vacuum met in-doubt record: mvccid=%llu threshold=%llu rcvindex=%d\n", (unsigned long long) mvccid, (unsigned long long) threshold_mvccid, (int) log_record_data.rcvindex
  jump 3727
end
break vacuum.c:7916
commands
  silent
  printf "== not vacuumed and lost: oid=%d|%d|%d flags=0x%x ins=%llu del=%llu btree_node_type=%d\n", oid->volid, oid->pageid, oid->slotid, (int) rec_header->mvcc_flag, (unsigned long long) rec_header->mvcc_ins_id, (unsigned long long) rec_header->mvcc_del_id, btree_node_type
  jump 7917
end
run
