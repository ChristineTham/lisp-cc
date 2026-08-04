/* EXPECT 0 -- K&R bitfields: packing, sign, RMW.
   int fields are SIGNED here (K&R leaves the sign implementation
   defined), so an n-bit field holds -2^(n-1) .. 2^(n-1)-1. */
struct flags {
	int a : 3;
	int b : 5;
	int c : 24;
	unsigned pad0 : 0;	/* close the container */
	int d : 4;
	int wide : 40;
	char tail;
};
struct flags f;
main()
{
	/* one container for a,b,c; :0 closes it; d,wide share a second;
	   tail follows -- 8 + 8 + 1 -> 24 with padding */
	if (sizeof(struct flags) != 24) return 1;

	f.a = 3;
	f.b = 13;
	f.c = 100000;
	f.d = -1;
	f.wide = 123456789;
	f.tail = 'x';
	if (f.a != 3) return 2;
	if (f.b != 13) return 3;
	if (f.c != 100000) return 4;
	if (f.d != -1) return 5;	/* int fields are signed */
	if (f.wide != 123456789) return 6;
	if (f.tail != 'x') return 7;

	/* truncation on store: 3 bits hold -4..3 */
	f.a = 5;
	if (f.a != -3) return 8;	/* 101 sign-extended */
	f.a = 3;
	f.a = f.a + 1;
	if (f.a != -4) return 9;	/* wraps in 3 bits */

	/* neighbours must survive a store */
	f.b = 9;
	if (f.a != -4 || f.c != 100000) return 10;

	/* compound assignment and increment */
	f.d = 2;
	f.d += 3;
	if (f.d != 5) return 11;
	f.d++;
	if (f.d != 6) return 12;
	f.d -= 10;
	if (f.d != -4) return 13;

	/* through a pointer */
	{
		struct flags *p;
		p = &f;
		p->b = 11;
		if (p->b != 11) return 14;
		if (f.b != 11) return 15;
	}
	return 0;
}
