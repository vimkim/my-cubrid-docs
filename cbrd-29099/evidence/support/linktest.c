#include "dbi.h"
#include "db_date.h"
#include "db_elo.h"
int main (void)
{
  char buf[64];
  DB_DATE d = 0;
  DB_VALUE v;
  db_make_int (&v, 1);            /* extern "C" (dbtype_function.h) */
  db_date_to_string (buf, sizeof buf, &d);   /* db_date.h, no extern "C" */
  db_elo_size ((DB_ELO *) 0);                 /* db_elo.h, no extern "C" */
  return db_get_int (&v);
}
