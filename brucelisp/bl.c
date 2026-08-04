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

O *nil, *tee, *lam, *nlam, *lex, *mac, *quot, *dot, *eofo;
O *oblist[1021];
O *argv_[256];
int argn_;				/* top of the lexpr argument stack */
int argbase_;				/* base of the current lexpr frame */

jmp_buf *ejmp;
char errbuf[256];

O *ev(), *mk(), *intern(), *rd(), *cons(), *fix(), *str_(), *ap();
O *evlis(), *prg(), *car_(), *cdr_(), *cxr(), *loadf(), *copylist();
char *strsave(), *nameof();
pr(), bind(), unbind(), pratom(), unrdc(), defsub(), init();

/* ---------------------------------------------------------------- alloc */

char *
al(n)
	int n;
{
	char *p;

	if((p = malloc((unsigned)n)) == 0){
		fprintf(stderr, "bl: out of memory\n");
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

err(s, o)
	char *s;
	O *o;
{
	sprintf(errbuf, "%.180s", s);
	if(o && o->t == SYM){
		strcat(errbuf, " ");
		strncat(errbuf, NM(o), 60);
	}
	if(ejmp)
		longjmp(*ejmp, 1);
	fprintf(stderr, "bl: %s\n", errbuf);
	exit(1);
}

/* -------------------------------------------------------------- symbols */

hash(s)
	char *s;
{
	unsigned h;

	for(h = 0; *s; s++)
		h = h*31 + (*s & 0xff);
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

	hd = nil;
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
		o = cons(o, nil);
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
		return cons(quot, cons(rd(), nil));
	return rdtok(c);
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
		fprintf(op, "%ld", o->u.i);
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
		if(o == nil)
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
	if(o == nil)
		return nil;
	if(o->t != CONS)
		err("car of non-list", o);
	return A(o);
}

O *
cdr_(o)
	O *o;
{
	if(o == nil)
		return nil;
	if(o->t != CONS)
		err("cdr of non-list", o);
	return D(o);
}

len(o)
	O *o;
{
	int n;

	for(n = 0; o != nil && o->t == CONS; o = D(o))
		n++;
	return n;
}

O *
evlis(l)
	O *l;
{
	O *hd, *tl, *o;

	hd = nil;
	tl = 0;
	for(; l != nil; l = D(l)){
		o = cons(ev(A(l)), nil);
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
	while(vars != nil && vars->t == CONS){
		bind(A(vars), vals == nil ? nil : A(vals));
		vars = D(vars);
		vals = cdr_(vals);
	}
	if(vars != nil && vars->t == SYM)
		bind(vars, vals);
}

/*
 * go and return unwind to the enclosing prog by longjmp.  a do written
 * as an immediate lambda still works because each prog has its own frame.
 */
struct pjmp {
	jmp_buf j;
	struct pjmp *up;
	O *tag, *val;
};
struct pjmp *pjs;

O *
prg(body)
	O *body;
{
	struct pjmp p, *save;
	O *l;

	p.up = pjs;
	p.tag = 0;
	p.val = nil;
	save = pjs;
	pjs = &p;
	l = body;
	if(setjmp(p.j)){
		if(p.tag == 0){
			pjs = save;
			return p.val;
		}
		for(l = body; l != nil; l = D(l))
			if(A(l) == p.tag)
				break;
		if(l == nil){
			pjs = save;
			err("go: no such label", p.tag);
		}
		p.tag = 0;
	}
	for(; l != nil; l = D(l))
		if(A(l)->t == CONS)
			ev(A(l));
	pjs = save;
	return nil;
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
		bindargs(car_(D(fn)), cons(cdr_(form), nil));
	else if(k == mac)
		bindargs(car_(D(fn)), cons(form, nil));
	else if(k == lex){
		n = len(args);
		if(argn_ + n >= 250)
			err("lexpr overflow", (O *)0);
		i = argn_;
		ob = argbase_;
		for(r = args; r != nil; r = D(r))
			argv_[argn_++] = A(r);
		argbase_ = i;
		bindargs(car_(D(fn)), cons(fix((long)n), nil));
		r = nil;
		for(; body != nil; body = D(body))
			r = ev(A(body));
		argn_ = i;
		argbase_ = ob;
		unbind(b0);
		return r;
	} else {
		err("bad function type", k);
		return nil;
	}
	r = nil;
	for(; body != nil; body = D(body))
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
		return nil;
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
		return nil;
	}
	if(f->t == FSU)
		return (*f->u.b.f)(o);
	if(f->t == CONS && A(f) == mac)
		return ev(apfn(f, nil, o));
	if(f->t == CONS && A(f) == nlam)
		return apfn(f, nil, o);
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

O *arg1(a) O *a; { return a==nil ? nil : A(a); }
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
	return x ? tee : nil;
}

char *
nameof(o)
	O *o;
{
	static char b[64];

	if(o == 0 || o == nil)
		return o == nil ? "nil" : "";
	switch(o->t){
	case SYM: return NM(o);
	case STR: return o->u.str;
	case FIX: sprintf(b, "%ld", o->u.i); return b;
	}
	err("no print name", o);
	return "";
}

static O *fcar(a) O *a; { return car_(arg1(a)); }
static O *fcdr(a) O *a; { return cdr_(arg1(a)); }
static O *fcons(a) O *a; { return cons(arg1(a), arg2(a)); }
static O *flist(a) O *a; { return a; }
static O *fnull(a) O *a; { return bool_(arg1(a) == nil); }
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
static O *fatom(a) O *a; { O *x; x=arg1(a); return bool_(x==nil||x->t!=CONS); }
/*
 * listp is true of nil as well as of a cons; consp and lisp are true of
 * a cons only.  from msgs, july 1987: "(dtpr l) is the franzish (lisp l)
 * or (consp l)" -- so those were the brucelisp spellings, and dtpr was
 * the franz name being added for compatibility.  lib/franz.l defines
 * dtpr on top of these.
 */
static O *flistp(a) O *a; { O *x; x=arg1(a); return bool_(x==nil||x->t==CONS); }
static O *fconsp(a) O *a; { O *x; x=arg1(a); return bool_(x!=nil&&x->t==CONS); }

static O *ftype(a) O *a;
{
	O *x;

	x = arg1(a);
	if(x == nil)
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

static O *ffixp(a) O *a; { O *x; x=arg1(a); return bool_(x!=nil&&x->t==FIX); }
static O *fstringp(a) O *a; { O *x; x=arg1(a); return bool_(x!=nil&&x->t==STR); }
static O *frplaca(a) O *a; { O *x; x=arg1(a); A(x)=arg2(a); return x; }
static O *frplacd(a) O *a; { O *x; x=arg1(a); D(x)=arg2(a); return x; }
static O *flength(a) O *a; { return fix((long)len(arg1(a))); }

static O *fnth(a) O *a;
{
	O *l;
	long n;

	n = ival(arg1(a));
	l = arg2(a);
	while(n-- > 0 && l != nil)
		l = cdr_(l);
	return car_(l);
}

static O *fnthcdr(a) O *a;
{
	O *l;
	long n;

	n = ival(arg1(a));
	l = arg2(a);
	while(n-- > 0 && l != nil)
		l = cdr_(l);
	return l;
}

static O *fmemq(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nil; l = cdr_(l))
		if(A(l) == x)
			return l;
	return nil;
}

static O *fmember(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nil; l = cdr_(l))
		if(eqp(A(l), x))
			return l;
	return nil;
}

static O *fassoc(a) O *a;
{
	O *x, *l;

	x = arg1(a);
	for(l = arg2(a); l != nil; l = cdr_(l))
		if(A(l)->t == CONS && eqp(A(A(l)), x))
			return A(l);
	return nil;
}

O *
copylist(l)
	O *l;
{
	if(l == nil || l->t != CONS)
		return l;
	return cons(A(l), copylist(D(l)));
}

static O *fappend(a) O *a;
{
	O *r, *l, *p;

	if(a == nil)
		return nil;
	if(D(a) == nil)
		return A(a);
	r = copylist(A(a));
	l = fappend(D(a));
	if(r == nil)
		return l;
	for(p = r; D(p) != nil; p = D(p))
		;
	D(p) = l;
	return r;
}

static O *fnconc(a) O *a;
{
	O *r, *l, *p;

	r = nil;
	for(; a != nil; a = D(a)){
		l = A(a);
		if(l == nil)
			continue;
		if(r == nil){
			r = l;
			continue;
		}
		for(p = r; D(p) != nil && D(p)->t == CONS; p = D(p))
			;
		D(p) = l;
	}
	return r;
}

static O *freverse(a) O *a;
{
	O *r, *l;

	r = nil;
	for(l = arg1(a); l != nil; l = cdr_(l))
		r = cons(A(l), r);
	return r;
}

static O *fmapcar(a) O *a;
{
	O *f, *l, *hd, *tl, *o;

	f = arg1(a);
	hd = nil;
	tl = 0;
	for(l = arg2(a); l != nil; l = cdr_(l)){
		o = cons(ap(f, cons(A(l), nil)), nil);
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
	for(l = arg2(a); l != nil; l = cdr_(l))
		ap(f, cons(l, nil));
	return nil;
}

static O *fapply(a) O *a; { return ap(arg1(a), arg2(a)); }
static O *fevl(a) O *a; { return ev(arg1(a)); }

static O *fget(a) O *a;
{
	O *s, *i, *p;

	s = arg1(a);
	i = arg2(a);
	if(s == 0 || s->t != SYM)
		return nil;
	for(p = PL(s); p && p != nil; p = D(D(p)))
		if(A(p) == i)
			return A(D(p));
	return nil;
}

static O *fputprop(a) O *a;
{
	O *s, *v, *i, *p;

	s = arg1(a);
	v = arg2(a);
	i = arg3(a);
	if(s->t != SYM)
		err("putprop on non-symbol", s);
	for(p = PL(s); p && p != nil; p = D(D(p)))
		if(A(p) == i){
			A(D(p)) = v;
			return v;
		}
	PL(s) = cons(i, cons(v, PL(s) ? PL(s) : nil));
	return v;
}

static O *fremprop(a) O *a;
{
	O *s, *i, *p, *q;

	s = arg1(a);
	i = arg2(a);
	if(s->t != SYM)
		return nil;
	q = 0;
	for(p = PL(s); p && p != nil; p = D(D(p))){
		if(A(p) == i){
			if(q)
				D(D(q)) = D(D(p));
			else
				PL(s) = D(D(p));
			return tee;
		}
		q = p;
	}
	return nil;
}

static O *fplist(a) O *a; { O *s; s=arg1(a); return s->t==SYM&&PL(s)?PL(s):nil; }
static O *fgetd(a) O *a; { O *s; s=arg1(a); return s->t==SYM&&FN(s)?FN(s):nil; }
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
	char b[32];

	sprintf(b, "g%05d", gsn++);
	return intern(b);
}

static O *fconcat(a) O *a;
{
	char b[2048];

	b[0] = 0;
	for(; a != nil; a = D(a))
		strncat(b, nameof(A(a)), 2000);
	return intern(b);
}

static O *fimplode(a) O *a;
{
	char b[2048];
	O *l;

	b[0] = 0;
	for(l = arg1(a); l != nil; l = cdr_(l))
		strncat(b, nameof(A(l)), 2000);
	if(b[0] == 0)
		return nil;
	return intern(b);
}

static O *fexplode(a) O *a;
{
	char *p, b[2];
	O *hd, *tl, *o;

	hd = nil;
	tl = 0;
	b[1] = 0;
	for(p = nameof(arg1(a)); *p; p++){
		b[0] = *p;
		o = cons(intern(b), nil);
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
	n = D(D(a)) != nil ? ival(arg3(a)) : (long)strlen(s);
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
static O *fmaknum(a) O *a; { O *x; x=arg1(a); return fix(x==nil?0L:(long)x); }

static O *fadd1(a) O *a; { return fix(ival(arg1(a)) + 1); }
static O *fsub1(a) O *a; { return fix(ival(arg1(a)) - 1); }
static O *fminus(a) O *a; { return fix(-ival(arg1(a))); }

static O *fsum(a) O *a;
{
	long v;

	for(v = 0; a != nil; a = D(a))
		v += ival(A(a));
	return fix(v);
}

static O *fdiff(a) O *a;
{
	long v;

	v = ival(arg1(a));
	for(a = D(a); a != nil; a = D(a))
		v -= ival(A(a));
	return fix(v);
}

static O *ftimes(a) O *a;
{
	long v;

	for(v = 1; a != nil; a = D(a))
		v *= ival(A(a));
	return fix(v);
}

static O *fquotient(a) O *a;
{
	long v, d;

	v = ival(arg1(a));
	for(a = D(a); a != nil; a = D(a)){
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
	for(a = D(a); a != nil; a = D(a))
		if((x = ival(A(a))) > v)
			v = x;
	return fix(v);
}

static O *fmin(a) O *a;
{
	long v, x;

	v = ival(arg1(a));
	for(a = D(a); a != nil; a = D(a))
		if((x = ival(A(a))) < v)
			v = x;
	return fix(v);
}

static O *flessp(a) O *a; { return bool_(ival(arg1(a)) < ival(arg2(a))); }
static O *fgreaterp(a) O *a; { return bool_(ival(arg1(a)) > ival(arg2(a))); }
static O *fzerop(a) O *a; { O *x; x=arg1(a); return bool_(x!=nil&&x->t==FIX&&x->u.i==0); }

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
	for(a = D(D(a)); a != nil; a = D(a)){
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
	if(arg2(a) != nil && arg2(a)->t == PRT)
		op = arg2(a)->u.fp;
	pr(arg1(a), 0);
	op = sv;
	return arg1(a);
}

static O *fprint(a) O *a;
{
	FILE *sv;

	sv = op;
	if(arg2(a) != nil && arg2(a)->t == PRT)
		op = arg2(a)->u.fp;
	pr(arg1(a), 1);
	op = sv;
	return arg1(a);
}

static O *fterpr(a) O *a; { putc('\n', op); return nil; }

static O *ffileopen(a) O *a;
{
	FILE *f;
	O *o;

	f = fopen(nameof(arg1(a)), arg2(a)==nil ? "r" : nameof(arg2(a)));
	if(f == 0)
		return nil;
	o = mk(PRT);
	o->u.fp = f;
	return o;
}

static O *fclose_(a) O *a;
{
	O *p;

	p = arg1(a);
	if(p != nil && p->t == PRT && p->u.fp){
		fclose(p->u.fp);
		p->u.fp = 0;
	}
	return nil;
}

static O *ffilestat(a) O *a;
{
	FILE *f;

	if((f = fopen(nameof(arg1(a)), "r")) == 0)
		return nil;
	fclose(f);
	return tee;
}

static O *fread_(a) O *a;
{
	FILE *sv;
	int sp;
	O *r, *eofv;

	eofv = D(a) != nil ? arg2(a) : eofo;
	sv = ip;
	sp = pback;
	if(arg1(a) != nil && arg1(a)->t == PRT)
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

	f = arg1(a)!=nil && arg1(a)->t==PRT ? arg1(a)->u.fp : stdin;
	if(f == 0 || (c = getc(f)) == EOF)
		return D(a) != nil ? arg2(a) : eofo;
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
	exit(a == nil ? 0 : (int)ival(arg1(a)));
	return nil;
}

static O *fload(a) O *a; { return loadf(nameof(arg1(a))); }

/* --------------------------------------------------------- special forms */

static O *squote(f) O *f; { return car_(cdr_(f)); }

static O *scond(f) O *f;
{
	O *cl, *r, *b;

	for(cl = cdr_(f); cl != nil; cl = D(cl)){
		b = A(cl);
		r = ev(car_(b));
		if(r != nil){
			for(b = cdr_(b); b != nil; b = D(b))
				r = ev(A(b));
			return r;
		}
	}
	return nil;
}

static O *sand(f) O *f;
{
	O *r;

	r = tee;
	for(f = cdr_(f); f != nil; f = D(f))
		if((r = ev(A(f))) == nil)
			return nil;
	return r;
}

static O *sor(f) O *f;
{
	O *r;

	for(f = cdr_(f); f != nil; f = D(f))
		if((r = ev(A(f))) != nil)
			return r;
	return nil;
}

static O *fnot(a) O *a; { return bool_(arg1(a) == nil); }

static O *ssetq(f) O *f;
{
	O *s, *v;

	v = nil;
	for(f = cdr_(f); f != nil; f = D(D(f))){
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
	for(v = car_(cdr_(f)); v != nil; v = cdr_(v))
		bind(A(v), nil);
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
	return nil;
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
	return nil;
}

static O *serrset(f) O *f;
{
	jmp_buf here;
	jmp_buf *sv;
	struct pjmp *pv;
	O *r;
	int b0, quiet;

	sv = ejmp;
	pv = pjs;
	b0 = bsp;
	quiet = D(D(f)) != nil && car_(cdr_(cdr_(f))) == nil;
	ejmp = &here;
	if(setjmp(here)){
		ejmp = sv;
		pjs = pv;
		unbind(b0);
		if(!quiet)
			fprintf(stderr, "bl: %s\n", errbuf);
		return nil;
	}
	r = ev(car_(cdr_(f)));
	ejmp = sv;
	return cons(r, nil);
}

static O *serr(f) O *f; { err("err", (O *)0); return nil; }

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
	for(; vars != nil; vars = cdr_(vars)){
		bind(A(vars), vals == nil ? nil : A(vals));
		vals = cdr_(vals);
	}
	r = nil;
	for(f = cdr_(cdr_(cdr_(f))); f != nil; f = D(f))
		r = ev(A(f));
	unbind(b0);
	return r;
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

struct fe { char *nm; O *(*f)(); };

struct fe subs[] = {
	"car", fcar, "cdr", fcdr, "cons", fcons, "list", flist,
	"null", fnull, "not", fnot, "eq", feq, "equal", fequal,
	"atom", fatom, "listp", flistp, "consp", fconsp, "lisp", fconsp,
	"type", ftype,
	"fixp", ffixp, "stringp", fstringp,
	"rplaca", frplaca, "rplacd", frplacd, "length", flength,
	"nth", fnth, "nthcdr", fnthcdr, "memq", fmemq, "member", fmember,
	"assoc", fassoc, "append", fappend, "nconc", fnconc,
	"reverse", freverse, "mapcar", fmapcar, "mapc", fmapc, "map", fmapc,
	"apply", fapply, "eval", fevl,
	"get", fget, "putprop", fputprop, "remprop", fremprop,
	"plist", fplist, "getd", fgetd, "putd", fputd, "boundp", fboundp,
	"set", fset, "gensym", fgensym,
	"concat", fconcat, "uconcat", fconcat,
	"implode", fimplode, "explode", fexplode, "get_pname", fgetpname,
	"ascii", fascii, "substring", fsubstring, "maknum", fmaknum,
	"add1", fadd1, "1+", fadd1, "sub1", fsub1, "1-", fsub1,
	"minus", fminus, "sum", fsum, "add", fsum, "plus", fsum,
	"diff", fdiff, "difference", fdiff,
	"times", ftimes, "product", ftimes,
	"quotient", fquotient, "mod", fmod, "remainder", fmod,
	"max", fmax, "min", fmin, "lessp", flessp, "greaterp", fgreaterp,
	"zerop", fzerop, "lsh", flsh, "boole", fboole,
	"princ", fprinc, "patom", fprinc, "print", fprint,
	"terpr", fterpr, "terpri", fterpr,
	"fileopen", ffileopen, "close", fclose_, "filestat", ffilestat,
	"read", fread_, "readc", freadc, "arg", farg, "exit", fexit,
	"load", fload,
	"caar", fcaar, "cadr", fcadr, "cdar", fcdar, "cddr", fcddr,
	"caddr", fcaddr, "cdddr", fcdddr, "cddar", fcddar, "cadar", fcadar,
	"caadr", fcaadr, "cdadr", fcdadr, "caddar", fcaddar,
	"cadddr", fcadddr, "cddddr", fcddddr,
	0, 0
};

struct fe fsubs[] = {
	"quote", squote, "cond", scond, "and", sand, "or", sor,
	"setq", ssetq, "def", sdef, "prog", sprog, "go", sgo,
	"return", sreturn, "errset", serrset, "err", serr,
	"trace", strace, "untrace", strace, "progv", sprogv,
	0, 0
};

init()
{
	int i;

	nil = intern("nil");
	VL(nil) = nil;
	tee = intern("t");
	VL(tee) = tee;
	lam = intern("lambda");
	nlam = intern("nlambda");
	lex = intern("lexpr");
	mac = intern("macro");
	quot = intern("quote");
	dot = intern("$dot$");
	eofo = intern("$eof$");
	for(i = 0; subs[i].nm; i++)
		defsub(subs[i].nm, subs[i].f, SUB);
	for(i = 0; fsubs[i].nm; i++)
		defsub(fsubs[i].nm, fsubs[i].f, FSU);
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
		sprintf(b, "%.400s.l", nm);
		f = fopen(b, "r");
	}
	if(f == 0)
		return nil;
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
	static jmp_buf top;
	O *o;
	int i;

	op = stdout;
	ip = stdin;
	init();
	for(i = 1; i < argc; i++)
		if(loadf(argv[i]) == nil)
			fprintf(stderr, "bl: cannot load %s\n", argv[i]);
	ip = stdin;
	pback = -2;
	for(;;){
		ejmp = &top;
		if(setjmp(top))
			fprintf(stderr, "bl: %s\n", errbuf);
		for(;;){
			o = rd();
			if(o == eofo)
				return 0;
			ev(o);
		}
	}
}
