SET @collect_exec_stats = 1;
SELECT BIT_LENGTH(histogram_values) FROM _db_histogram WHERE class_of = (SELECT class_of FROM _db_class WHERE class_name = 't1') AND key_attr = 'b1';
SET OPTIMIZATION LEVEL 1;
SHOW EXEC STATISTICS;
