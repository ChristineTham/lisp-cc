/* EXPECT 0 -- long, unsigned, short and signed are synonyms for int */
long  a;
unsigned b;
short c;
signed d;
long *p;
main()
{
	long x; unsigned y;
	a = 1000000000;
	a = a * 4;              /* would overflow a 32-bit int */
	if (a != 4000000000) return 1;
	b = 7; c = 8; d = 9;
	if (b + c + d != 24) return 2;
	x = 5; y = 6;
	if (x + y != 11) return 3;
	p = &a;
	if (*p != 4000000000) return 4;
	if (sizeof(long) != 8) return 5;
	if (sizeof(int) != sizeof(long)) return 6;
	return 0;
}
