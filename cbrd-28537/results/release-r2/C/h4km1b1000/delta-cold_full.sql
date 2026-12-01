SET @collect_exec_stats = 1;
SELECT SUM(BIT_LENGTH(histogram_values)) FROM _db_histogram;
SET OPTIMIZATION LEVEL 1;
SHOW EXEC STATISTICS;
