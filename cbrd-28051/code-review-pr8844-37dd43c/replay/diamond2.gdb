set pagination off
set breakpoint pending on
set print thread-events off
dprintf execute_schema.c:15316,"SCAN class=%s\n",smclass->header.ch_name
run
