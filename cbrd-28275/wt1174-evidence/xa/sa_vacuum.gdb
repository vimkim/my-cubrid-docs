set pagination off
set breakpoint pending on
handle SIGPIPE nostop noprint
break log_recovery_2pc_reactivate_mvccids
commands
  silent
  printf "== reactivate: before: lowest_active=%llu\n", (unsigned long long) log_Gl.mvcc_table.m_current_status_lowest_active_mvccid._M_i
  continue
end
break xvacuum
commands
  silent
  printf "== xvacuum: global_oldest_visible=%llu lowest_active=%llu mvcc_next_id=%llu\n", (unsigned long long) log_Gl.mvcc_table.m_oldest_visible._M_i, (unsigned long long) log_Gl.mvcc_table.m_current_status_lowest_active_mvccid._M_i, (unsigned long long) log_Gl.hdr.mvcc_next_id
  continue
end
break vacuum.c:3721
commands
  silent
  printf "== in-block record: mvccid=%llu threshold=%llu rcvindex=%d block{oldest=%llu newest=%llu} start_lsa=%lld|%d sa_partial=%d\n", (unsigned long long) mvccid, (unsigned long long) threshold_mvccid, (int) log_record_data.rcvindex, (unsigned long long) data->oldest_visible_mvccid, (unsigned long long) data->newest_mvccid, (long long) data->start_lsa.pageid, (int) data->start_lsa.offset, (int) sa_mode_partial_block
  bt 6
  kill
  quit
end
run
