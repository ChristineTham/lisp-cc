#include	<stdio.h>

/* See the note in printf.c. */
char *
sprintf(str, fmt, i1, i2, i3, i4, i5, i6, d1, d2, d3, d4, d5, d6, d7)
char *str, *fmt;
long i1, i2, i3, i4, i5, i6;
double d1, d2, d3, d4, d5, d6, d7;
{
	struct _iobuf _strbuf;
	long iv[6];
	double dv[7];

	iv[0] = i1; iv[1] = i2; iv[2] = i3;
	iv[3] = i4; iv[4] = i5; iv[5] = i6;
	dv[0] = d1; dv[1] = d2; dv[2] = d3; dv[3] = d4;
	dv[4] = d5; dv[5] = d6; dv[6] = d7;
	_strbuf._flag = _IOWRT+_IOSTRG;
	_strbuf._ptr = str;
	_strbuf._cnt = 32767;
	_doprnt(fmt, iv, dv, &_strbuf);
	putc('\0', &_strbuf);
	return(str);
}
