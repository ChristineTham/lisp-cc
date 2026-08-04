/*
 * bl - brucelisp: list.c -- list and predicate subrs
 */

#include <stdio.h>
#include <string.h>
#include "bl.h"

O *
truth(x)
	int x;
{
	return x ? tee : nilo;
}

O *fcar(a) O *a; { return car(arg1(a)); }

O *fcdr(a) O *a; { return cdr(arg1(a)); }

O *fcons(a) O *a; { return cons(arg1(a), arg2(a)); }

O *flist(a) O *a; { return a; }

O *fnull(a) O *a; { return truth(arg1(a) == nilo); }

O *feq(a) O *a; { return truth(arg1(a) == arg2(a)); }

eqp(x, y)
	O *x, *y;
{
	if(x == y)
		return 1;
	if(x == 0 || y == 0)
		return 0;
	if(x->t != y->t)
		return 0;
	switch(x->t){
	case FIX: return x->u.i == y->u.i;
	case STR: return strcmp(x->u.str, y->u.str) == 0;
	case CONS: return eqp(A(x), A(y)) && eqp(D(x), D(y));
	}
	return 0;
}

O *fequal(a) O *a; { return truth(eqp(arg1(a), arg2(a))); }

O *fatom(a) O *a; { O *x; x=arg1(a); return truth(x==nilo||x->t!=CONS); }

/*
 * listp is true of nilo as well as of a cons; consp and lisp are true of
 * a cons only.  from msgs, july 1987: "(dtpr l) is the franzish (lisp l)
 * or (consp l)" -- so those were the brucelisp spellings, and dtpr was
 * the franz name being added for compatibility.  lib/franz.l defines
 * dtpr on top of these.
 */
O *flistp(a) O *a; { O *x; x=arg1(a); return truth(x==nilo||x->t==CONS); }

O *fconsp(a) O *a; { O *x; x=arg1(a); return truth(x!=nilo&&x->t==CONS); }

O *ftype(a) O *a;
{
	O *x;

	x = arg1(a);
	if(x == nilo)
		return intern("symbol");
	switch(x->t){
	case CONS: return intern("list");
	case FIX:  return intern("fixnum");
	case STR:  return intern("string");
	case SYM:  return intern("symbol");
	case PRT:  return intern("port");
	}
	return intern("binary");
}

O *ffixp(a) O *a; { O *x; x=arg1(a); return truth(x!=nilo&&x->t==FIX); }

O *fstringp(a) O *a; { O *x; x=arg1(a); return truth(x!=nilo&&x->t==STR); }

O *frplaca(a) O *a; { O *x; x=arg1(a); A(x)=arg2(a); return x; }

O *frplacd(a) O *a; { O *x; x=arg1(a); D(x)=arg2(a); return x; }

O *flength(a) O *a; { return fix((long)length(arg1(a))); }

O *fnth(a) O *a;
{
	O *l;
	long n;

	n = ival(arg1(a));
	l = arg2(a);
	while(n-- > 0 && l != nilo)
		l = cdr(l);
	return car(l);
}

O *fnthcdr(a) O *a;
{
	O *l;
	long n;

	n = ival(arg1(a));
	l = arg2(a);
	while(n-- > 0 && l != nilo)
		l = cdr(l);
	return l;
}

O *fmemq(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nilo; l = cdr(l))
		if(A(l) == x)
			return l;
	return nilo;
}

O *fmember(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nilo; l = cdr(l))
		if(eqp(A(l), x))
			return l;
	return nilo;
}

O *fassoc(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nilo; l = cdr(l))
		if(A(l)->t == CONS && eqp(A(A(l)), x))
			return A(l);
	return nilo;
}

O *
copylist(l)
	O *l;
{
	if(l == nilo || l->t != CONS)
		return l;
	return cons(A(l), copylist(D(l)));
}

O *fappend(a) O *a;
{
	O *r, *l, *p;

	if(a == nilo)
		return nilo;
	if(D(a) == nilo)
		return A(a);
	r = copylist(A(a));
	l = fappend(D(a));
	if(r == nilo)
		return l;
	for(p = r; D(p) != nilo; p = D(p))
		;
	D(p) = l;
	return r;
}

O *fnconc(a) O *a;
{
	O *r, *l, *p;

	r = nilo;
	for(; a != nilo; a = D(a)){
		l = A(a);
		if(l == nilo)
			continue;
		if(r == nilo){
			r = l;
			continue;
		}
		for(p = r; D(p) != nilo && D(p)->t == CONS; p = D(p))
			;
		D(p) = l;
	}
	return r;
}

O *freverse(a) O *a;
{
	O *r, *l;

	r = nilo;
	for(l = arg1(a); l != nilo; l = cdr(l))
		r = cons(A(l), r);
	return r;
}

O *fmapcar(a) O *a;
{
	O *f, *l, *hd, *tl, *o;

	f = arg1(a);
	hd = nilo;
	tl = 0;
	for(l = arg2(a); l != nilo; l = cdr(l)){
		o = cons(ap(f, cons(A(l), nilo)), nilo);
		if(tl)
			D(tl) = o;
		else
			hd = o;
		tl = o;
	}
	return hd;
}

O *fmapc(a) O *a;
{
	O *f, *l;

	f = arg1(a);
	for(l = arg2(a); l != nilo; l = cdr(l))
		ap(f, cons(l, nilo));
	return nilo;
}

O *fassq(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nilo; l = cdr(l))
		if(A(l)->t == CONS && A(A(l)) == x)
			return A(l);
	return nilo;
}

/* delq strips by eq, delete by equal; both are destructive */
O *fdelq(a) O *a;
{
	O *x, *l, *p;

	x = arg1(a);
	l = arg2(a);
	while(l != nilo && A(l) == x)
		l = D(l);
	for(p = l; p != nilo && D(p) != nilo; ){
		if(A(D(p)) == x)
			D(p) = D(D(p));
		else
			p = D(p);
	}
	return l;
}

O *fdelete(a) O *a;
{
	O *x, *l, *p;

	x = arg1(a);
	l = arg2(a);
	while(l != nilo && eqp(A(l), x))
		l = D(l);
	for(p = l; p != nilo && D(p) != nilo; ){
		if(eqp(A(D(p)), x))
			D(p) = D(D(p));
		else
			p = D(p);
	}
	return l;
}

O *fnreverse(a) O *a;
{
	O *l, *prev, *nx;

	prev = nilo;
	for(l = arg1(a); l != nilo && l->t == CONS; l = nx){
		nx = D(l);
		D(l) = prev;
		prev = l;
	}
	return prev;
}

O *flast(a) O *a;
{
	O *l;

	l = arg1(a);
	if(l == nilo)
		return nilo;
	while(D(l) != nilo && D(l)->t == CONS)
		l = D(l);
	return l;
}

O *
subst1(nw, old, tree)
	O *nw, *old, *tree;
{
	if(eqp(tree, old))
		return nw;
	if(tree == nilo || tree->t != CONS)
		return tree;
	return cons(subst1(nw, old, A(tree)), subst1(nw, old, D(tree)));
}

O *fsubst(a) O *a;
{
	return subst1(arg1(a), arg2(a), arg3(a));
}

O *fnot(a) O *a; { return truth(arg1(a) == nilo); }

/* ------------------------------------------------------------- c[ad]+r */

O *
cxr(o, s)
	O *o;
	char *s;
{
	char *p;

	for(p = s + strlen(s) - 1; p >= s; p--)
		o = *p == 'a' ? car(o) : cdr(o);
	return o;
}

O *fcaar(a) O *a; { return cxr(arg1(a), "aa"); }

O *fcadr(a) O *a; { return cxr(arg1(a), "ad"); }

O *fcdar(a) O *a; { return cxr(arg1(a), "da"); }

O *fcddr(a) O *a; { return cxr(arg1(a), "dd"); }

O *fcaddr(a) O *a; { return cxr(arg1(a), "add"); }

O *fcdddr(a) O *a; { return cxr(arg1(a), "ddd"); }

O *fcddar(a) O *a; { return cxr(arg1(a), "dda"); }

O *fcadar(a) O *a; { return cxr(arg1(a), "ada"); }

O *fcaadr(a) O *a; { return cxr(arg1(a), "aad"); }

O *fcdadr(a) O *a; { return cxr(arg1(a), "dad"); }

O *fcaddar(a) O *a; { return cxr(arg1(a), "adda"); }

O *fcadddr(a) O *a; { return cxr(arg1(a), "addd"); }

O *fcddddr(a) O *a; { return cxr(arg1(a), "dddd"); }
