set pagination off
set confirm off
set debuginfod enabled off
set breakpoint pending on
handle SIGPIPE nostop noprint pass
break heap_file.c:33462
commands
silent
printf "HDR path=full class=%d|%d|%d oid=%d|%d|%d rtype=%d flag=0x%x repid=%d insid=%llu delid=%llu\n", context->class_oid_p->volid, context->class_oid_p->pageid, context->class_oid_p->slotid, context->oid_p->volid, context->oid_p->pageid, context->oid_p->slotid, context->record_type, mvcc_header.mvcc_flag & 0xff, mvcc_header.repid, (unsigned long long) mvcc_header.mvcc_ins_id, (unsigned long long) mvcc_header.mvcc_del_id
continue
end
break heap_file.c:33290
commands
silent
if class_oid != 0
printf "HDR path=home class=%d|%d|%d oid=%d|%d|%d rtype=2 flag=0x%x repid=%d insid=%llu delid=%llu\n", class_oid->volid, class_oid->pageid, class_oid->slotid, oid->volid, oid->pageid, oid->slotid, mvcc_header.mvcc_flag & 0xff, mvcc_header.repid, (unsigned long long) mvcc_header.mvcc_ins_id, (unsigned long long) mvcc_header.mvcc_del_id
end
continue
end
run
printf "GDB_PROGRAM_STOPPED\n"
bt 25
quit
