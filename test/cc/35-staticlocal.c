/* EXPECT 0 -- block-scope statics keep their value across calls,
 * and two functions may hide the same name */
char *
take(n)
{
	static char pool[40];
	static int used;
	char *p;

	p = &pool[used];
	used = used + n;
	return p;
}

bump()
{
	static n;

	n++;
	return n;
}

other()
{
	static n;

	n = n + 10;
	return n;
}

main()
{
	char *a, *b;

	bump(); bump();
	if (bump() != 3) return 1;
	if (other() != 10) return 2;
	if (bump() != 4) return 3;
	a = take(8);
	b = take(4);
	if (b - a != 8) return 4;
	*a = 'x';
	if (take(0) - b != 4) return 5;
	return 0;
}
