/* EXPECT 0 -- the 32/64-bit libc boundary: getc, strcmp, EOF */
#include <stdio.h>
#include <string.h>
main()
{
	FILE *f;
	int c; int n;
	f = fopen("/etc/hosts", "r");
	if (f == NULL) return 1;
	n = 0;
	while ((c = getc(f)) != EOF && n < 100000)
		n++;
	fclose(f);
	if (n < 1) return 2;			/* read something */
	if (c != EOF) return 3;			/* and saw a real EOF */
	if (strcmp("abc", "abc") != 0) return 4;
	if (strcmp("abc", "abd") >= 0) return 5;
	if (strcmp("abd", "abc") <= 0) return 6;
	return 0;
}
