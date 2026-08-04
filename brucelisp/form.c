/*
 * bl - brucelisp: form.c -- special forms
 */

#include <stdio.h>
#include <setjmp.h>
#include "bl.h"

/* --------------------------------------------------------- special forms */

O *squote(f) O *f; { return car(cdr(f)); }

O *scond(f) O *f;
{
	O *cl, *r, *b;

	for(cl = cdr(f); cl != nilo; cl = D(cl)){
		b = A(cl);
		r = ev(car(b));
		if(r != nilo){
			for(b = cdr(b); b != nilo; b = D(b))
				r = ev(A(b));
			return r;
		}
	}
	return nilo;
}

O *sand(f) O *f;
{
	O *r;

	r = tee;
	for(f = cdr(f); f != nilo; f = D(f))
		if((r = ev(A(f))) == nilo)
			return nilo;
	return r;
}

O *sor(f) O *f;
{
	O *r;

	for(f = cdr(f); f != nilo; f = D(f))
		if((r = ev(A(f))) != nilo)
			return r;
	return nilo;
}

O *ssetq(f) O *f;
{
	O *s, *v;

	v = nilo;
	for(f = cdr(f); f != nilo; f = D(D(f))){
		s = A(f);
		if(s->t != SYM)
			err("setq of non-symbol", s);
		v = ev(car(D(f)));
		VL(s) = v;
	}
	return v;
}

O *sdef(f) O *f;
{
	O *s;

	s = car(cdr(f));
	if(s->t != SYM)
		err("def of non-symbol", s);
	FN(s) = car(cdr(cdr(f)));
	return s;
}

O *sprog(f) O *f;
{
	O *v;
	int b0;

	b0 = bsp;
	for(v = car(cdr(f)); v != nilo; v = cdr(v))
		bind(A(v), nilo);
	v = prg(cdr(cdr(f)));
	unbind(b0);
	return v;
}

O *sgo(f) O *f;
{
	if(pjs == 0)
		err("go outside prog", (O *)0);
	pjs->tag = car(cdr(f));
	longjmp(pjs->j, 1);
	return nilo;
}

O *sreturn(f) O *f;
{
	O *v;

	v = ev(car(cdr(f)));
	if(pjs == 0)
		err("return outside prog", (O *)0);
	pjs->tag = 0;
	pjs->val = v;
	longjmp(pjs->j, 1);
	return nilo;
}

O *serrset(f) O *f;
{
	int here[JBLEN];
	int *sv;
	int c0;
	struct pjmp *pv;
	O *r;
	int b0, quiet;

	sv = ejmp;
	pv = pjs;
	b0 = bsp;
	c0 = catchsp;			/* catches opened inside die with us */
	quiet = D(D(f)) != nilo && car(cdr(cdr(f))) == nilo;
	ejmp = here;
	if(setjmp(here)){
		ejmp = sv;
		pjs = pv;
		unbind(b0);
		catchsp = c0;
		if(!quiet)
			diag(errbuf);
		return nilo;
	}
	r = ev(car(cdr(f)));
	ejmp = sv;
	return cons(r, nilo);
}

O *serr(f) O *f; { err("err", (O *)0); return nilo; }

/*
 * progv.  from bl0, july 1987:
 *
 *	Another franz suprise (thanks christie).  Apparently 'progv' is a
 *	strangish animal which evaluates its first two arguments to obtain
 *	a list of local variables and their initialisers respectively.
 *	...  BruceLisp now does this, too.
 *
 * so it is here, evaluating both lists, even though the compiler never
 * calls it.  (progv '(i j) '(1 2) (plus i j)) is 3.
 */
O *sprogv(f) O *f;
{
	O *vars, *vals, *r;
	int b0;

	b0 = bsp;
	vars = ev(car(cdr(f)));
	vals = ev(car(cdr(cdr(f))));
	for(; vars != nilo; vars = cdr(vars)){
		bind(A(vars), vals == nilo ? nilo : A(vals));
		vals = cdr(vals);
	}
	r = nilo;
	for(f = cdr(cdr(cdr(f))); f != nilo; f = D(f))
		r = ev(A(f));
	unbind(b0);
	return r;
}

/*
 * (*catch tag body...) and (*throw tag val), maclisp style.  the
 * setjmp buffer lives in scatch's own C frame, which is alive for
 * exactly as long as the catch is established -- the reason this
 * cannot be a veneer.
 */
O *scatch(f) O *f;
{
	O *tag, *r, *b;
	int jb[JBLEN];

	tag = ev(car(cdr(f)));
	if(catchsp >= NCATCH)
		err("catch stack overflow", (O *)0);
	cattag[catchsp] = tag;
	catjb[catchsp] = jb;
	catbsp[catchsp] = bsp;
	catan[catchsp] = lexn;
	catchsp++;
	if(setjmp(jb)){
		catchsp--;
		unbind(catbsp[catchsp]);
		lexn = catan[catchsp];
		return thrownv;
	}
	r = nilo;
	for(b = cdr(cdr(f)); b != nilo; b = D(b))
		r = ev(A(b));
	catchsp--;
	return r;
}

O *sthrow(f) O *f;
{
	O *tag, *val;
	int i;

	tag = ev(car(cdr(f)));
	val = ev(car(cdr(cdr(f))));
	for(i = catchsp - 1; i >= 0; i--)
		if(cattag[i] == tag){
			thrownv = val;
			catchsp = i + 1;
			longjmp(catjb[i], 1);
		}
	err("throw: no catch for tag", tag);
	return nilo;
}

/* trace is a no-op; see brucelisp/README.md */
O *strace(f) O *f; { return car(cdr(f)); }
