#!/bin/bash
:<<'DESCRIPTION'
Issue: CBRD-27350
Test: cubrid spacedb -p counts the OOS files (FILE_OOS) in a row of their own, OOS, instead of in HEAP.

The detailed file section of "cubrid spacedb -p" prints one row per data type. Before the
change an OOS file and its pages were added to the HEAP row; now they are in an OOS row
between HEAP and SYSTEM, and the "-" row stays the sum of the rows above it.

Table t gets one small row first, so that its heap page exists, and then one row whose value
of about 200 KB of random base64 text goes to OOS (random text does not compress, so the
value stays larger than the OOS inline target). That insert creates the OOS file of t and
fills its pages, and adds no heap page. A build that still counts OOS under HEAP fails
checks 4 to 7: it has no OOS row, and its HEAP row grows by the OOS file.

Only t has an OOS file, so the OOS row of spacedb must equal what SHOW HEAP OOS OF t says
of that file (Oos_num_user_pages).

Each check writes one verdict, in this order:
   1 - a new database: the rows are INDEX, HEAP, OOS, SYSTEM, TEMP, - in this order
   2 - a new database has no OOS file: every column of the OOS row is 0
   3 - a new database: the "-" row is the sum of the five rows above it, in each column
   4 - the first OOS value of t: the OOS row has file_count 1 and used_pages above 0
   5 - the same insert leaves the HEAP row unchanged
   6 - used_pages of the OOS row equals Oos_num_user_pages of SHOW HEAP OOS OF t
   7 - the "-" row is still the sum of the five rows above it
   8 to 12 - with --size-unit=PAGE, M, G, T and H, the rows come in the same order and the
       OOS row has as many fields as the HEAP row
  13 - after the server stops, spacedb -S prints the same rows as spacedb -C did before
  14 - SA mode: deleting the OOS row reclaims its chain at commit (Oos_num_recs 0), and the
       OOS row of spacedb still equals Oos_num_user_pages
  15 - SA mode: after the value is inserted again, the OOS row of spacedb equals
       Oos_num_user_pages
DESCRIPTION

. $init_path/init.sh
init test

set -x

db=db27350
rows_order="INDEX HEAP OOS SYSTEM TEMP -"

# rows of the detailed file section of a spacedb output, without its title and header
file_rows()
{
	sed -n '/^Detailed space description for files/,/^$/p' "$1" \
		| awk 'NF > 0 && $1 != "Detailed" && $1 != "data_type"'
}

# the data type labels of the file rows, in order, on one line
row_labels()
{
	file_rows "$1" | awk '{ printf "%s%s", (NR > 1 ? " " : ""), $1 }'
}

# the fields of the row of data type $2, without the label
row_fields()
{
	file_rows "$1" | awk -v k="$2" '$1 == k { $1 = ""; sub (/^ /, ""); print; exit }'
}

# column $3 of the row of data type $2 (page unit): 1 file_count, 2 used_pages,
# 3 file_table_pages, 4 reserved_pages, 5 total_pages
row_col()
{
	row_fields "$1" "$2" | awk -v c="$3" '{ print $c }'
}

# ok when the "-" row equals the sum of the other five rows in each column (page unit)
total_is_sum()
{
	file_rows "$1" | awk '
		$1 ~ /^(INDEX|HEAP|OOS|SYSTEM|TEMP)$/ { n++; for (i = 2; i <= 6; i++) s[i] += $i }
		$1 == "-" { seen = 1; for (i = 2; i <= 6; i++) t[i] = $i }
		END {
			ok = (seen && n == 5)
			for (i = 2; i <= 6; i++) if (s[i] != t[i]) ok = 0
			print (ok ? "ok" : "nok")
		}'
}

# spacedb -p in page unit; $1 is -C or -S, $2 the output file
spacedb_pages()
{
	cubrid spacedb $1 -p --size-unit=PAGE $db > $2 2>&1
}

# the value of column $2 of SHOW HEAP OOS OF t; $1 is -C or -S
show_heap_oos()
{
	csql -u dba $1 $db -l -c "show heap oos of t" 2>&1 \
		| awk -F: -v k="$2" '$1 ~ "(^|[[:space:]])" k "[[:space:]]*$" { gsub (/[^0-9-]/, "", $2); print $2; exit }'
}

# insert row $2 of t with a value of about 200 KB of random base64 text; $1 is -C or -S
insert_oos_row()
{
	val=$(head -c 150000 /dev/urandom | base64 -w0)
	cat > oos_row.sql <<EOF
insert into t values ($2, '$val');
EOF
	csql -u dba $1 $db -i oos_row.sql > insert_$2.log 2>&1
}

# a verdict that compares two values; $1 the check, $2 the actual, $3 the expected, $4 a log
check_eq()
{
	if [ "$2" = "$3" ]; then
		write_ok
	else
		write_nok "$1: expected '$3', got '$2' ($4)"
	fi
}

rm -rf $db
mkdir $db
cd $db
cubrid_createdb --db-volume-size=20M --log-volume-size=20M $db
cd ..

cubrid server start $db || { write_nok "server start failed"; cubrid deletedb $db; finish; exit 1; }

# 1 to 3: a new database
spacedb_pages -C new.log
check_eq "1 rows of a new database" "$(row_labels new.log)" "$rows_order" new.log
check_eq "2 OOS row of a new database" "$(row_fields new.log OOS)" "0 0 0 0 0" new.log
check_eq "3 sum row of a new database" "$(total_is_sum new.log)" "ok" new.log

csql -u dba $db > setup.log 2>&1 <<'EOF'
create table t (id int primary key, v varchar);
insert into t values (1, 'small');
EOF
cnt=$(csql -u dba $db -l -c "select count(*) from t" 2>&1 | awk -F: '/count/ { gsub (/[^0-9]/, "", $2); print $2; exit }')
if [ "${cnt:-0}" -ne 1 ]; then
	write_nok setup.log
	cubrid server stop $db; cubrid deletedb $db; finish; exit 1
fi

spacedb_pages -C before.log
insert_oos_row -C 2
spacedb_pages -C after.log

# 4: the insert created the OOS file of t and its pages are under OOS
has_oos=$(show_heap_oos -C Has_oos_file)
oos_files=$(row_col after.log OOS 1)
oos_used=$(row_col after.log OOS 2)
if [ "$(row_col before.log OOS 1)" = "0" ] && [ "${has_oos:-0}" -eq 1 ] && [ "${oos_files:-0}" -eq 1 ] && [ "${oos_used:-0}" -gt 0 ]; then
	write_ok
else
	echo "4 OOS row after the first OOS value: Has_oos_file '$has_oos', file_count '$oos_files', used_pages '$oos_used'" > check4.log
	cat before.log after.log insert_2.log >> check4.log
	write_nok check4.log
fi

# 5: and not under HEAP
check_eq "5 HEAP row across the OOS insert" "$(row_fields after.log HEAP)" "$(row_fields before.log HEAP)" "before.log/after.log"

# 6: the OOS row is the OOS file of t
check_eq "6 OOS used_pages vs Oos_num_user_pages" "$oos_used" "$(show_heap_oos -C Oos_num_user_pages)" after.log

# 7
check_eq "7 sum row after the OOS insert" "$(total_is_sum after.log)" "ok" after.log

# 8 to 12: every size unit prints the OOS row in the same place and form as the HEAP row
for unit in PAGE M G T H; do
	cubrid spacedb -C -p --size-unit=$unit $db > unit_$unit.log 2>&1
	heap_nf=$(row_fields unit_$unit.log HEAP | awk '{ print NF }')
	oos_nf=$(row_fields unit_$unit.log OOS | awk '{ print NF }')
	if [ "$(row_labels unit_$unit.log)" = "$rows_order" ] && [ "${oos_nf:-0}" -gt 0 ] && [ "$oos_nf" = "$heap_nf" ]; then
		write_ok
	else
		write_nok unit_$unit.log
	fi
done

# 13: no write between the -C output above and the server stop, so -S prints the same rows
spacedb_pages -C cs.log
cubrid server stop $db
spacedb_pages -S sa.log
check_eq "13 rows of spacedb -S vs -C" "$(file_rows sa.log)" "$(file_rows cs.log)" "cs.log/sa.log"

# 14: SA mode reclaims the chain of a deleted value at commit
csql -u dba -S $db -c "delete from t where id = 2" > delete.log 2>&1
spacedb_pages -S deleted.log
recs=$(show_heap_oos -S Oos_num_recs)
oos_pages=$(show_heap_oos -S Oos_num_user_pages)
if [ "${recs:--1}" -eq 0 ] && [ "$(row_col deleted.log OOS 1)" = "1" ] && [ "$(row_col deleted.log OOS 2)" = "$oos_pages" ]; then
	write_ok
else
	echo "14 after the delete: Oos_num_recs '$recs', Oos_num_user_pages '$oos_pages'" > check14.log
	cat delete.log deleted.log >> check14.log
	write_nok check14.log
fi

# 15: and counts the pages of a value inserted again
insert_oos_row -S 3
spacedb_pages -S reinserted.log
recs=$(show_heap_oos -S Oos_num_recs)
oos_pages=$(show_heap_oos -S Oos_num_user_pages)
if [ "${recs:-0}" -gt 0 ] && [ "$(row_col reinserted.log OOS 1)" = "1" ] && [ "$(row_col reinserted.log OOS 2)" = "$oos_pages" ]; then
	write_ok
else
	echo "15 after the insert again: Oos_num_recs '$recs', Oos_num_user_pages '$oos_pages'" > check15.log
	cat insert_3.log reinserted.log >> check15.log
	write_nok check15.log
fi

cubrid deletedb $db
rm -rf $db
rm -f *.log oos_row.sql
finish
