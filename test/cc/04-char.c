/* EXPECT 0 -- char storage, sign extension, char arrays and strings */
char buf[16];
main()
{
	char c; char *s; int n;
	c = 'A';
	if (c != 65) return 1;
	c = c + 1;
	if (c != 66) return 2;
	buf[0] = 'h'; buf[1] = 'i'; buf[2] = 0;
	if (buf[0] != 104) return 3;
	if (buf[1] != 105) return 4;
	s = "abc";
	if (s[0] != 97) return 5;
	if (s[2] != 99) return 6;
	if (s[3] != 0) return 7;
	n = 0;
	s = buf;
	while (*s) { n++; s++; }
	if (n != 2) return 8;
	c = -1;
	if (c != -1) return 9;
	return 0;
}
