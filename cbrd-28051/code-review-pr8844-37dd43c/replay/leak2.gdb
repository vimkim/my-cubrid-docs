set pagination off
set breakpoint pending on
set print thread-events off
dprintf schema_manager.c:13938,"MAKE template_=%p (sm_delete_class_mop)\n",template_
dprintf schema_manager.c:13983,"REJECT path: abort_subclasses, error=%d, template_=%p\n",error,template_
dprintf classobj_free_template,"FREE %p\n",template_ptr
run
