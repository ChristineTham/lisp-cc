#include	<stdio.h>

/*
 * On the PDP-11 this read: printf(fmt, args) { _doprnt(fmt, &args,
 * stdout); } -- the arguments lay in order on the stack behind fmt.
 * Here they arrive in two register files, integers in x1.. and
 * floating values in d0.., so naming seven of each is what makes
 * them addressable.  _doprnt draws from the two streams as the
 * format asks.  Past seven of a kind the caller has moved to the
 * stack, where this function cannot see; no v7 program prints
 * fifteen values in one call.  See libv7/README.
 */
printf(fmt, i1, i2, i3, i4, i5, i6, i7, d1, d2, d3, d4, d5, d6, d7)
char *fmt;
long i1, i2, i3, i4, i5, i6, i7;
double d1, d2, d3, d4, d5, d6, d7;
{
	long iv[7];
	double dv[7];

	iv[0] = i1; iv[1] = i2; iv[2] = i3; iv[3] = i4;
	iv[4] = i5; iv[5] = i6; iv[6] = i7;
	dv[0] = d1; dv[1] = d2; dv[2] = d3; dv[3] = d4;
	dv[4] = d5; dv[5] = d6; dv[6] = d7;
	_doprnt(fmt, iv, dv, stdout);
	return(ferror(stdout)? EOF: 0);
}
