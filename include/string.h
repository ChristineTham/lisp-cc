/* string.h -- see include/stdio.h for the ground rules.
 * strlen returns long: size_t is 64-bit on both targets, and long is
 * the one type that is 8 bytes under clang and the Tiny C compiler
 * alike (Tiny C folds long to its 8-byte int). */
#ifndef TC_STRING_H
#define TC_STRING_H

extern long strlen();
extern int strcmp();
extern int strncmp();
extern char *strcpy();
extern char *strncpy();
extern char *strcat();
extern char *strncat();

#endif
