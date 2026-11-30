#include <cassert>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <sys/select.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

#include LA_SRC

// Fake class & schema objects for wrapped catalog/locator calls
static OID g_fake_class_oid = { 0, 100, 1 };
static SM_CLASS g_fake_sm_class;
static DB_OBJECT g_fake_class_obj;

static int g_db_find_class_fail_countdown = 0;
static int g_db_find_class_fail_err = NO_ERROR;
static bool g_fail_next_malloc = false;

struct FlushCapture
{
  int call_index;
  std::vector<int> operations;
  int num_unflushed_at_call;
  bool pending_oos_flush_at_call;
};
static std::vector<FlushCapture> g_flushes;

extern "C"
{
  void *__real_malloc (size_t sz);
  void *__wrap_malloc (size_t sz)
  {
    if (g_fail_next_malloc)
      {
        g_fail_next_malloc = false;
        return NULL;
      }
    return __real_malloc (sz);
  }

  int __wrap_select (int nfds, fd_set *readfds, fd_set *writefds, fd_set *exceptfds, struct timeval *timeout)
  {
    // Skip LA_SLEEP(10, 0) delays immediately in probe
    return 0;
  }

  DB_OBJECT *__real_db_find_class (const char *name);
  DB_OBJECT *__wrap_db_find_class (const char *name)
  {
    if (g_db_find_class_fail_countdown > 0)
      {
        g_db_find_class_fail_countdown--;
        er_set (ER_ERROR_SEVERITY, ARG_FILE_LINE, g_db_find_class_fail_err, 0);
        return NULL;
      }
    memset (&g_fake_sm_class, 0, sizeof (g_fake_sm_class));
    memset (&g_fake_class_obj, 0, sizeof (g_fake_class_obj));
    return &g_fake_class_obj;
  }
  static int g_au_fetch_fail_countdown = 0;
  int __wrap__Z14au_fetch_classP9db_objectPP8sm_class12au_fetchmode7DB_AUTH (DB_OBJECT *obj, SM_CLASS **cls,
                                                                             au_fetchmode mode, DB_AUTH auth)
  {
    if (g_au_fetch_fail_countdown > 0)
      {
        g_au_fetch_fail_countdown--;
        er_set (ER_ERROR_SEVERITY, ARG_FILE_LINE, ER_PAGE_LATCH_TIMEDOUT, 0);
        return ER_PAGE_LATCH_TIMEDOUT;
      }
    *cls = &g_fake_sm_class;
    return NO_ERROR;
  }

  int __wrap__Z16sm_flush_objectsP9db_object (DB_OBJECT *obj)
  {
    return NO_ERROR;
  }

  int __wrap__Z25sm_partitioned_class_typeP9db_objectPiPcPPS0_ (DB_OBJECT *obj, int *ptype, char *pname,
                                                                 DB_OBJECT **part)
  {
    *ptype = DB_NOT_PARTITIONED_CLASS;
    return NO_ERROR;
  }

  OID *__wrap__Z6ws_oidP9db_object (DB_OBJECT *obj)
  {
    return &g_fake_class_oid;
  }

  int __wrap__ZN12locator_repl22locator_repl_flush_allEv (locator_repl *self)
  {
    FlushCapture cap;
    cap.call_index = (int) g_flushes.size ();
    cap.num_unflushed_at_call = la_Info.num_unflushed;
    cap.pending_oos_flush_at_call = la_Info.pending_oos_flush;
    while (WS_REPL_OBJ *obj = self->ws_get_repl_obj_from_list ())
      {
        cap.operations.push_back (obj->operation);
        self->ws_free_repl_obj (obj);
      }
    g_flushes.push_back (cap);
    return NO_ERROR;
  }
}

static void
setup_probe_env (int page_size)
{
  db_set_client_type (DB_CLIENT_TYPE_LOG_APPLIER);
  er_init (NULL, ER_NEVER_EXIT);
  memset (&la_Info, 0, sizeof (la_Info));
  la_Info.act_log.db_iopagesize = page_size;
  la_Info.act_log.db_logpagesize = page_size;
  la_Info.cache_buffer_size = 16;
  la_Info.db_lockf_vdes = 1; // bypass fileio_lock_la_dbname
  la_Info.rec_type = (char *) __real_malloc (sizeof (INT16));
  la_Info.cache_pb = la_init_cache_pb ();
  assert (la_Info.cache_pb != NULL);
  int rc = la_init_cache_log_buffer (la_Info.cache_pb, 16, SIZEOF_LA_CACHE_LOG_BUFFER (page_size));
  assert (rc == NO_ERROR);
  la_recdes_pool.is_initialized = false;
  rc = la_init_recdes_pool (page_size, LA_MAX_UNFLUSHED_REPL_ITEMS);
  assert (rc == NO_ERROR);
  __gv_loc_repl.ws_init_repl_objs ();
  LSA_SET_NULL (&la_Info.last_committed_lsa);
  LSA_SET_NULL (&la_Info.last_committed_rep_lsa);
  LSA_SET_NULL (&la_Info.committed_lsa);
  LSA_SET_NULL (&la_Info.committed_rep_lsa);
}

static void
teardown_probe_env ()
{
  __gv_loc_repl.ws_clear_all_repl_objs ();
  la_clear_recdes_pool ();
  if (la_Info.rec_type)
    {
      free_and_init (la_Info.rec_type);
    }
  if (la_Info.cache_pb)
    {
      if (la_Info.cache_pb->hash_table)
        {
          mht_destroy (la_Info.cache_pb->hash_table);
          la_Info.cache_pb->hash_table = NULL;
        }
      if (la_Info.cache_pb->buffer_area)
        {
          free_and_init (la_Info.cache_pb->buffer_area);
        }
      if (la_Info.cache_pb->log_buffer)
        {
          free_and_init (la_Info.cache_pb->log_buffer);
        }
      free_and_init (la_Info.cache_pb);
    }
  for (int i = 0; i < la_Info.repl_cnt; i++)
    {
      if (la_Info.repl_lists[i])
        {
          free_and_init (la_Info.repl_lists[i]);
        }
    }
  if (la_Info.repl_lists)
    {
      free_and_init (la_Info.repl_lists);
    }
}

static LA_CACHE_BUFFER *
register_synthetic_log_page (LOG_PAGEID pageid, int page_size)
{
  size_t sz = sizeof (LA_CACHE_BUFFER) + page_size;
  LA_CACHE_BUFFER *cb = (LA_CACHE_BUFFER *) calloc (1, sz);
  assert (cb != NULL);
  cb->fix_count = 0;
  cb->pageid = pageid;
  cb->logpage.hdr.logical_pageid = pageid;
  cb->logpage.hdr.offset = 0;
  const void *put = mht_put (la_Info.cache_pb->hash_table, &cb->pageid, cb);
  assert (put != NULL);
  return cb;
}

static void
write_redo_record_on_page (LA_CACHE_BUFFER *cb, PGLENGTH offset, TRANID trid, LOG_LSA forw_lsa, unsigned int rcvindex,
                           INT16 rec_type, const void *payload, int payload_len)
{
  char *base = cb->logpage.area;
  LOG_RECORD_HEADER *lrec = (LOG_RECORD_HEADER *) (base + offset);
  memset (lrec, 0, sizeof (*lrec));
  lrec->trid = trid;
  lrec->type = LOG_REDO_DATA;
  lrec->forw_lsa = forw_lsa;
  LSA_SET_NULL (&lrec->prev_tranlsa);
  LSA_SET_NULL (&lrec->back_lsa);

  PGLENGTH cur = DB_ALIGN (offset + (PGLENGTH) sizeof (LOG_RECORD_HEADER), MAX_ALIGNMENT);
  LOG_REC_REDO *redo = (LOG_REC_REDO *) (base + cur);
  memset (redo, 0, sizeof (*redo));
  redo->data.rcvindex = (LOG_RCVINDEX) rcvindex;
  redo->data.volid = 0;
  redo->data.pageid = 77;
  redo->data.offset = 3;
  redo->length = (int) sizeof (INT16) + payload_len;

  cur = DB_ALIGN (cur + (PGLENGTH) sizeof (LOG_REC_REDO), MAX_ALIGNMENT);
  memcpy (base + cur, &rec_type, sizeof (INT16));
  memcpy (base + cur + sizeof (INT16), payload, payload_len);
}

static LA_ITEM *
make_test_item (int tranid, int item_type, LOG_LSA lsa, LOG_LSA target_lsa, int pk)
{
  LA_ITEM *item = (LA_ITEM *) calloc (1, sizeof (LA_ITEM));
  item->log_type = LOG_REPLICATION_DATA;
  item->item_type = item_type;
  item->lsa = lsa;
  item->target_lsa = target_lsa;
  size_t cname_len = 3;
  item->class_name = (char *) db_private_alloc (NULL, cname_len);
  memcpy (item->class_name, "t1", cname_len);
  item->packed_key_value_length = 8;
  item->packed_key_value = (char *) calloc (1, item->packed_key_value_length);
  db_make_int (&item->key, pk);
  return item;
}


/* mode 0: no fault; mode 1: one retryable fault in db_find_class (the call this PR changed);
 * mode 2: one retryable fault in au_fetch_class inside la_repl_add_object (unchanged by this PR) */
static void
run_case (int mode)
{
  setup_probe_env (16384);
  g_flushes.clear ();
  LA_CACHE_BUFFER *pg2 = register_synthetic_log_page (2, 16384);
  LA_CACHE_BUFFER *pg3 = register_synthetic_log_page (3, 16384);
  std::vector<char> chunk1 (OOS_RECORD_HEADER_SIZE + 500, 'T');
  OOS_RECORD_HEADER h1 = { 2000, 1, OID_INITIALIZER, NULL_LSA, NULL_LSA };
  memcpy (chunk1.data (), &h1, OOS_RECORD_HEADER_SIZE);
  std::vector<char> chunk0 (OOS_RECORD_HEADER_SIZE + 1500, 'H');
  OOS_RECORD_HEADER h0 = { 2000, 0, OID_INITIALIZER, NULL_LSA, NULL_LSA };
  memcpy (chunk0.data (), &h0, OOS_RECORD_HEADER_SIZE);
  LOG_LSA head_lsa = { 3, 0 };
  LOG_LSA null_lsa = NULL_LSA;
  write_redo_record_on_page (pg2, 0, 10, head_lsa, RVOOS_INSERT, REC_HOME, chunk1.data (), (int) chunk1.size ());
  write_redo_record_on_page (pg3, 0, 10, null_lsa, RVOOS_INSERT, REC_HOME, chunk0.data (), (int) chunk0.size ());
  LA_APPLY *apply = la_add_apply_list (10);
  LA_ITEM *dummy_item = make_test_item (10, RVREPL_DUMMY_OOS_RECORD, { 1, 10 }, null_lsa, 1);
  LA_ITEM *oos_item = make_test_item (10, RVREPL_OOS_INSERT, { 1, 20 }, { 2, 0 }, 1);
  dummy_item->next = oos_item;
  oos_item->prev = dummy_item;
  apply->head = dummy_item;
  apply->tail = oos_item;
  apply->num_items = 2;
  g_db_find_class_fail_countdown = (mode == 1) ? 1 : 0;
  g_db_find_class_fail_err = ER_PAGE_LATCH_TIMEDOUT;
  g_au_fetch_fail_countdown = (mode == 2) ? 1 : 0;
  LOG_LSA commit_lsa = { 1, 100 };
  int total_rows = 0;
  int err = la_apply_repl_log (10, LOG_COMMIT, &commit_lsa, &total_rows, NULL_PAGEID);
  int nq = 0, len = -1;
  while (WS_REPL_OBJ *q = __gv_loc_repl.ws_get_repl_obj_from_list ())
    {
      nq++;
      len = q->recdes ? q->recdes->length : -1;
      __gv_loc_repl.ws_free_repl_obj (q);
    }
  printf ("%s mode=%d (%s): apply_err=%d queued_objs=%d queued_len=%d expected_len=%d num_unflushed=%d\n",
          LA_LABEL, mode, mode == 0 ? "no fault" : mode == 1 ? "db_find_class fault" : "au_fetch_class fault",
          err, nq, len, (int) OOS_RECORD_HEADER_SIZE + 2000, la_Info.num_unflushed);
  free (pg2);
  free (pg3);
  teardown_probe_env ();
}

/* F-02 scenario: 200 unflushed items ending in an OOS item (pending_oos_flush), then the owning heap insert
 * fails once. fmode 1 = db_find_class fault, 2 = au_fetch_class fault. */
static void
run_f02_case (int fmode)
{
  setup_probe_env (16384);
  g_flushes.clear ();
  OID fake_oid = { 0, 100, 1 };
  std::vector<char> pkey (8, 0);
  for (int i = 0; i < LA_MAX_UNFLUSHED_REPL_ITEMS; i++)
    {
      RECDES *r = la_assign_recdes_from_pool ();
      r->length = 32;
      memset (r->data, 0x11, 32);
      int op = (i == LA_MAX_UNFLUSHED_REPL_ITEMS - 1) ? LC_FLUSH_INSERT_OOS : LC_FLUSH_INSERT;
      (void) __gv_loc_repl.ws_add_to_repl_obj_list (&fake_oid, pkey.data (), 8, r, op, false, NULL, 0, false);
      la_Info.num_unflushed++;
    }
  la_Info.pending_oos_flush = true;
  LA_CACHE_BUFFER *pg4 = register_synthetic_log_page (4, 16384);
  char heap_payload[64];
  memset (heap_payload, 0, sizeof (heap_payload));
  write_redo_record_on_page (pg4, 0, 20, NULL_LSA, RVHF_INSERT, REC_HOME, heap_payload, sizeof (heap_payload));
  LA_APPLY *apply = la_add_apply_list (20);
  LA_ITEM *heap_item = make_test_item (20, RVREPL_DATA_INSERT, { 1, 200 }, { 4, 0 }, 2);
  apply->head = apply->tail = heap_item;
  apply->num_items = 1;
  g_db_find_class_fail_countdown = (fmode == 1) ? 1 : 0;
  g_db_find_class_fail_err = ER_PAGE_LATCH_TIMEDOUT;
  g_au_fetch_fail_countdown = (fmode == 2) ? 1 : 0;
  LOG_LSA commit_lsa = { 1, 300 };
  int total_rows = 0;
  int err = la_apply_repl_log (20, LOG_COMMIT, &commit_lsa, &total_rows, NULL_PAGEID);
  int remaining = 0;
  while (WS_REPL_OBJ *q = __gv_loc_repl.ws_get_repl_obj_from_list ())
    {
      remaining++;
      __gv_loc_repl.ws_free_repl_obj (q);
    }
  printf ("%s F02 fmode=%d (%s): apply_err=%d flush_calls=%zu", LA_LABEL, fmode,
          fmode == 1 ? "db_find_class fault" : "au_fetch_class fault", err, g_flushes.size ());
  for (size_t i = 0; i < g_flushes.size (); i++)
    printf (" [flush%zu objs=%zu last_op=%d]", i, g_flushes[i].operations.size (), g_flushes[i].operations.back ());
  printf (" heap_row_queued_after=%d (LC_FLUSH_INSERT_OOS=%d)\n", remaining, LC_FLUSH_INSERT_OOS);
  free (pg4);
  teardown_probe_env ();
}

int
main ()
{
  setvbuf (stdout, NULL, _IONBF, 0);
  run_case (0);
  run_case (1);
  run_case (2);
  run_f02_case (1);
  run_f02_case (2);
  return 0;
}
