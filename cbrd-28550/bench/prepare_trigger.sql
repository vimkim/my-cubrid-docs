-- CBRD-28550: add the column and the trigger client_update.sql needs.
ALTER TABLE t_oos_fetch ADD COLUMN k INT DEFAULT 0;
CREATE TRIGGER tr_oos_fetch_upd BEFORE UPDATE ON t_oos_fetch EXECUTE PRINT 'tr';
COMMIT;
