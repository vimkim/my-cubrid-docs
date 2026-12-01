-- CBRD-28550: an UPDATE on a table with an UPDATE trigger runs on the client, which fetches every
-- instance into its workspace (xlocator_fetch path, one-page copy area). Rolled back so it can repeat.
;autocommit off
UPDATE t_oos_fetch SET k = k + 1;
ROLLBACK;
