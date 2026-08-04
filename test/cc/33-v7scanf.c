/* EXPECT 0 -- V7LIB: doscan 1979, fed by sscanf and fscanf */
/* OUTPUT v7 scanf ok */
#include <stdio.h>

char t[] = "/tmp/v7scanf.tmp";

main()
{
	int a, b, n;
	long l;
	short h;
	int x, o;
	char s[32], u[32], c;
	double d;
	float fl;
	FILE *fp;

	n = sscanf("42 -17", "%d %d", &a, &b);
	if (n != 2 || a != 42 || b != -17) exit(1);
	n = sscanf("dec 10 oct 10 hex ff", "dec %d oct %o hex %x", &a, &o, &x);
	if (n != 3 || a != 10 || o != 8 || x != 255) exit(2);
	n = sscanf("word rest", "%s", s);
	if (n != 1 || strcmp(s, "word")) exit(3);
	n = sscanf("abcde", "%3s%s", s, u);
	if (n != 2 || strcmp(s, "abc") || strcmp(u, "de")) exit(4);
	n = sscanf("Q", "%c", &c);
	if (n != 1 || c != 'Q') exit(5);
	n = sscanf("3.75", "%lf", &d);
	if (n != 1 || d != 3.75) exit(6);
	n = sscanf("2.5", "%f", &fl);
	if (n != 1 || fl != 2.5) exit(7);
	n = sscanf("123456789012", "%ld", &l);
	if (n != 1 || l != 123456789012) exit(8);
	n = sscanf("-77", "%hd", &h);
	if (n != 1 || h != -77) exit(9);
	n = sscanf("aabcax", "%[abc]", s);
	if (n != 1 || strcmp(s, "aabca")) exit(10);
	n = sscanf("12x", "%d%c", &a, &c);
	if (n != 2 || a != 12 || c != 'x') exit(11);
	n = sscanf("  9 4", "%*d%d", &a);
	if (n != 1 || a != 4) exit(12);

	fp = fopen(t, "w");
	if (fp == NULL) exit(13);
	fprintf(fp, "%d %s %f\n", 314, "pie", 2.71828);
	fclose(fp);
	fp = fopen(t, "r");
	n = fscanf(fp, "%d %s %lf", &a, s, &d);
	fclose(fp);
	unlink(t);
	if (n != 3 || a != 314 || strcmp(s, "pie")) exit(14);
	if (d < 2.71827 || d > 2.71829) exit(15);

	puts("v7 scanf ok");
	exit(0);
}
