/* EXPECT 0 -- short: a 16-bit storage width that promotes to int */
short sg = -7;
short sarr[4] = { 100, -200, 30000, -30000 };
struct mix { char c; short s; int i; };
struct mix m = { 1, -2, 3 };
main()
{
	short s; int i;

	if (sizeof(short) != 2) return 1;
	if (sizeof(struct mix) != 16) return 2;	/* 0,2,8 + pad */

	s = 1000;
	if (s != 1000) return 3;
	s = s * 100;			/* 100000 truncates to 16 bits */
	if (s == 100000) return 4;
	if (s != -31072) return 5;	/* 100000 mod 2^16, sign extended */

	s = -1;
	if (s != -1) return 6;		/* sign extension on load */
	i = s;
	if (i != -1) return 7;

	if (sg != -7) return 8;
	if (sarr[2] != 30000) return 9;
	if (sarr[3] != -30000) return 10;
	if (m.c != 1 || m.s != -2 || m.i != 3) return 11;

	s = 10;
	s += 5;  if (s != 15) return 12;
	s++;     if (s != 16) return 13;
	--s;     if (s != 15) return 14;

	/* a short in a condition */
	s = 0;
	if (s) return 15;
	s = -30000;
	if (!s) return 16;
	return 0;
}
