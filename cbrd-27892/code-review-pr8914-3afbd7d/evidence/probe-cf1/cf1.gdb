set pagination off
set breakpoint pending on
set $obj = 0
break tr_before_object
commands
  silent
  up
  printf "=== tr_before_object: event-frame obt_apply_assignments\n"
  print was_dirty
  print cleaned
  print object
  print object->dirty
  print object->pinned
  print object->decached
  print (void*)mobj
  print (void*)object->object
  print object->oid_info.oid
  set $obj = object
  continue
end
break locator_mflush
commands
  silent
  if $obj != 0 && mop == $obj
    printf "=== locator_mflush visits the outer template's mop: dirty=%d pinned=%d decached=%d\n", mop->dirty, mop->pinned, mop->decached
    bt 8
  end
  continue
end
run
