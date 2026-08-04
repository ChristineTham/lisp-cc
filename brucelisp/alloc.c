/*
 * bl - brucelisp: alloc.c -- storage: cells, strings and the small fixnum table
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "bl.h"

char *
al(n)
	int n;
{
	char *p;

	if((p = malloc(n)) == 0){
		diag("out of memory");
		exit(2);
	}
	return p;
}

/*
 * cells come from malloc a page at a time, bibop style, the way
 * franz carved its heap.  a lisp with no collector that asked
 * malloc for every cons would make v7's first-fit allocator walk
 * its whole arena once per cell.
 */
#define NCELL 4096

O *
mk(t)
	int t;
{
	static O *pool;
	static int npool;
	O *o;

	if(npool == 0){
		pool = (O *)al(NCELL * sizeof(O));
		npool = NCELL;
	}
	o = pool;
	pool++;
	npool--;
	o->t = t;
	return o;
}

O *
cons(a, d)
	O *a, *d;
{
	O *o;

	o = mk(CONS);
	A(o) = a;
	D(o) = d;
	return o;
}

/*
 * small fixnums are unique, so eq works on them.  franz did this with
 * bibop; here a plain table is enough.  mkrexpr.l depends on it --
 * mkexprnam asks (eq count 1) where count came out of add1.
 */
#define NSMALL 4096

O *smallv[2*NSMALL+1];

O *
fix(v)
	long v;
{
	O *o;
	int sm;

	sm = v >= -NSMALL && v <= NSMALL;
	if(sm && (o = smallv[v+NSMALL]) != 0)
		return o;
	o = mk(FIX);
	o->u.i = v;
	if(sm)
		smallv[v+NSMALL] = o;
	return o;
}

char *
strsave(s)
	char *s;
{
	char *p;

	p = al(strlen(s) + 1);
	strcpy(p, s);
	return p;
}

O *
mkstr(s)
	char *s;
{
	O *o;

	o = mk(STR);
	o->u.str = strsave(s);
	return o;
}

O *
list2(a, b)
	O *a, *b;
{
	return cons(a, cons(b, nilo));
}

O *
list3(a, b, c)
	O *a, *b, *c;
{
	return cons(a, cons(b, cons(c, nilo)));
}
