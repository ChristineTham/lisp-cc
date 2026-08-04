/*
 * bl - brucelisp: eval.c -- the evaluator: binding, application, prog, catch state
 */

#include <stdio.h>
#include <setjmp.h>
#include "bl.h"

#define NBIND 20000
O *bsym[NBIND], *bval[NBIND];	/* the shallow binding stack */
int bsp;

O *lexargv[256];		/* the lexpr argument stack */
int lexn;			/* its top */
int lexbase;			/* base of the current lexpr frame */

struct pjmp *pjs;		/* innermost prog frame */

/*
 * *catch and *throw, maclisp style.  each catch frame remembers its
 * setjmp buffer (living in scatch's own C frame), the binding depth
 * and the lexpr argument depth, so a throw unwinds both stacks.
 */
O *cattag[NCATCH];
int *catjb[NCATCH];
int catbsp[NCATCH];
int catan[NCATCH];
int catchsp;
O *thrownv;

/* ------------------------------------------------------ shallow binding */

bind(s, v)
	O *s, *v;
{
	if(bsp >= NBIND)
		err("binding stack overflow", s);
	bsym[bsp] = s;
	bval[bsp] = VL(s);
	bsp++;
	VL(s) = v;
}

unbind(n)
	int n;
{
	while(bsp > n){
		bsp--;
		VL(bsym[bsp]) = bval[bsp];
	}
}

/* ------------------------------------------------------------ evaluator */

O *
car(o)
	O *o;
{
	if(o == nilo)
		return nilo;
	if(o->t != CONS)
		err("car of non-list", o);
	return A(o);
}

O *
cdr(o)
	O *o;
{
	if(o == nilo)
		return nilo;
	if(o->t != CONS)
		err("cdr of non-list", o);
	return D(o);
}

length(o)
	O *o;
{
	int n;

	for(n = 0; o != nilo && o->t == CONS; o = D(o))
		n++;
	return n;
}

O *
evlis(l)
	O *l;
{
	O *hd, *tl, *o;

	hd = nilo;
	tl = 0;
	for(; l != nilo; l = D(l)){
		o = cons(ev(A(l)), nilo);
		if(tl)
			D(tl) = o;
		else
			hd = o;
		tl = o;
	}
	return hd;
}

bindargs(vars, vals)
	O *vars, *vals;
{
	while(vars != nilo && vars->t == CONS){
		bind(A(vars), vals == nilo ? nilo : A(vals));
		vars = D(vars);
		vals = cdr(vals);
	}
	if(vars != nilo && vars->t == SYM)
		bind(vars, vals);
}

O *
prg(body)
	O *body;
{
	struct pjmp p, *save;
	int jb[JBLEN];
	O *l;

	p.up = pjs;
	p.tag = 0;
	p.val = nilo;
	p.j = jb;
	save = pjs;
	pjs = &p;
	l = body;
	if(setjmp(p.j)){
		if(p.tag == 0){
			pjs = save;
			return p.val;
		}
		for(l = body; l != nilo; l = D(l))
			if(A(l) == p.tag)
				break;
		if(l == nilo){
			pjs = save;
			err("go: no such label", p.tag);
		}
		p.tag = 0;
	}
	for(; l != nilo; l = D(l))
		if(A(l)->t == CONS)
			ev(A(l));
	pjs = save;
	return nilo;
}

O *
apfn(fn, args, form)
	O *fn, *args, *form;
{
	O *body, *r, *k;
	int b0, i, n, ob;

	if(fn == 0)
		err("undefined function", (O *)0);
	if(fn->t == SUB)
		return (*fn->u.b.f)(args);
	if(fn->t == FSU)
		return (*fn->u.b.f)(form);
	if(fn->t != CONS)
		err("not a function", fn);
	k = A(fn);
	body = D(D(fn));
	b0 = bsp;
	if(k == lam)
		bindargs(car(D(fn)), args);
	else if(k == nlam)
		bindargs(car(D(fn)), cons(cdr(form), nilo));
	else if(k == mac)
		bindargs(car(D(fn)), cons(form, nilo));
	else if(k == lex){
		n = length(args);
		if(lexn + n >= 250)
			err("lexpr overflow", (O *)0);
		i = lexn;
		ob = lexbase;
		for(r = args; r != nilo; r = D(r))
			lexargv[lexn++] = A(r);
		lexbase = i;
		bindargs(car(D(fn)), cons(fix((long)n), nilo));
		r = nilo;
		for(; body != nilo; body = D(body))
			r = ev(A(body));
		lexn = i;
		lexbase = ob;
		unbind(b0);
		return r;
	} else {
		err("bad function type", k);
		return nilo;
	}
	r = nilo;
	for(; body != nilo; body = D(body))
		r = ev(A(body));
	unbind(b0);
	return r;
}

O *
ev(o)
	O *o;
{
	O *f, *h;

	if(o == 0)
		return nilo;
	switch(o->t){
	case FIX:
	case STR:
	case SUB:
	case FSU:
	case PRT:
		return o;
	case SYM:
		if(VL(o) == 0)
			err("unbound variable", o);
		return VL(o);
	}
	h = A(o);
	if(h->t == SYM){
		f = FN(h);
		if(f == 0)
			err("undefined function", h);
	} else if(h->t == CONS)
		f = h;
	else {
		err("bad function position", (O *)0);
		return nilo;
	}
	if(f->t == FSU)
		return (*f->u.b.f)(o);
	if(f->t == CONS && A(f) == mac)
		return ev(apfn(f, nilo, o));
	if(f->t == CONS && A(f) == nlam)
		return apfn(f, nilo, o);
	return apfn(f, evlis(D(o)), o);
}

O *
ap(fn, args)
	O *fn, *args;
{
	if(fn->t == SYM){
		if(FN(fn) == 0)
			err("undefined function", fn);
		fn = FN(fn);
	}
	return apfn(fn, args, cons(fn, args));
}

/* ----------------------------------------------------------- primitives */

O *arg1(a) O *a; { return a==nilo ? nilo : A(a); }

O *arg2(a) O *a; { return car(cdr(a)); }

O *arg3(a) O *a; { return car(cdr(cdr(a))); }

O *fapply(a) O *a; { return ap(arg1(a), arg2(a)); }

O *ffuncall(a) O *a;
{
	if(a == nilo)
		err("funcall of nothing", (O *)0);
	return ap(A(a), D(a));
}

O *fevl(a) O *a; { return ev(arg1(a)); }

O *farg(a) O *a;
{
	long n;

	n = ival(arg1(a));
	if(n < 1 || lexbase + n > lexn)
		err("arg out of range", (O *)0);
	return lexargv[lexbase + n - 1];
}
