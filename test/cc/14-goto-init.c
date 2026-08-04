/* EXPECT 0 -- goto, labels, local initialisers, static functions, bare return */
static int hidden;

static bump(n) int n; { hidden = hidden + n; return hidden; }

check() { int unused; if (hidden < 0) return; hidden = hidden + 100; }

main()
{
	int i = 3;
	int j = i * 2 + 1;
	int k = 0;

	if (j != 7) return 1;
	i = 0;
retry:
	i = i + 1;
	if (i < 5) goto retry;
	if (i != 5) return 2;
	/* forward goto skips code */
	goto past;
	k = 999;
past:
	if (k != 0) return 3;
	if (bump(4) != 4) return 4;
	check();
	if (hidden != 104) return 5;
	return 0;
}
