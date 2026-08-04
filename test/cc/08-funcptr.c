/* EXPECT 0 -- function pointers: a dispatch table without a switch */
int (*table[4])();
int (*fp)();

add(a, b) int a; int b; { return a + b; }
sub_(a, b) int a; int b; { return a - b; }
mul(a, b) int a; int b; { return a * b; }
neg(a, b) int a; int b; { return 0 - a; }

apply2(f, a, b) int (*f)(); int a; int b; { return f(a, b); }

main()
{
	int i; int s;
	fp = add;
	if (fp(3, 4) != 7) return 1;
	fp = mul;
	if (fp(3, 4) != 12) return 2;
	if (apply2(sub_, 10, 3) != 7) return 3;
	table[0] = add;
	table[1] = sub_;
	table[2] = mul;
	table[3] = neg;
	if (table[0](8, 2) != 10) return 4;
	if (table[1](8, 2) != 6) return 5;
	if (table[2](8, 2) != 16) return 6;
	if (table[3](8, 2) != -8) return 7;
	s = 0;
	for (i = 0; i < 4; i++) s = s + table[i](6, 2);
	if (s != 8 + 4 + 12 + -6) return 8;
	return 0;
}
