/* EXPECT 0 -- V7LIB: the printf family, integer and floating */
/* OUTPUT v7 printf ok */
#include <stdio.h>

char *sprintf();

static
chk(got, want)
char *got, *want;
{
	if (strcmp(got, want)) {
		puts(got);
		exit(1);
	}
}

main()
{
	char b[128];

	chk(sprintf(b, "%d|%d|%d", 0, -42, 12345678901), "0|-42|12345678901");
	chk(sprintf(b, "%o|%x|%u", 8, 255, 7), "10|ff|7");
	chk(sprintf(b, "%c%c%c", 'v', '7', '!'), "v7!");
	chk(sprintf(b, "[%6d][%-6d][%06d]", 42, 42, 42), "[    42][42    ][000042]");
	chk(sprintf(b, "[%6s][%-6s][%.2s]", "abc", "abc", "abc"), "[   abc][abc   ][ab]");
	chk(sprintf(b, "[%*d]", 5, 7), "[    7]");
	chk(sprintf(b, "%D %O %U", 1L, 8L, 2L), "1 10 2");
	chk(sprintf(b, "100%% ok"), "100% ok");
	chk(sprintf(b, "%f", 3.5), "3.500000");
	chk(sprintf(b, "%.2f", -1.005e2), "-100.50");
	chk(sprintf(b, "%.0f", 2.75), "3");
	chk(sprintf(b, "%e", 12345.678), "1.234568e+04");
	chk(sprintf(b, "%.1e", -0.0025), "-2.5e-03");
	chk(sprintf(b, "%g|%g|%g", 0.25, 100.0, 3.0e10), "0.25|100|3e+10");
	chk(sprintf(b, "%8.2f|%-8.2f|", 3.14159, 3.14159), "    3.14|3.14    |");
	chk(sprintf(b, "a%db%fc%dd%fe%s", 1, 2.5, 3, 4.75, "z"),
		"a1b2.500000c3d4.750000ez");

	printf("v7 %s ok\n", "printf");
	exit(0);
}
