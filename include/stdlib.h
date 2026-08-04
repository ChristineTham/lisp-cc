/* stdlib.h -- see include/stdio.h for the ground rules. */
#ifndef TC_STDLIB_H
#define TC_STDLIB_H

extern char *malloc();
extern long atol();
extern long strtol();

#if defined(__TINYC__)
extern void exit();
#else
extern void exit() __attribute__((noreturn));
#endif

#endif
