CF-1 precondition probe (base-equivalent, no head build: compiling forbidden by user on 2026-12-11).
Install: /home/vimkim/.cub/install/CBRD-28278/debug_gcc = CUBRID 11.5.0.3371-1a586da (develop-based, contains b79bb0d339/#8636 was_dirty logic;
  object_template.c identical to base bb59e59b; locator_cl.c/work_space.c/trigger_manager.c diffs vs base unrelated to this path). SA mode, scratch DB.
Schema u1.sql; statement u3.sql (UPDATE tu SET x = x + 10; ROLLBACK); gdb script cf1.gdb; output cf1-gdb-base.txt. gdb exit 0.
Observed (3rd BEFORE-trigger hit = outer template of row 2, OID 0|5377|2):
  was_dirty = true, cleaned = false, object->dirty=1, pinned=0, decached=0, mobj == object->object.
  Then do_flush_before_trigger -> locator_all_flush -> ws_map_dirty -> locator_mflush(mop == that object): dirty=1 pinned=0.
Head diff locator_cl.c: decache_lob = !WS_ISPINNED(mop) && locator_class_has_lob_attribute(class) -> ws_decache(mop) at exactly this call.
Head-only remainder (source-traced, not executed): ws_decache frees mobj; trigger action evaluates obj.id -> db_get refetch -> ws_mop resets decached=0
  (work_space.c:716); obt_apply_assignments skips refetch (object_template.c:2539) and writes through freed mobj (2579ff).
Base result of u2.sql: (1,10,0),(2,10,1) correct on both cc94778 and 1a586da.
Decisive next check (needs head build): run u1/u2 under valgrind or gdb break object_template.c:2563 printing mobj vs object->object.
