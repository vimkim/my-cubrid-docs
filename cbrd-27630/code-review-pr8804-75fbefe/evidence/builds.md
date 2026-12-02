# Coordinator builds at head 75fbefec84c2e2496de67d57e728279e0c9c4162

Command: `cmake --preset <preset> -DCMAKE_INSTALL_PREFIX=<scratch> && cmake --build build_preset_<preset> --target cubrid -j 24` (no install).

## release_gcc_nounit (RelWithDebInfo)
```
[414/415] Linking CXX shared library cubrid/libcubrid.so.11.5
[415/415] Creating library symlink cubrid/libcubrid.so
exit=0
```
Warnings in changed files (src/storage/page_buffer.c, page_buffer.h, file_manager.c): 0

## debug_gcc_nounit (Debug)
```
[414/415] Linking CXX shared library cubrid/libcubrid.so.11.5
[415/415] Creating library symlink cubrid/libcubrid.so
exit=0
```
Warnings in changed files (src/storage/page_buffer.c, page_buffer.h, file_manager.c): 0
