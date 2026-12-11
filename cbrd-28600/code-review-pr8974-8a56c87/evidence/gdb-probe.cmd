set pagination off
set breakpoint pending on
break catalog_class.c:3375
commands
silent
printf "offset_size=%d\n", offset_size
bt 6
continue
end
run
