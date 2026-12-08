// Probe F2 (attempt 2): the pinned 1cc8b9c104 shape of heap_attrinfo_prepare_oos_insert_requests (heap_file.c:15320-15376)
// and its caller's cleanup (heap_attrinfo_insert_to_oos, 15405-15449), mirrored line for line against the REAL
// oos_small_vector.hpp at the pinned head. PATTERN probe: it exercises the pinned container, not heap_file.c itself.
// Sweeps the number of selected columns (1..40) and which operator-new call fails (none, 0..7); LeakSanitizer reports
// any payload that is malloc'd but neither held in `payloads` nor freed.
#include "oos_small_vector.hpp"
#include <cstdio>
#include <cstdlib>
#include <new>
#include <atomic>
struct RECDES { int area_size; int length; short type; char *data; };
struct oos_insert_request { char *src; std::size_t n; void *oid_out; void *stamp_out; };
static std::atomic<long> g_fail_after{-1};
static std::atomic<long> g_new_calls{0};
void *operator new (std::size_t n)
{ g_new_calls++; long f = g_fail_after.load (); if (f == 0) { g_fail_after = -1; throw std::bad_alloc (); } if (f > 0) g_fail_after = f - 1; return std::malloc (n); }
void operator delete (void *p) noexcept { std::free (p); }
void operator delete (void *p, std::size_t) noexcept { std::free (p); }

static int prepare (int n_selected, oos_small_vector<RECDES, 8> *payloads, oos_small_vector<oos_insert_request, 8> *requests)
{
  std::size_t selected_count = 0;
  for (int i = 0; i < n_selected; ++i) selected_count++;
  if (selected_count > 0)
    {
      payloads->reserve (payloads->size () + selected_count);
      requests->reserve (requests->size () + selected_count);
    }
  for (int i = 0; i < n_selected; ++i)
    {
      RECDES payload = { 0, 0, 0, nullptr };
      payload.data = (char *) std::malloc (64); payload.length = 64; payload.area_size = 64;
      oos_insert_request request = { payload.data, 64, nullptr, nullptr };
      try { payloads->push_back (payload); }
      catch (...) { std::free (payload.data); payload.data = nullptr; throw; }
      requests->push_back (request);
    }
  return 0;
}
int main ()
{
  int throws = 0, runs = 0, bad = 0;
  for (int n = 1; n <= 40; ++n)
    for (long f = -1; f <= 7; ++f)
      {
        oos_small_vector<RECDES, 8> payloads; oos_small_vector<oos_insert_request, 8> requests;
        bool threw = false; long before = g_new_calls.load ();
        g_fail_after = f;
        try { prepare (n, &payloads, &requests); } catch (const std::bad_alloc &) { threw = true; }
        g_fail_after = -1;
        long news = g_new_calls.load () - before;
        if (threw) throws++;
        // after a successful run, every payload is held and the request count matches
        if (!threw && (payloads.size () != (std::size_t) n || requests.size () != (std::size_t) n)) { bad++; std::printf ("MISMATCH n=%d f=%ld\n", n, f); }
        // push_back never allocates after reserve: allocations equal the reserve count (0 when n<=8, 2 otherwise)
        if (!threw && f == -1 && news != (n <= 8 ? 0 : 2)) { bad++; std::printf ("EXTRA-ALLOC n=%d news=%ld\n", n, news); }
        if (threw && payloads.size () != 0) { bad++; std::printf ("THREW-AFTER-PAYLOAD n=%d f=%ld held=%zu\n", n, f, payloads.size ()); }
        for (RECDES &p : payloads) std::free (p.data);
        runs++;
      }
  std::printf ("runs=%d throws=%d violations=%d\n", runs, throws, bad);
  return bad != 0;
}
