/*
 * bl - brucelisp: atom.c -- the oblist: hashing and interning
 */

#include <stdio.h>
#include <string.h>
#include "bl.h"

O *oblist[1021];

/* -------------------------------------------------------------- symbols */

hash(s)
	char *s;
{
	long h;

	for(h = 0; *s; s++)
		h = h*31 + (*s & 0xff);
	if(h < 0)			/* the multiply wraps; int is signed here */
		h = -h;
	return h % 1021;
}

O *
intern(s)
	char *s;
{
	O *o;
	int h;

	h = hash(s);
	for(o = oblist[h]; o; o = o->u.s.nx)
		if(strcmp(NM(o), s) == 0)
			return o;
	o = mk(SYM);
	NM(o) = strsave(s);
	VL(o) = 0;
	PL(o) = 0;
	FN(o) = 0;
	o->u.s.bd = 0;
	o->u.s.nx = oblist[h];
	oblist[h] = o;
	return o;
}
