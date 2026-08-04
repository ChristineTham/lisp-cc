/*
 * bl - brucelisp: error.c -- error reporting and the errset escape
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <setjmp.h>
#include "bl.h"

int *ejmp;			/* innermost errset: a JBLEN int buffer */
char errbuf[256];

/* --------------------------------------------------------------- errors */

/*
 * the printf family is off limits here: varargs cross the 32/64 bit
 * int boundary in ways a k&r compiler cannot see, so messages are put
 * together by hand from fputs, putc and a number printer.
 */
diag(s)
	char *s;
{
	fputs("bl: ", stderr);
	fputs(s, stderr);
	putc('\n', stderr);
}

err(s, o)
	char *s;
	O *o;
{
	errbuf[0] = 0;
	strncat(errbuf, s, 180);
	if(o && o->t == SYM){
		strcat(errbuf, " ");
		strncat(errbuf, NM(o), 60);
	}
	if(ejmp)
		longjmp(ejmp, 1);
	diag(errbuf);
	exit(1);
}
