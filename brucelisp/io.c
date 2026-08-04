/*
 * bl - brucelisp: io.c -- ports and file subrs
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "bl.h"

O *fprinc(a) O *a;
{
	FILE *sv;

	sv = op;
	if(arg2(a) != nilo && arg2(a)->t == PRT)
		op = arg2(a)->u.fp;
	pr(arg1(a), 0);
	op = sv;
	return arg1(a);
}

O *fprint(a) O *a;
{
	FILE *sv;

	sv = op;
	if(arg2(a) != nilo && arg2(a)->t == PRT)
		op = arg2(a)->u.fp;
	pr(arg1(a), 1);
	op = sv;
	return arg1(a);
}

O *fterpr(a) O *a; { putc('\n', op); return nilo; }

O *ffileopen(a) O *a;
{
	FILE *f;
	O *o;

	f = fopen(nameof(arg1(a)), arg2(a)==nilo ? "r" : nameof(arg2(a)));
	if(f == 0)
		return nilo;
	o = mk(PRT);
	o->u.fp = f;
	return o;
}

O *closefn(a) O *a;
{
	O *p;

	p = arg1(a);
	if(p != nilo && p->t == PRT && p->u.fp){
		fclose(p->u.fp);
		p->u.fp = 0;
	}
	return nilo;
}

O *ffilestat(a) O *a;
{
	FILE *f;

	if((f = fopen(nameof(arg1(a)), "r")) == 0)
		return nilo;
	fclose(f);
	return tee;
}

O *readfn(a) O *a;
{
	FILE *sv;
	int sp;
	O *r, *eofv;

	eofv = D(a) != nilo ? arg2(a) : eofo;
	sv = ip;
	sp = pback;
	if(arg1(a) != nilo && arg1(a)->t == PRT)
		ip = arg1(a)->u.fp;
	pback = -2;
	r = rd();
	ip = sv;
	pback = sp;
	return r == eofo ? eofv : r;
}

O *freadc(a) O *a;
{
	FILE *f;
	int c;
	char b[2];

	f = arg1(a)!=nilo && arg1(a)->t==PRT ? arg1(a)->u.fp : stdin;
	if(f == 0 || (c = getc(f)) == EOF)
		return D(a) != nilo ? arg2(a) : eofo;
	b[0] = c;
	b[1] = 0;
	return intern(b);
}

O *fexit(a) O *a;
{
	exit(a == nilo ? 0 : (int)ival(arg1(a)));
	return nilo;
}

O *fload(a) O *a; { return loadf(nameof(arg1(a))); }

O *
loadf(nm)
	char *nm;
{
	FILE *f, *sv;
	int sp;
	O *o;
	char b[512];

	if((f = fopen(nm, "r")) == 0){
		b[0] = 0;
		strncat(b, nm, 400);
		strcat(b, ".l");
		f = fopen(b, "r");
	}
	if(f == 0)
		return nilo;
	sv = ip;
	sp = pback;
	ip = f;
	pback = -2;
	for(;;){
		o = rd();
		if(o == eofo)
			break;
		ev(o);
	}
	fclose(f);
	ip = sv;
	pback = sp;
	return tee;
}
