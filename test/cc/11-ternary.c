/* EXPECT 0 -- the conditional operator */
int g;
max2(a, b) int a; int b; { return a > b ? a : b; }
sign(n) int n; { return n < 0 ? -1 : n > 0 ? 1 : 0; }
main()
{
	int x; int *p; char *s;
	if (max2(3, 9) != 9) return 1;
	if (max2(9, 3) != 9) return 2;
	if (sign(-5) != -1) return 3;
	if (sign(7) != 1) return 4;
	if (sign(0) != 0) return 5;
	x = 1 ? 10 : 20;
	if (x != 10) return 6;
	g = 4;
	x = g == 4 ? g + 1 : g - 1;
	if (x != 5) return 7;
	p = g ? &g : 0;
	if (*p != 4) return 8;
	s = g ? "yes" : "no";
	if (s[0] != 'y') return 9;
	/* nested and in argument position */
	if (max2(g > 0 ? g : -g, 3) != 4) return 10;
	return 0;
}
