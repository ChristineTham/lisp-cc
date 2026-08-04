/* EXPECT 0 -- nested unions and structs, typedef forward, member chains */
typedef struct O O;
struct O {
	char t;
	union {
		struct { O *a, *d; } c;
		long i;
		struct { char *nm; O *v; } s;
	} u;
};
O pool[8];
int next;
O *mk(t) int t; { O *o; o = &pool[next]; next++; o->t = t; return o; }
main()
{
	O *x; O *y;
	x = mk(1);
	y = mk(0);
	y->u.c.a = x;
	y->u.c.d = 0;
	x->u.i = 42;
	if (y->u.c.a->u.i != 42) return 1;
	if (y->t != 0) return 2;
	x->u.s.nm = "sym";
	if (x->u.s.nm[0] != 's') return 3;
	if (sizeof(O) != 24) return 4;	/* char + pad + 16-byte union */
	return 0;
}
