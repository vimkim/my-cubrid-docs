-- boundary (16K pages, limit 16236)
CREATE TABLE t_b_ok (a BIT(129600));
INSERT INTO t_b_ok VALUES (NULL);
CREATE TABLE t_b_bad (a BIT(129601));
-- C1 self-reference OBJECT
CREATE TABLE t_self (r t_self, a BIT(129600));
INSERT INTO t_self (a) VALUES (NULL);
CREATE TABLE t_tgt (i INT);
CREATE TABLE t_ctl (r t_tgt, a BIT(129600));
-- C1 via ALTER ADD self-ref
CREATE TABLE t_self2 (a BIT(129600));
ALTER TABLE t_self2 ADD COLUMN r t_self2;
INSERT INTO t_self2 (a) VALUES (NULL);
-- C2 DROP superclass
CREATE TABLE a_sup (x INT);
CREATE TABLE b_sup (x BIT(129000));
CREATE TABLE c_sub UNDER a_sup, b_sup (c1 BIGINT, c2 BIGINT, c3 BIGINT, c4 BIGINT, c5 BIGINT, c6 BIGINT, c7 BIGINT, c8 BIGINT, c9 BIGINT, c10 BIGINT) INHERIT x OF a_sup;
INSERT INTO c_sub (c1) VALUES (1);
DROP TABLE a_sup;
INSERT INTO c_sub (c1) VALUES (2);
SELECT class_name FROM db_class WHERE class_name IN ('t_b_ok','t_b_bad','t_self','t_ctl','t_self2','c_sub','a_sup') ORDER BY 1;
