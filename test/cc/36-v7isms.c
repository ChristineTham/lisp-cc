/* EXPECT 0 -- the idioms the v7 commands taught the compiler:
 * two-token bases, enums as integrals, int/pointer interchange,
 * array parameters, a label riding before default, sizeof(x) */
struct nodelist {
	struct nodelist *next;
	enum { DEAD, LIVE } live;
} first;

char dayw[] = { " S  M Tu  W Th  F  S" };
unsigned short words[8];
char *table = dayw + 3;

count(av)
char *av[];
{
	register n;

	n = 0;
	while (*av++)
		n++;
	return n;
}

classify(c)
{
	register r;

	r = 0;
	switch (c) {
	case '\0':
		return 100;
	case '$':
		if (c != '$')
			goto defchar;
		return 1;
	defchar:
	default:
		r = 2;
	}
	return r;
}

main()
{
	char *v[4];
	struct nodelist *p;

	v[0] = "a"; v[1] = "b"; v[2] = "c"; v[3] = 0;
	if (count(v) != 3) return 1;

	first.live = LIVE;
	if (first.live != LIVE) return 2;
	first.next = 0;
	if (first.next != 0) return 3;
	p = 0;
	if (p != 0) return 4;

	words[3] = 0177777;
	if (words[3] != 0177777) return 5;
	if (sizeof(words) != 16 || sizeof(words[3]) != 2) return 6;

	if (dayw[1] != 'S' || sizeof(dayw) != 21) return 7;
	if (*table != ' ' || table[1] != 'M') return 8;

	if (classify('x') != 2) return 9;
	if (classify('$') != 1) return 10;
	if (classify('\0') != 100) return 11;

	return 0;
}
