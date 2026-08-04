/* stdio.h -- just enough libc for brucelisp, K&R style.
 *
 * Shared by two compilers: clang (built with -nostdinc -Iinclude
 * -fno-builtin) and the 1987 Tiny C compiler (bin/cc runs the system
 * cpp over this file, so #if and #define never reach the compiler).
 *
 * No printf family, deliberately. Varargs cross the 32/64-bit int
 * boundary in ways a K&R compiler cannot see; every caller here uses
 * putc/fputs and a hand-rolled number printer instead.
 *
 * FILE is opaque -- these programs only ever hold pointers to one.
 */
#ifndef TC_STDIO_H
#define TC_STDIO_H

#define EOF (-1)
#define NULL 0

typedef int FILE;

#if defined(__APPLE__)
extern FILE *__stdinp, *__stdoutp, *__stderrp;
#define stdin  __stdinp
#define stdout __stdoutp
#define stderr __stderrp
#else
extern FILE *stdin, *stdout, *stderr;
#endif

extern FILE *fopen();
extern int fclose();
extern int fgetc();
extern int getc();
extern int getchar();
extern int fputc();
extern int putc();
extern int putchar();
extern int fputs();
extern int fflush();
extern int ungetc();

/* The printf family, for clang only: it must see real varargs
 * prototypes, or an implicit call would pass arguments where the host
 * ABI does not look for them.  The 1987 compiler never sees these --
 * under -lv7 it gets the v7 library's own printf, built on a
 * register-file convention instead of varargs (libv7/README), and
 * against this header it has no printf at all. */
#ifndef __TINYC__
extern int printf(const char *, ...);
extern int fprintf(FILE *, const char *, ...);
extern int sprintf(char *, const char *, ...);
#endif

#endif
