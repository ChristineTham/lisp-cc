/* EXPECT 0 -- function pointers in struct members, (*p->f)() calls */
struct op { char *name; int (*fn)(); };
struct op ops[3] = { {"dbl", 0}, {"neg", 0}, {0, 0} };
dbl(n) int n; { return n * 2; }
neg(n) int n; { return -n; }
main()
{
	struct op *p;
	ops[0].fn = dbl;
	ops[1].fn = neg;
	p = ops;
	if ((*p->fn)(21) != 42) return 1;
	p++;
	if ((*p->fn)(5) != -5) return 2;
	if (p->name[0] != 'n') return 3;
	/* implicit call through member, modern spelling */
	if (ops[0].fn(3) != 6) return 4;
	return 0;
}
