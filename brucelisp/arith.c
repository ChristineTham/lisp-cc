/*
 * bl - brucelisp: arith.c -- fixnum arithmetic subrs
 */

#include <stdio.h>
#include "bl.h"

long
ival(o)
	O *o;
{
	if(o == 0 || o->t != FIX)
		err("not a number", o);
	return o->u.i;
}

O *fadd1(a) O *a; { return fix(ival(arg1(a)) + 1); }

O *fsub1(a) O *a; { return fix(ival(arg1(a)) - 1); }

O *fminus(a) O *a; { return fix(-ival(arg1(a))); }

O *fsum(a) O *a;
{
	long v;

	for(v = 0; a != nilo; a = D(a))
		v += ival(A(a));
	return fix(v);
}

O *fdiff(a) O *a;
{
	long v;

	v = ival(arg1(a));
	for(a = D(a); a != nilo; a = D(a))
		v -= ival(A(a));
	return fix(v);
}

O *ftimes(a) O *a;
{
	long v;

	for(v = 1; a != nilo; a = D(a))
		v *= ival(A(a));
	return fix(v);
}

O *fquotient(a) O *a;
{
	long v, d;

	v = ival(arg1(a));
	for(a = D(a); a != nilo; a = D(a)){
		if((d = ival(A(a))) == 0)
			err("division by zero", (O *)0);
		v /= d;
	}
	return fix(v);
}

O *fmodop(a) O *a;
{
	long d;

	if((d = ival(arg2(a))) == 0)
		err("mod by zero", (O *)0);
	return fix(ival(arg1(a)) % d);
}

O *fmax(a) O *a;
{
	long v, x;

	v = ival(arg1(a));
	for(a = D(a); a != nilo; a = D(a))
		if((x = ival(A(a))) > v)
			v = x;
	return fix(v);
}

O *fmin(a) O *a;
{
	long v, x;

	v = ival(arg1(a));
	for(a = D(a); a != nilo; a = D(a))
		if((x = ival(A(a))) < v)
			v = x;
	return fix(v);
}

/* n-ary, maclisp style: strictly monotone across all arguments */
O *flessp(a) O *a;
{
	long v;

	v = ival(arg1(a));
	for(a = D(a); a != nilo; a = D(a)){
		if(v >= ival(A(a)))
			return nilo;
		v = ival(A(a));
	}
	return tee;
}

O *fgreaterp(a) O *a;
{
	long v;

	v = ival(arg1(a));
	for(a = D(a); a != nilo; a = D(a)){
		if(v <= ival(A(a)))
			return nilo;
		v = ival(A(a));
	}
	return tee;
}

O *fzerop(a) O *a; { O *x; x=arg1(a); return truth(x!=nilo&&x->t==FIX&&x->u.i==0); }

O *flsh(a) O *a;
{
	long v, n;

	v = ival(arg1(a));
	n = ival(arg2(a));
	return fix(n >= 0 ? v << n : v >> -n);
}

/*
 * franz boole.  the key is a pdp-10 boolean function code, not a truth
 * table index: 1 is and, 6 is xor, 7 is or.  those are the documented
 * ones and the only ones expr.l uses.
 */
O *fboole(a) O *a;
{
	long k, r, y;

	k = ival(arg1(a));
	r = ival(arg2(a));
	for(a = D(D(a)); a != nilo; a = D(a)){
		y = ival(A(a));
		if(k == 1)
			r &= y;
		else if(k == 6)
			r ^= y;
		else if(k == 7)
			r |= y;
		else
			err("boole: only keys 1, 6 and 7 are supported", (O *)0);
	}
	return fix(r);
}
