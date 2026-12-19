APP_ABI := arm64-v8a armeabi-v7a x86_64
APP_PLATFORM := android-24
# FR-G12: the JNI library is plain C (lpac + our glue), so it needs no C++
# runtime -- `none` stops libc++_shared.so (4 KB-aligned in NDK r27) from
# being packaged at all.
APP_STL := none
# FR-G12: 16 KB ELF alignment is set with an explicit linker flag in
# Android.mk -- NDK r27's APP_SUPPORT_FLEXIBLE_PAGE_SIZES was tried and
# still produced 4 KB-aligned segments (checked 2026-12-19).
