alter table t reorganize partition p0 into (partition q0 values less than (3), partition q1 values less than (100));
commit;
