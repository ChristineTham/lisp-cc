#include	<stdio.h>

/*
 * As with printf.c, the PDP-11 version passed &args and _doscan
 * walked the argument words on the stack.  Every scanf argument is
 * a pointer, and pointers all travel in the integer registers, so
 * naming them is enough; _doscan itself is the 1979 code, walking
 * an array of pointers exactly as it walked the stack.
 */
scanf(fmt, p1, p2, p3, p4, p5, p6, p7)
char *fmt;
int *p1, *p2, *p3, *p4, *p5, *p6, *p7;
{
	int *pv[7];

	pv[0] = p1; pv[1] = p2; pv[2] = p3; pv[3] = p4;
	pv[4] = p5; pv[5] = p6; pv[6] = p7;
	return(_doscan(stdin, fmt, pv));
}

fscanf(iop, fmt, p1, p2, p3, p4, p5, p6)
FILE *iop;
char *fmt;
int *p1, *p2, *p3, *p4, *p5, *p6;
{
	int *pv[6];

	pv[0] = p1; pv[1] = p2; pv[2] = p3;
	pv[3] = p4; pv[4] = p5; pv[5] = p6;
	return(_doscan(iop, fmt, pv));
}

sscanf(str, fmt, p1, p2, p3, p4, p5, p6)
register char *str;
char *fmt;
int *p1, *p2, *p3, *p4, *p5, *p6;
{
	FILE _strbuf;
	int *pv[6];

	pv[0] = p1; pv[1] = p2; pv[2] = p3;
	pv[3] = p4; pv[4] = p5; pv[5] = p6;
	_strbuf._flag = _IOREAD|_IOSTRG;
	_strbuf._ptr = _strbuf._base = str;
	_strbuf._cnt = 0;
	while (*str++)
		_strbuf._cnt++;
	return(_doscan(&_strbuf, fmt, pv));
}
