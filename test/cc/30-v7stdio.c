/* EXPECT 0 -- V7LIB: the v7 stdio, file i/o round trip */
/* OUTPUT v7 stdio ok */
#include <stdio.h>

char f[] = "/tmp/v7stdio.tmp";

main()
{
	FILE *fp;
	char line[64];
	register c;
	int n;
	long pos;

	fp = fopen(f, "w");
	if (fp == NULL) exit(1);
	fputs("alpha\n", fp);
	fputs("beta\n", fp);
	putw(0x1234, fp);
	fclose(fp);

	fp = fopen(f, "r");
	if (fp == NULL) exit(2);
	if (fgets(line, 64, fp) == NULL || strcmp(line, "alpha\n")) exit(3);
	pos = ftell(fp);
	if (pos != 6) exit(4);
	c = getc(fp);
	if (c != 'b') exit(5);
	ungetc(c, fp);
	if (getc(fp) != 'b') exit(6);
	if (fgets(line, 64, fp) == NULL || strcmp(line, "eta\n")) exit(7);
	if (getw(fp) != 0x1234) exit(8);
	if (getc(fp) != EOF) exit(9);
	if (!feof(fp)) exit(10);
	rewind(fp);
	if (getc(fp) != 'a') exit(11);
	fseek(fp, 6L, 0);
	if (getc(fp) != 'b') exit(12);
	fclose(fp);

	fp = fopen(f, "a");
	if (fp == NULL) exit(13);
	fputs("tail\n", fp);
	fclose(fp);
	fp = fopen(f, "r");
	fseek(fp, 0L, 2);
	pos = ftell(fp);
	if (pos != 18) exit(14);
	fclose(fp);

	unlink(f);
	puts("v7 stdio ok");
	exit(0);
}
