/* setjmp.h -- see include/stdio.h for the ground rules.
 *
 * There is no jmp_buf type here. Declare the buffer as
 *
 *	int env[JBLEN];
 *
 * and pass it bare -- an array name decays to a pointer. JBLEN of 128
 * ints is 512 bytes under the Tiny C compiler and 512 under clang,
 * comfortably above Darwin's 192 and glibc's 312.
 *
 * setjmp may appear only in the forms ANSI blesses --
 * if (setjmp(e)) ..., setjmp(e) == 0, plain setjmp(e); -- which is
 * also exactly what a stack-machine code generator can support: at
 * the moment of the call no expression temporaries are live, so the
 * second return finds the world it left.
 *
 * The returns_twice attribute matters only to clang, whose optimiser
 * otherwise caches values across the call; the Tiny C compiler keeps
 * nothing in registers across a statement, so every local is
 * effectively volatile there.
 */
#ifndef TC_SETJMP_H
#define TC_SETJMP_H

#define JBLEN 128

#if defined(__TINYC__)
extern int setjmp();
extern void longjmp();
#else
extern int setjmp() __attribute__((returns_twice));
extern void longjmp() __attribute__((noreturn));
#endif

#endif
