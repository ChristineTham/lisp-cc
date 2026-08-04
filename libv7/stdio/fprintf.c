#include	<stdio.h>

/* See the note in printf.c: iop and fmt take two of the eight
 * integer registers, so six integer arguments remain. */
fprintf(iop, fmt, i1, i2, i3, i4, i5, i6, d1, d2, d3, d4, d5, d6, d7)
FILE *iop;
char *fmt;
long i1, i2, i3, i4, i5, i6;
double d1, d2, d3, d4, d5, d6, d7;
{
	long iv[6];
	double dv[7];

	iv[0] = i1; iv[1] = i2; iv[2] = i3;
	iv[3] = i4; iv[4] = i5; iv[5] = i6;
	dv[0] = d1; dv[1] = d2; dv[2] = d3; dv[3] = d4;
	dv[4] = d5; dv[5] = d6; dv[6] = d7;
	_doprnt(fmt, iv, dv, iop);
	return(ferror(iop)? EOF: 0);
}
