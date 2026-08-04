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

diag(s)
	char *s;
{
	fprintf(stderr, "bl: %s\n", s);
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
