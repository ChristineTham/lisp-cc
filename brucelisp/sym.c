/*
 * bl - brucelisp: sym.c -- symbols: property lists, names and friends
 */

#include <stdio.h>
#include <string.h>
#include "bl.h"

char nmbuf[64];			/* nameof's fixnum buffer */

char *
nameof(o)
	O *o;
{
	if(o == 0 || o == nilo)
		return o == nilo ? "nil" : "";
	switch(o->t){
	case SYM: return NM(o);
	case STR: return o->u.str;
	case FIX: sprintf(nmbuf, "%ld", o->u.i); return nmbuf;
	}
	err("no print name", o);
	return "";
}

O *fget(a) O *a;
{
	O *s, *i, *p;

	s = arg1(a);
	i = arg2(a);
	if(s == 0 || s->t != SYM)
		return nilo;
	for(p = PL(s); p && p != nilo; p = D(D(p)))
		if(A(p) == i)
			return A(D(p));
	return nilo;
}

O *fputprop(a) O *a;
{
	O *s, *v, *i, *p;

	s = arg1(a);
	v = arg2(a);
	i = arg3(a);
	if(s->t != SYM)
		err("putprop on non-symbol", s);
	for(p = PL(s); p && p != nilo; p = D(D(p)))
		if(A(p) == i){
			A(D(p)) = v;
			return v;
		}
	PL(s) = cons(i, cons(v, PL(s) ? PL(s) : nilo));
	return v;
}

O *fremprop(a) O *a;
{
	O *s, *i, *p, *q;

	s = arg1(a);
	i = arg2(a);
	if(s->t != SYM)
		return nilo;
	q = 0;
	for(p = PL(s); p && p != nilo; p = D(D(p))){
		if(A(p) == i){
			if(q)
				D(D(q)) = D(D(p));
			else
				PL(s) = D(D(p));
			return tee;
		}
		q = p;
	}
	return nilo;
}

O *fplist(a) O *a; { O *s; s=arg1(a); return s->t==SYM&&PL(s)?PL(s):nilo; }

O *fgetd(a) O *a; { O *s; s=arg1(a); return s->t==SYM&&FN(s)?FN(s):nilo; }

O *fputd(a) O *a; { O *s; s=arg1(a); FN(s)=arg2(a); return arg2(a); }

O *fboundp(a) O *a; { O *s; s=arg1(a); return truth(s->t==SYM&&VL(s)!=0); }

O *fset(a) O *a;
{
	O *s;

	s = arg1(a);
	if(s->t != SYM)
		err("set of non-symbol", s);
	VL(s) = arg2(a);
	return arg2(a);
}

static int gsn;

O *fgensym(a) O *a;
{
	char b[8];
	int n, i;

	b[0] = 'g';
	n = gsn;
	gsn = gsn + 1;
	for(i = 5; i > 0; i--){
		b[i] = '0' + n%10;
		n = n/10;
	}
	b[6] = 0;
	return intern(b);
}

O *fconcat(a) O *a;
{
	char b[2048];

	b[0] = 0;
	for(; a != nilo; a = D(a))
		strncat(b, nameof(A(a)), 2000);
	return intern(b);
}

O *fimplode(a) O *a;
{
	char b[2048];
	O *l;

	b[0] = 0;
	for(l = arg1(a); l != nilo; l = cdr(l))
		strncat(b, nameof(A(l)), 2000);
	if(b[0] == 0)
		return nilo;
	return intern(b);
}

O *fexplode(a) O *a;
{
	char *p, b[2];
	O *hd, *tl, *o;

	hd = nilo;
	tl = 0;
	b[1] = 0;
	for(p = nameof(arg1(a)); *p; p++){
		b[0] = *p;
		o = cons(intern(b), nilo);
		if(tl)
			D(tl) = o;
		else
			hd = o;
		tl = o;
	}
	return hd;
}

O *fgetpname(a) O *a; { return mkstr(nameof(arg1(a))); }

O *fascii(a) O *a;
{
	char b[2];

	b[0] = (char)ival(arg1(a));
	b[1] = 0;
	return intern(b);
}

O *fsubstring(a) O *a;
{
	char b[4096];
	char *s;
	long i, n;

	s = nameof(arg1(a));
	i = ival(arg2(a));
	n = D(D(a)) != nilo ? ival(arg3(a)) : (long)strlen(s);
	if(i < 1)
		i = 1;
	if(i > (long)strlen(s) || n <= 0)
		return mkstr("");
	s += i - 1;
	if(n > (long)strlen(s))
		n = strlen(s);
	strncpy(b, s, (int)n);
	b[n] = 0;
	return mkstr(b);
}

/*
 * maknum gives an arbitrary but stable order to objects that have none.
 * type.l keys its distinguished type tree on it.  nothing moves here --
 * there is no collector -- so the order holds for the life of the run.
 */
O *fmaknum(a) O *a; { O *x; x=arg1(a); return fix(x==nilo?0L:(long)x); }
