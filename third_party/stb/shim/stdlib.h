/* The few libc names stb_image names, with no libc behind them: memory comes
   from the program's own heap (see image.c). */
#ifndef SHIM_STDLIB_H
#define SHIM_STDLIB_H
#include <stddef.h>
static inline int abs(int x) { return x < 0 ? -x : x; }
#endif
