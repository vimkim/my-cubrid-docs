# Emulate a release build for the one debug-only check at vacuum.c:3716-3724 (#if !NDEBUG): skip it and go on.
set pagination off
set breakpoint pending on
handle SIGPIPE nostop noprint
break xvacuum
commands
  silent
  printf "== xvacuum: global_oldest_visible=%llu mvcc_next_id=%llu\n", (unsigned long long) log_Gl.mvcc_table.m_oldest_visible._M_i, (unsigned long long) log_Gl.hdr.mvcc_next_id
  continue
end
break vacuum.c:3721
commands
  silent
  printf "== skip debug check: mvccid=%llu threshold=%llu rcvindex=%d\n", (unsigned long long) mvccid, (unsigned long long) threshold_mvccid, (int) log_record_data.rcvindex
  jump 3727
end
break btree_vacuum_object
commands
  silent
  printf "== btree_vacuum_object: btid=%d|%d oid=%d|%d|%d delete_mvccid=%llu\n", btid->vfid.volid, btid->vfid.fileid, oid->volid, oid->pageid, oid->slotid, (unsigned long long) delete_mvccid
  continue
end
break btree_vacuum_insert_mvccid
commands
  silent
  printf "== btree_vacuum_insert_mvccid: btid=%d|%d oid=%d|%d|%d insert_mvccid=%llu\n", btid->vfid.volid, btid->vfid.fileid, oid->volid, oid->pageid, oid->slotid, (unsigned long long) insert_mvccid
  continue
end
break vacuum_heap_record
commands
  silent
  printf "== vacuum_heap_record (heap REMOVE/clean) called\n"
  continue
end
run
printf "== process exited\n"
