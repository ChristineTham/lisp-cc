/* EXPECT 0 -- assignment in condition, comma, char walks, do-while */
char buf[32];
copy(d, s) char *d; char *s;
{
	while (*d++ = *s++)
		;
}
main()
{
	int i; int j; int c;
	char *p;
	copy(buf, "hello");
	if (buf[4] != 'o' || buf[5] != 0) return 1;
	i = 0;
	p = buf;
	while ((c = *p++) != 0)
		i++;
	if (i != 5) return 2;
	for (i = 0, j = 10; i < j; i++, j--)
		;
	if (i != 5 || j != 5) return 3;
	i = 0;
	do i++; while (i < 3);
	if (i != 3) return 4;
	return 0;
}
