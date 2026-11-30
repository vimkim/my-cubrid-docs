-- C1 self-reference OBJECT (DONT_REUSE_OID)
CREATE TABLE t_self (r t_self, a BIT(129600)) DONT_REUSE_OID;
INSERT INTO t_self (a) VALUES (NULL);
CREATE TABLE t_tgt (i INT) DONT_REUSE_OID;
CREATE TABLE t_ctl (r t_tgt, a BIT(129600));
-- C1 via ALTER ADD self-ref
CREATE TABLE t_self2 (a BIT(129600)) DONT_REUSE_OID;
ALTER TABLE t_self2 ADD COLUMN r t_self2;
INSERT INTO t_self2 (a) VALUES (NULL);
-- C2 DROP superclass, compatible same-name domains
CREATE TABLE a_sup (x BIT(8));
CREATE TABLE b_sup (x BIT(129000));
CREATE TABLE c_sub UNDER a_sup, b_sup (c1 BIGINT, c2 BIGINT, c3 BIGINT, c4 BIGINT, c5 BIGINT, c6 BIGINT, c7 BIGINT, c8 BIGINT, c9 BIGINT, c10 BIGINT) INHERIT x OF a_sup;
INSERT INTO c_sub (c1) VALUES (1);
DROP TABLE a_sup;
INSERT INTO c_sub (c1) VALUES (2);
SELECT class_name FROM db_class WHERE class_name IN ('t_self','t_ctl','t_self2','c_sub','a_sup','b_sup') ORDER BY 1;
SELECT attr_name, data_type, prec, class_of FROM db_attribute WHERE class_name='c_sub' AND attr_name='x';
