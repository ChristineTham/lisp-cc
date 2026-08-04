/*
 * bl - brucelisp.  a small franz, enough to run the tiny c compiler.
 *
 * include after <stdio.h>; FILE appears below.
 *
 * one object type does for everything.  shallow binding, no gc: a
 * compiler reads a file and exits, so the arena is bounded and the
 * operating system is the collector.
 */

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
 * go and return unwind to the enclosing prog by longjmp; *throw
 * unwinds to its *catch the same way.
 */
struct pjmp {
	int *j;			/* a JBLEN buffer in prg's own frame */
	struct pjmp *up;
	O *tag, *val;
};

#define NCATCH 200

/*
 * the lisp nil is spelled nilo in the c: the compiler that compiles
 * this program uses its own nil to mean "no name here", so no tiny c
 * program can declare an identifier called nil.
 */
extern O *nilo, *tee, *lam, *nlam, *lex, *mac, *quot, *dot, *eofo;
extern O *unqo, *splo, *conso, *appendo;

extern O *oblist[];		/* atom.c */
extern O *lexargv[];		/* eval.c: lexpr argument stack */
extern int lexn, lexbase;
extern O *bsym[], *bval[];	/* eval.c: shallow binding stack */
extern int bsp;
extern struct pjmp *pjs;
extern O *cattag[], *thrownv;	/* eval.c: catch frames */
extern int *catjb[];
extern int catbsp[], catan[], catchsp;
extern int *ejmp;		/* error.c: innermost errset */
extern char errbuf[];
extern char nmbuf[];		/* sym.c */
extern FILE *ip;		/* read.c: input port */
extern int pback;		/* read.c: one-character pushback */
extern FILE *op;		/* print.c: output port */

/* alloc.c */
extern char *al(), *strsave();
extern O *mk(), *cons(), *fix(), *mkstr(), *list2(), *list3();

/* atom.c */
extern int hash();
extern O *intern();

/* error.c */
extern int err(), diag();

/* print.c */
extern int needbar(), pratom(), pr(), pnum(), numstr();

/* read.c */
extern int rdc(), unrdc(), term(), skip();
extern O *rdlist(), *rdtok(), *rdstr(), *rd(), *bq();

/* eval.c */
extern int bind(), unbind(), length(), bindargs();
extern O *car(), *cdr(), *evlis(), *prg(), *apfn(), *ev(), *ap();
extern O *arg1(), *arg2(), *arg3();
extern O *farg(), *fapply(), *fevl(), *ffuncall();

/* form.c */
extern O *squote(), *scond(), *sand(), *sor(), *ssetq(), *sdef();
extern O *sprog(), *sgo(), *sreturn(), *serrset(), *serr();
extern O *strace(), *sprogv(), *scatch(), *sthrow();

/* list.c */
extern int eqp();
extern O *truth(), *copylist(), *subst1(), *cxr();
extern O *fcar(), *fcdr(), *fcons(), *flist(), *fnull(), *feq();
extern O *fequal(), *fatom(), *flistp(), *fconsp(), *ftype();
extern O *ffixp(), *fstringp(), *frplaca(), *frplacd(), *flength();
extern O *fnth(), *fnthcdr(), *fmemq(), *fmember(), *fassoc();
extern O *fappend(), *fnconc(), *freverse(), *fmapcar(), *fmapc();
extern O *fassq(), *fdelq(), *fdelete(), *fnreverse(), *flast();
extern O *fsubst(), *fnot();
extern O *fcaar(), *fcadr(), *fcdar(), *fcddr(), *fcaddr(), *fcdddr();
extern O *fcddar(), *fcadar(), *fcaadr(), *fcdadr(), *fcaddar();
extern O *fcadddr(), *fcddddr();

/* arith.c */
extern long ival();
extern O *fadd1(), *fsub1(), *fminus(), *fsum(), *fdiff(), *ftimes();
extern O *fquotient(), *fmodop(), *fmax(), *fmin(), *flessp();
extern O *fgreaterp(), *fzerop(), *flsh(), *fboole();

/* sym.c */
extern char *nameof();
extern O *fget(), *fputprop(), *fremprop(), *fplist(), *fgetd();
extern O *fputd(), *fboundp(), *fset(), *fgensym(), *fconcat();
extern O *fimplode(), *fexplode(), *fgetpname(), *fascii();
extern O *fsubstring(), *fmaknum();

/* io.c */
extern O *fprinc(), *fprint(), *fterpr(), *ffileopen(), *closefn();
extern O *ffilestat(), *readfn(), *freadc(), *fexit(), *fload();
extern O *loadf();

/* init.c */
extern int defsub(), init();
