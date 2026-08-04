/*
 * bl - brucelisp.  a small franz, enough to run the tiny c compiler.
 *
 * reconstruction.  brucee's lisp never left the university; see
 * brucelisp/README.md.  k&r c on purpose: this is 1987 code.
 *
 * shallow binding, no gc.  a compiler reads a file and exits, so the
 * arena is bounded and the collector is the operating system.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <setjmp.h>

#define CONS 0
#define FIX  1
#define SYM  2
#define STR  3
#define SUB  4			/* args evaluated */
#define FSU  5			/* args not evaluated */
#define PRT  6

typedef struct O O;
struct O {
	char t;
	union {
		struct { O *a, *d; } c;
		long i;
		struct { char *nm; O *v, *pl, *fn, *nx; char bd; } s;
		char *str;
		struct { O *(*f)(); } b;
		FILE *fp;
	} u;
};

#define A(x)	((x)->u.c.a)
#define D(x)	((x)->u.c.d)
#define NM(x)	((x)->u.s.nm)
#define VL(x)	((x)->u.s.v)
#define PL(x)	((x)->u.s.pl)
#define FN(x)	((x)->u.s.fn)

/*
 * the lisp nil is spelled nilo in the c.  the compiler that has to
 * compile this file is itself written in lisp and uses its own nilo
 * internally to mean "no name here", so no tiny c program can declare
 * an identifier called nil.
 */
O *nilo, *tee, *lam, *nlam, *lex, *mac, *quot, *dot, *eofo;
O *unqo, *splo, *conso, *appendo;	/* backquote machinery */
O *oblist[1021];
O *argv_[256];
int argn_;				/* top of the lexpr argument stack */
int argbase_;				/* base of the current lexpr frame */

int *ejmp;			/* innermost errset: a JBLEN int buffer */

/*
 * *catch and *throw, maclisp style.  each catch frame remembers its
 * setjmp buffer (living in scatch's own C frame), the binding depth
 * and the lexpr argument depth, so a throw unwinds both stacks.
 */
#define NCATCH 200
O *cattag[NCATCH];
int *catjb[NCATCH];
int catbsp[NCATCH];
int catan[NCATCH];
int catchsp;
O *thrownv;
char errbuf[256];
char nmbuf[64];			/* nameof's fixnum buffer */
int topjb[JBLEN];		/* the top level errset buffer */

O *ev(), *mk(), *intern(), *rd(), *cons(), *fix(), *str_(), *ap();
O *evlis(), *prg(), *car_(), *cdr_(), *cxr(), *loadf(), *copylist();
O *bq(), *list2(), *list3(), *subst1();
char *strsave(), *nameof();
pr(), bind(), unbind(), pratom(), unrdc(), defsub(), init();
diag(), pnum(), numstr();

/* ---------------------------------------------------------------- alloc */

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

O *
mk(t)
	int t;
{
	O *o;

	o = (O *)al(sizeof(O));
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
str_(s)
	char *s;
{
	O *o;

	o = mk(STR);
	o->u.str = strsave(s);
	return o;
}

/* --------------------------------------------------------------- errors */

/*
 * the printf family is off limits here: varargs cross the 32/64 bit
 * int boundary in ways a k&r compiler cannot see, so messages are put
 * together by hand from fputs, putc and a number printer.
 */
diag(s)
	char *s;
{
	fputs("bl: ", stderr);
	fputs(s, stderr);
	putc('\n', stderr);
}

pnum(f, n)
	FILE *f;
	long n;
{
	if(n < 0){
		putc('-', f);
		n = -n;
	}
	if(n > 9)
		pnum(f, n/10);
	putc('0' + n%10, f);
}

numstr(b, n)
	char *b;
	long n;
{
	char t[24];
	int i, j;

	i = 0;
	j = 0;
	if(n < 0){
		b[j++] = '-';
		n = -n;
	}
	if(n == 0)
		t[i++] = '0';
	while(n > 0){
		t[i++] = '0' + n%10;
		n = n/10;
	}
	while(i > 0)
		b[j++] = t[--i];
	b[j] = 0;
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

/* ------------------------------------------------------ shallow binding */

#define NBIND 20000
O *bsym[NBIND], *bval[NBIND];
int bsp;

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

/* --------------------------------------------------------------- reader */

FILE *ip;
int pback = -2;

rdc()
{
	int c;

	if(pback != -2){
		c = pback;
		pback = -2;
		return c;
	}
	return getc(ip);
}

unrdc(c)
	int c;
{
	pback = c;
}

term(c)
	int c;
{
	return c=='(' || c==')' || c=='\'' || c=='"' || c==';'
	    || c==' ' || c=='\t' || c=='\n' || c=='\r' || c=='\f' || c==EOF;
}

skip()
{
	int c;

	for(;;){
		c = rdc();
		if(c == ';'){
			while((c = rdc()) != EOF && c != '\n')
				;
			continue;
		}
		if(c==' '||c=='\t'||c=='\n'||c=='\r'||c=='\f')
			continue;
		return c;
	}
}

O *
rdlist()
{
	O *hd, *tl, *o;
	int c;

	hd = nilo;
	tl = 0;
	for(;;){
		c = skip();
		if(c == EOF)
			err("eof in list", (O *)0);
		if(c == ')')
			return hd;
		unrdc(c);
		o = rd();
		if(o == dot){
			if(tl == 0)
				err("bad dot", (O *)0);
			D(tl) = rd();
			if(skip() != ')')
				err("bad dot tail", (O *)0);
			return hd;
		}
		o = cons(o, nilo);
		if(tl)
			D(tl) = o;
		else
			hd = o;
		tl = o;
	}
}

/*
 * a token is a run of non-terminators.  |...| quotes anything, which is
 * how |+=| and |c:[sem| survive, and \ quotes one character.
 */
O *
rdtok(c)
	int c;
{
	char b[512];
	char *e;
	int n, bars;
	long v;

	n = 0;
	bars = 0;
	for(;;){
		/*
		 * inside bars a backslash quotes the next character, which
		 * is how fst.l writes |\|| for the symbol | and |\|\|| for
		 * the symbol ||.
		 */
		if(c == '|'){
			bars = 1;
			for(;;){
				if((c = rdc()) == EOF)
					err("eof in |symbol|", (O *)0);
				if(c == '|')
					break;
				if(c == '\\' && (c = rdc()) == EOF)
					err("eof in |symbol|", (O *)0);
				if(n < 500)
					b[n++] = c;
			}
			c = rdc();
			continue;
		}
		if(term(c))
			break;
		if(c == '\\'){
			bars = 1;
			if((c = rdc()) == EOF)
				break;
		}
		if(n < 500)
			b[n++] = c;
		c = rdc();
	}
	if(c != EOF)
		unrdc(c);
	b[n] = 0;
	if(n == 0)
		err("empty token", (O *)0);
	if(!bars){
		if(n == 1 && b[0] == '.')
			return dot;
		if(b[0]=='-' ? n>1 : (b[0]>='0' && b[0]<='9')){
			v = strtol(b, &e, 10);
			if(*e == 0)
				return fix(v);
		}
	}
	return intern(b);
}

O *
rdstr()
{
	char b[4096];
	int c, n;

	n = 0;
	while((c = rdc()) != EOF && c != '"'){
		if(c == '\\'){
			c = rdc();
			switch(c){
			case 'n': c = '\n'; break;
			case 't': c = '\t'; break;
			case 'b': c = '\b'; break;
			case 'r': c = '\r'; break;
			case 'f': c = '\f'; break;
			}
		}
		if(n < 4090)
			b[n++] = c;
	}
	b[n] = 0;
	return str_(b);
}

O *
rd()
{
	int c;

	c = skip();
	if(c == EOF)
		return eofo;
	if(c == '(')
		return rdlist();
	if(c == ')')
		err("unbalanced )", (O *)0);
	if(c == '"')
		return rdstr();
	if(c == '\'')
		return cons(quot, cons(rd(), nilo));
	/*
	 * backquote, expanded at read time into cons/append calls, the
	 * classic maclisp way; , and ,@ are read as markers that bq()
	 * consumes.  (maclisp subset -- see brucelisp/README.md.)
	 */
	if(c == '`')
		return bq(rd());
	if(c == ','){
		c = rdc();
		if(c == '@')
			return cons(splo, cons(rd(), nilo));
		unrdc(c);
		return cons(unqo, cons(rd(), nilo));
	}
	return rdtok(c);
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

O *
bq(x)
	O *x;
{
	if(x == 0 || x->t != CONS){
		if(x == nilo || x->t == FIX || x->t == STR)
			return x;
		return list2(quot, x);
	}
	if(A(x) == unqo)
		return A(D(x));
	if(A(x) == splo)
		err(",@ outside a list", (O *)0);
	if(A(x)->t == CONS && A(A(x)) == splo)
		return list3(appendo, A(D(A(x))), bq(D(x)));
	return list3(conso, bq(A(x)), bq(D(x)));
}

/* -------------------------------------------------------------- printer */

FILE *op;

needbar(s)
	char *s;
{
	char *p, *e;

	if(*s == 0)
		return 1;
	for(p = s; *p; p++)
		if(term(*p) || *p=='|' || *p=='\\')
			return 1;
	if(*s == '.' && s[1] == 0)
		return 1;
	strtol(s, &e, 10);
	return *e == 0;
}

pratom(o, q)
	O *o;
	int q;
{
	char *p;

	switch(o->t){
	case FIX:
		pnum(op, o->u.i);
		return;
	case STR:
		if(!q){
			fputs(o->u.str, op);
			return;
		}
		putc('"', op);
		for(p = o->u.str; *p; p++)
			switch(*p){
			case '\n': fputs("\\n", op); break;
			case '\t': fputs("\\t", op); break;
			case '"':  fputs("\\\"", op); break;
			default:   putc(*p, op);
			}
		putc('"', op);
		return;
	case SYM:
		if(q && needbar(NM(o))){
			putc('|', op);
			for(p = NM(o); *p; p++){
				if(*p == '|' || *p == '\\')
					putc('\\', op);
				putc(*p, op);
			}
			putc('|', op);
		} else
			fputs(NM(o), op);
		return;
	default:
		fputs("#binary", op);
	}
}

pr(o, q)
	O *o;
	int q;
{
	if(o == 0){
		fputs("#unbound", op);
		return;
	}
	if(o->t != CONS){
		pratom(o, q);
		return;
	}
	putc('(', op);
	for(;;){
		pr(A(o), q);
		o = D(o);
		if(o == nilo)
			break;
		if(o->t != CONS){
			fputs(" . ", op);
			pr(o, q);
			break;
		}
		putc(' ', op);
	}
	putc(')', op);
}

/* ------------------------------------------------------------ evaluator */

O *
car_(o)
	O *o;
{
	if(o == nilo)
		return nilo;
	if(o->t != CONS)
		err("car of non-list", o);
	return A(o);
}

O *
cdr_(o)
	O *o;
{
	if(o == nilo)
		return nilo;
	if(o->t != CONS)
		err("cdr of non-list", o);
	return D(o);
}

len(o)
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
		vals = cdr_(vals);
	}
	if(vars != nilo && vars->t == SYM)
		bind(vars, vals);
}

/*
 * go and return unwind to the enclosing prog by longjmp.  a do written
 * as an immediate lambda still works because each prog has its own frame.
 */
struct pjmp {
	int *j;			/* a JBLEN buffer in prg's own frame */
	struct pjmp *up;
	O *tag, *val;
};
struct pjmp *pjs;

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
		bindargs(car_(D(fn)), args);
	else if(k == nlam)
		bindargs(car_(D(fn)), cons(cdr_(form), nilo));
	else if(k == mac)
		bindargs(car_(D(fn)), cons(form, nilo));
	else if(k == lex){
		n = len(args);
		if(argn_ + n >= 250)
			err("lexpr overflow", (O *)0);
		i = argn_;
		ob = argbase_;
		for(r = args; r != nilo; r = D(r))
			argv_[argn_++] = A(r);
		argbase_ = i;
		bindargs(car_(D(fn)), cons(fix((long)n), nilo));
		r = nilo;
		for(; body != nilo; body = D(body))
			r = ev(A(body));
		argn_ = i;
		argbase_ = ob;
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
O *arg2(a) O *a; { return car_(cdr_(a)); }
O *arg3(a) O *a; { return car_(cdr_(cdr_(a))); }

long
ival(o)
	O *o;
{
	if(o == 0 || o->t != FIX)
		err("not a number", o);
	return o->u.i;
}

O *
bool_(x)
	int x;
{
	return x ? tee : nilo;
}

char *
nameof(o)
	O *o;
{
	if(o == 0 || o == nilo)
		return o == nilo ? "nil" : "";
	switch(o->t){
	case SYM: return NM(o);
	case STR: return o->u.str;
	case FIX: numstr(nmbuf, o->u.i); return nmbuf;
	}
	err("no print name", o);
	return "";
}

static O *fcar(a) O *a; { return car_(arg1(a)); }
static O *fcdr(a) O *a; { return cdr_(arg1(a)); }
static O *fcons(a) O *a; { return cons(arg1(a), arg2(a)); }
static O *flist(a) O *a; { return a; }
static O *fnull(a) O *a; { return bool_(arg1(a) == nilo); }
static O *feq(a) O *a; { return bool_(arg1(a) == arg2(a)); }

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

static O *fequal(a) O *a; { return bool_(eqp(arg1(a), arg2(a))); }
static O *fatom(a) O *a; { O *x; x=arg1(a); return bool_(x==nilo||x->t!=CONS); }
/*
 * listp is true of nilo as well as of a cons; consp and lisp are true of
 * a cons only.  from msgs, july 1987: "(dtpr l) is the franzish (lisp l)
 * or (consp l)" -- so those were the brucelisp spellings, and dtpr was
 * the franz name being added for compatibility.  lib/franz.l defines
 * dtpr on top of these.
 */
static O *flistp(a) O *a; { O *x; x=arg1(a); return bool_(x==nilo||x->t==CONS); }
static O *fconsp(a) O *a; { O *x; x=arg1(a); return bool_(x!=nilo&&x->t==CONS); }

static O *ftype(a) O *a;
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

static O *ffixp(a) O *a; { O *x; x=arg1(a); return bool_(x!=nilo&&x->t==FIX); }
static O *fstringp(a) O *a; { O *x; x=arg1(a); return bool_(x!=nilo&&x->t==STR); }
static O *frplaca(a) O *a; { O *x; x=arg1(a); A(x)=arg2(a); return x; }
static O *frplacd(a) O *a; { O *x; x=arg1(a); D(x)=arg2(a); return x; }
static O *flength(a) O *a; { return fix((long)len(arg1(a))); }

static O *fnth(a) O *a;
{
	O *l;
	long n;

	n = ival(arg1(a));
	l = arg2(a);
	while(n-- > 0 && l != nilo)
		l = cdr_(l);
	return car_(l);
}

static O *fnthcdr(a) O *a;
{
	O *l;
	long n;

	n = ival(arg1(a));
	l = arg2(a);
	while(n-- > 0 && l != nilo)
		l = cdr_(l);
	return l;
}

static O *fmemq(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nilo; l = cdr_(l))
		if(A(l) == x)
			return l;
	return nilo;
}

static O *fmember(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nilo; l = cdr_(l))
		if(eqp(A(l), x))
			return l;
	return nilo;
}

static O *fassoc(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nilo; l = cdr_(l))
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

static O *fappend(a) O *a;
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

static O *fnconc(a) O *a;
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

static O *freverse(a) O *a;
{
	O *r, *l;

	r = nilo;
	for(l = arg1(a); l != nilo; l = cdr_(l))
		r = cons(A(l), r);
	return r;
}

static O *fmapcar(a) O *a;
{
	O *f, *l, *hd, *tl, *o;

	f = arg1(a);
	hd = nilo;
	tl = 0;
	for(l = arg2(a); l != nilo; l = cdr_(l)){
		o = cons(ap(f, cons(A(l), nilo)), nilo);
		if(tl)
			D(tl) = o;
		else
			hd = o;
		tl = o;
	}
	return hd;
}

static O *fmapc(a) O *a;
{
	O *f, *l;

	f = arg1(a);
	for(l = arg2(a); l != nilo; l = cdr_(l))
		ap(f, cons(l, nilo));
	return nilo;
}

static O *fapply(a) O *a; { return ap(arg1(a), arg2(a)); }
static O *ffuncall(a) O *a;
{
	if(a == nilo)
		err("funcall of nothing", (O *)0);
	return ap(A(a), D(a));
}

static O *fassq(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nilo; l = cdr_(l))
		if(A(l)->t == CONS && A(A(l)) == x)
			return A(l);
	return nilo;
}

/* delq strips by eq, delete by equal; both are destructive */
static O *fdelq(a) O *a;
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

static O *fdelete(a) O *a;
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

static O *fnreverse(a) O *a;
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

static O *flast(a) O *a;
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

static O *fsubst(a) O *a;
{
	return subst1(arg1(a), arg2(a), arg3(a));
}
static O *fevl(a) O *a; { return ev(arg1(a)); }

static O *fget(a) O *a;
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

static O *fputprop(a) O *a;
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

static O *fremprop(a) O *a;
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

static O *fplist(a) O *a; { O *s; s=arg1(a); return s->t==SYM&&PL(s)?PL(s):nilo; }
static O *fgetd(a) O *a; { O *s; s=arg1(a); return s->t==SYM&&FN(s)?FN(s):nilo; }
static O *fputd(a) O *a; { O *s; s=arg1(a); FN(s)=arg2(a); return arg2(a); }
static O *fboundp(a) O *a; { O *s; s=arg1(a); return bool_(s->t==SYM&&VL(s)!=0); }

static O *fset(a) O *a;
{
	O *s;

	s = arg1(a);
	if(s->t != SYM)
		err("set of non-symbol", s);
	VL(s) = arg2(a);
	return arg2(a);
}

static int gsn;

static O *fgensym(a) O *a;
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

static O *fconcat(a) O *a;
{
	char b[2048];

	b[0] = 0;
	for(; a != nilo; a = D(a))
		strncat(b, nameof(A(a)), 2000);
	return intern(b);
}

static O *fimplode(a) O *a;
{
	char b[2048];
	O *l;

	b[0] = 0;
	for(l = arg1(a); l != nilo; l = cdr_(l))
		strncat(b, nameof(A(l)), 2000);
	if(b[0] == 0)
		return nilo;
	return intern(b);
}

static O *fexplode(a) O *a;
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

static O *fgetpname(a) O *a; { return str_(nameof(arg1(a))); }

static O *fascii(a) O *a;
{
	char b[2];

	b[0] = (char)ival(arg1(a));
	b[1] = 0;
	return intern(b);
}

static O *fsubstring(a) O *a;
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
		return str_("");
	s += i - 1;
	if(n > (long)strlen(s))
		n = strlen(s);
	strncpy(b, s, (int)n);
	b[n] = 0;
	return str_(b);
}

/*
 * maknum gives an arbitrary but stable order to objects that have none.
 * type.l keys its distinguished type tree on it.  nothing moves here --
 * there is no collector -- so the order holds for the life of the run.
 */
static O *fmaknum(a) O *a; { O *x; x=arg1(a); return fix(x==nilo?0L:(long)x); }

static O *fadd1(a) O *a; { return fix(ival(arg1(a)) + 1); }
static O *fsub1(a) O *a; { return fix(ival(arg1(a)) - 1); }
static O *fminus(a) O *a; { return fix(-ival(arg1(a))); }

static O *fsum(a) O *a;
{
	long v;

	for(v = 0; a != nilo; a = D(a))
		v += ival(A(a));
	return fix(v);
}

static O *fdiff(a) O *a;
{
	long v;

	v = ival(arg1(a));
	for(a = D(a); a != nilo; a = D(a))
		v -= ival(A(a));
	return fix(v);
}

static O *ftimes(a) O *a;
{
	long v;

	for(v = 1; a != nilo; a = D(a))
		v *= ival(A(a));
	return fix(v);
}

static O *fquotient(a) O *a;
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

static O *fmod(a) O *a;
{
	long d;

	if((d = ival(arg2(a))) == 0)
		err("mod by zero", (O *)0);
	return fix(ival(arg1(a)) % d);
}

static O *fmax(a) O *a;
{
	long v, x;

	v = ival(arg1(a));
	for(a = D(a); a != nilo; a = D(a))
		if((x = ival(A(a))) > v)
			v = x;
	return fix(v);
}

static O *fmin(a) O *a;
{
	long v, x;

	v = ival(arg1(a));
	for(a = D(a); a != nilo; a = D(a))
		if((x = ival(A(a))) < v)
			v = x;
	return fix(v);
}

/* n-ary, maclisp style: strictly monotone across all arguments */
static O *flessp(a) O *a;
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

static O *fgreaterp(a) O *a;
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
static O *fzerop(a) O *a; { O *x; x=arg1(a); return bool_(x!=nilo&&x->t==FIX&&x->u.i==0); }

static O *flsh(a) O *a;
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
static O *fboole(a) O *a;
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

static O *fprinc(a) O *a;
{
	FILE *sv;

	sv = op;
	if(arg2(a) != nilo && arg2(a)->t == PRT)
		op = arg2(a)->u.fp;
	pr(arg1(a), 0);
	op = sv;
	return arg1(a);
}

static O *fprint(a) O *a;
{
	FILE *sv;

	sv = op;
	if(arg2(a) != nilo && arg2(a)->t == PRT)
		op = arg2(a)->u.fp;
	pr(arg1(a), 1);
	op = sv;
	return arg1(a);
}

static O *fterpr(a) O *a; { putc('\n', op); return nilo; }

static O *ffileopen(a) O *a;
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

static O *fclose_(a) O *a;
{
	O *p;

	p = arg1(a);
	if(p != nilo && p->t == PRT && p->u.fp){
		fclose(p->u.fp);
		p->u.fp = 0;
	}
	return nilo;
}

static O *ffilestat(a) O *a;
{
	FILE *f;

	if((f = fopen(nameof(arg1(a)), "r")) == 0)
		return nilo;
	fclose(f);
	return tee;
}

static O *fread_(a) O *a;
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

static O *freadc(a) O *a;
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

static O *farg(a) O *a;
{
	long n;

	n = ival(arg1(a));
	if(n < 1 || argbase_ + n > argn_)
		err("arg out of range", (O *)0);
	return argv_[argbase_ + n - 1];
}

static O *fexit(a) O *a;
{
	exit(a == nilo ? 0 : (int)ival(arg1(a)));
	return nilo;
}

static O *fload(a) O *a; { return loadf(nameof(arg1(a))); }

/* --------------------------------------------------------- special forms */

static O *squote(f) O *f; { return car_(cdr_(f)); }

static O *scond(f) O *f;
{
	O *cl, *r, *b;

	for(cl = cdr_(f); cl != nilo; cl = D(cl)){
		b = A(cl);
		r = ev(car_(b));
		if(r != nilo){
			for(b = cdr_(b); b != nilo; b = D(b))
				r = ev(A(b));
			return r;
		}
	}
	return nilo;
}

static O *sand(f) O *f;
{
	O *r;

	r = tee;
	for(f = cdr_(f); f != nilo; f = D(f))
		if((r = ev(A(f))) == nilo)
			return nilo;
	return r;
}

static O *sor(f) O *f;
{
	O *r;

	for(f = cdr_(f); f != nilo; f = D(f))
		if((r = ev(A(f))) != nilo)
			return r;
	return nilo;
}

static O *fnot(a) O *a; { return bool_(arg1(a) == nilo); }

static O *ssetq(f) O *f;
{
	O *s, *v;

	v = nilo;
	for(f = cdr_(f); f != nilo; f = D(D(f))){
		s = A(f);
		if(s->t != SYM)
			err("setq of non-symbol", s);
		v = ev(car_(D(f)));
		VL(s) = v;
	}
	return v;
}

static O *sdef(f) O *f;
{
	O *s;

	s = car_(cdr_(f));
	if(s->t != SYM)
		err("def of non-symbol", s);
	FN(s) = car_(cdr_(cdr_(f)));
	return s;
}

static O *sprog(f) O *f;
{
	O *v;
	int b0;

	b0 = bsp;
	for(v = car_(cdr_(f)); v != nilo; v = cdr_(v))
		bind(A(v), nilo);
	v = prg(cdr_(cdr_(f)));
	unbind(b0);
	return v;
}

static O *sgo(f) O *f;
{
	if(pjs == 0)
		err("go outside prog", (O *)0);
	pjs->tag = car_(cdr_(f));
	longjmp(pjs->j, 1);
	return nilo;
}

static O *sreturn(f) O *f;
{
	O *v;

	v = ev(car_(cdr_(f)));
	if(pjs == 0)
		err("return outside prog", (O *)0);
	pjs->tag = 0;
	pjs->val = v;
	longjmp(pjs->j, 1);
	return nilo;
}

static O *serrset(f) O *f;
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
	quiet = D(D(f)) != nilo && car_(cdr_(cdr_(f))) == nilo;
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
	r = ev(car_(cdr_(f)));
	ejmp = sv;
	return cons(r, nilo);
}

static O *serr(f) O *f; { err("err", (O *)0); return nilo; }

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
static O *sprogv(f) O *f;
{
	O *vars, *vals, *r;
	int b0;

	b0 = bsp;
	vars = ev(car_(cdr_(f)));
	vals = ev(car_(cdr_(cdr_(f))));
	for(; vars != nilo; vars = cdr_(vars)){
		bind(A(vars), vals == nilo ? nilo : A(vals));
		vals = cdr_(vals);
	}
	r = nilo;
	for(f = cdr_(cdr_(cdr_(f))); f != nilo; f = D(f))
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
static O *scatch(f) O *f;
{
	O *tag, *r, *b;
	int jb[JBLEN];

	tag = ev(car_(cdr_(f)));
	if(catchsp >= NCATCH)
		err("catch stack overflow", (O *)0);
	cattag[catchsp] = tag;
	catjb[catchsp] = jb;
	catbsp[catchsp] = bsp;
	catan[catchsp] = argn_;
	catchsp++;
	if(setjmp(jb)){
		catchsp--;
		unbind(catbsp[catchsp]);
		argn_ = catan[catchsp];
		return thrownv;
	}
	r = nilo;
	for(b = cdr_(cdr_(f)); b != nilo; b = D(b))
		r = ev(A(b));
	catchsp--;
	return r;
}

static O *sthrow(f) O *f;
{
	O *tag, *val;
	int i;

	tag = ev(car_(cdr_(f)));
	val = ev(car_(cdr_(cdr_(f))));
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
static O *strace(f) O *f; { return car_(cdr_(f)); }

/* ------------------------------------------------------------- c[ad]+r */

O *
cxr(o, s)
	O *o;
	char *s;
{
	char *p;

	for(p = s + strlen(s) - 1; p >= s; p--)
		o = *p == 'a' ? car_(o) : cdr_(o);
	return o;
}

static O *fcaar(a) O *a; { return cxr(arg1(a), "aa"); }
static O *fcadr(a) O *a; { return cxr(arg1(a), "ad"); }
static O *fcdar(a) O *a; { return cxr(arg1(a), "da"); }
static O *fcddr(a) O *a; { return cxr(arg1(a), "dd"); }
static O *fcaddr(a) O *a; { return cxr(arg1(a), "add"); }
static O *fcdddr(a) O *a; { return cxr(arg1(a), "ddd"); }
static O *fcddar(a) O *a; { return cxr(arg1(a), "dda"); }
static O *fcadar(a) O *a; { return cxr(arg1(a), "ada"); }
static O *fcaadr(a) O *a; { return cxr(arg1(a), "aad"); }
static O *fcdadr(a) O *a; { return cxr(arg1(a), "dad"); }
static O *fcaddar(a) O *a; { return cxr(arg1(a), "adda"); }
static O *fcadddr(a) O *a; { return cxr(arg1(a), "addd"); }
static O *fcddddr(a) O *a; { return cxr(arg1(a), "dddd"); }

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
	{"quotient", fquotient}, {"mod", fmod}, {"remainder", fmod},
	{"max", fmax}, {"min", fmin}, {"lessp", flessp},
	{"greaterp", fgreaterp}, {"zerop", fzerop}, {"lsh", flsh},
	{"boole", fboole}, {"princ", fprinc}, {"patom", fprinc},
	{"print", fprint}, {"terpr", fterpr}, {"terpri", fterpr},
	{"fileopen", ffileopen}, {"close", fclose_}, {"filestat", ffilestat},
	{"read", fread_}, {"readc", freadc}, {"arg", farg},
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

main(argc, argv)
	int argc;
	char **argv;
{
	O *o;
	int i;

	op = stdout;
	ip = stdin;
	init();
	for(i = 1; i < argc; i++)
		if(loadf(argv[i]) == nilo){
			fputs("bl: cannot load ", stderr);
			fputs(argv[i], stderr);
			putc('\n', stderr);
		}
	ip = stdin;
	pback = -2;
	for(;;){
		ejmp = topjb;
		if(setjmp(topjb)){
			catchsp = 0;
			diag(errbuf);
		}
		for(;;){
			o = rd();
			if(o == eofo)
				return 0;
			ev(o);
		}
	}
}
