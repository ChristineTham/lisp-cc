/* EXPECT 0 -- V7LIB: strings, ctype, numbers, qsort, malloc */
/* OUTPUT v7 gen ok */
#include <stdio.h>
#include <ctype.h>

char *strcpy(), *strcat(), *strncpy(), *strncat(), *index(), *rindex();
char *malloc(), *realloc(), *calloc(), *getenv();
double atof();

static
cmp(a, b)
char **a, **b;
{
	return(strcmp(*a, *b));
}

char *words[4];

main()
{
	char buf[64];
	register char *p;
	register i;
	int r1, r2;
	double d;

	strcpy(buf, "hello");
	strcat(buf, ", world");
	if (strlen(buf) != 12) exit(1);
	if (strcmp(buf, "hello, world")) exit(2);
	if (strncmp(buf, "hello!", 5)) exit(3);
	if (index(buf, 'w') != buf+7) exit(4);
	if (rindex(buf, 'l') != buf+10) exit(5);
	strncpy(buf, "XY", 2);
	if (strcmp(buf, "XYllo, world")) exit(6);

	if (!isalpha('q') || isalpha('3')) exit(7);
	if (!isdigit('7') || isdigit('x')) exit(8);
	if (!isspace(' ') || !isupper('A') || !islower('z')) exit(9);
	if (toupper('a') != 'A' || tolower('Z') != 'z') exit(10);

	if (atoi("  -493") != -493) exit(11);
	if (atol("70000000000") != 70000000000) exit(12);
	if (abs(-9) != 9) exit(13);
	d = atof("12.25e2");
	if (d != 1225.0) exit(14);

	srand(77); r1 = rand();
	srand(77); r2 = rand();
	if (r1 != r2 || r1 < 0 || r1 > 077777) exit(15);

	words[0] = "pear"; words[1] = "apple";
	words[2] = "quince"; words[3] = "fig";
	qsort(words, 4, sizeof (char *), cmp);
	if (strcmp(words[0], "apple") || strcmp(words[3], "quince")) exit(16);

	p = malloc(100);
	if (p == 0) exit(17);
	for (i = 0; i < 100; i++) p[i] = i;
	free(p);
	p = malloc(60);
	for (i = 0; i < 60; i++) p[i] = 60-i;
	p = realloc(p, 200);
	if (p == 0 || p[0] != 60 || p[59] != 1) exit(18);
	p = calloc(8, 8);
	if (p == 0 || p[0] != 0 || p[63] != 0) exit(19);

	if (getenv("PATH") == 0) exit(20);

	puts("v7 gen ok");
	exit(0);
}
