SET @collect_exec_stats = 1;
SELECT COUNT(null_frequency) FROM _db_histogram;
SET OPTIMIZATION LEVEL 1;
SHOW EXEC STATISTICS;
