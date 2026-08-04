/*
 * bl - brucelisp: init.c -- the builtin tables and initialisation
 */

#include <stdio.h>
#include "bl.h"

/*
 * the lisp nil is spelled nilo in the c.  the compiler that has to
 * compile this file is itself written in lisp and uses its own nil
 * internally to mean "no name here", so no tiny c program can declare
 * an identifier called nil.
 */
O *nilo, *tee, *lam, *nlam, *lex, *mac, *quot, *dot, *eofo;
O *unqo, *splo, *conso, *appendo;	/* backquote machinery */

/* ----------------------------------------------------------------- init */

defsub(nm, f, t)
	char *nm;
	O *(*f)();
	int t;
{
	O *s, *o;

	s = intern(nm);
	o = mk(t);
	o->u.b.f = f;
	FN(s) = o;
}

/*
 * the builtin tables.  member names carry a fe prefix because members
 * live in one global namespace in this compiler, exactly as they did
 * in v7 c -- which is why old unix structs spell their members
 * st_mode and st_size rather than mode and size.
 */
struct fe { char *fenm; O *(*fef)(); };

struct fe subs[] = {
	{"car", fcar}, {"cdr", fcdr}, {"cons", fcons},
	{"list", flist}, {"null", fnull}, {"not", fnot},
	{"eq", feq}, {"equal", fequal}, {"atom", fatom},
	{"listp", flistp}, {"consp", fconsp}, {"lisp", fconsp},
	{"type", ftype}, {"fixp", ffixp}, {"stringp", fstringp},
	{"rplaca", frplaca}, {"rplacd", frplacd}, {"length", flength},
	{"nth", fnth}, {"nthcdr", fnthcdr}, {"memq", fmemq},
	{"member", fmember}, {"assoc", fassoc}, {"append", fappend},
	{"nconc", fnconc}, {"reverse", freverse}, {"mapcar", fmapcar},
	{"mapc", fmapc}, {"map", fmapc}, {"apply", fapply},
	{"funcall", ffuncall}, {"assq", fassq}, {"delq", fdelq},
	{"delete", fdelete}, {"nreverse", fnreverse}, {"last", flast},
	{"subst", fsubst},
	{"eval", fevl}, {"get", fget}, {"putprop", fputprop},
	{"remprop", fremprop}, {"plist", fplist}, {"getd", fgetd},
	{"putd", fputd}, {"boundp", fboundp}, {"set", fset},
	{"gensym", fgensym}, {"concat", fconcat}, {"uconcat", fconcat},
	{"implode", fimplode}, {"explode", fexplode}, {"get_pname", fgetpname},
	{"ascii", fascii}, {"substring", fsubstring}, {"maknum", fmaknum},
	{"add1", fadd1}, {"1+", fadd1}, {"sub1", fsub1},
	{"1-", fsub1}, {"minus", fminus}, {"sum", fsum},
	{"add", fsum}, {"plus", fsum}, {"diff", fdiff},
	{"difference", fdiff}, {"times", ftimes}, {"product", ftimes},
	{"quotient", fquotient}, {"mod", fmodop}, {"remainder", fmodop},
	{"max", fmax}, {"min", fmin}, {"lessp", flessp},
	{"greaterp", fgreaterp}, {"zerop", fzerop}, {"lsh", flsh},
	{"boole", fboole}, {"princ", fprinc}, {"patom", fprinc},
	{"print", fprint}, {"terpr", fterpr}, {"terpri", fterpr},
	{"fileopen", ffileopen}, {"close", closefn}, {"filestat", ffilestat},
	{"read", readfn}, {"readc", freadc}, {"arg", farg},
	{"exit", fexit}, {"load", fload}, {"caar", fcaar},
	{"cadr", fcadr}, {"cdar", fcdar}, {"cddr", fcddr},
	{"caddr", fcaddr}, {"cdddr", fcdddr}, {"cddar", fcddar},
	{"cadar", fcadar}, {"caadr", fcaadr}, {"cdadr", fcdadr},
	{"caddar", fcaddar}, {"cadddr", fcadddr}, {"cddddr", fcddddr},
	{0, 0}
};

struct fe fsubs[] = {
	{"quote", squote}, {"cond", scond}, {"and", sand},
	{"or", sor}, {"setq", ssetq}, {"def", sdef},
	{"prog", sprog}, {"go", sgo}, {"return", sreturn},
	{"errset", serrset}, {"err", serr}, {"trace", strace},
	{"*catch", scatch}, {"*throw", sthrow},
	{"catch", scatch}, {"throw", sthrow},
	{"untrace", strace}, {"progv", sprogv}, {0, 0}
};

init()
{
	int i;

	nilo = intern("nil");
	VL(nilo) = nilo;
	tee = intern("t");
	VL(tee) = tee;
	lam = intern("lambda");
	nlam = intern("nlambda");
	lex = intern("lexpr");
	mac = intern("macro");
	quot = intern("quote");
	dot = intern("$dot$");
	eofo = intern("$eof$");
	unqo = intern("$unquote$");
	splo = intern("$splice$");
	conso = intern("cons");
	appendo = intern("append");
	for(i = 0; subs[i].fenm; i++)
		defsub(subs[i].fenm, subs[i].fef, SUB);
	for(i = 0; fsubs[i].fenm; i++)
		defsub(fsubs[i].fenm, fsubs[i].fef, FSU);
}
