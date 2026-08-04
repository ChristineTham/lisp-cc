/*
 * _doprnt -- the guts of the printf family.
 *
 * On the PDP-11 this was doprnt.s: assembly that walked the caller's
 * argument words where they lay on the stack.  On this machine the
 * integer and floating arguments travel in two separate register
 * files, so the printf entries (printf.c, fprintf.c, sprintf.c)
 * gather each file into an array and _doprnt draws from the two
 * streams as the format directs: %d %u %o %x %c %s and * widths from
 * the integer stream, %e %f %g from the floating stream.
 *
 * Conversions, flags and field widths follow the v7 manual page:
 * d o x u c s e f g, capitals D O U as their long forms (one and the
 * same here), l passed over, -, 0, field width, .precision, *.
 * Padding goes through _strout like it always did.
 */
#include	<stdio.h>

char	*ecvt();
char	*fcvt();

static char _digits[] = "0123456789abcdef";

_doprnt(fmt, ip, dp, iop)
register char *fmt;
long *ip;
double *dp;
FILE *iop;
{
	register c;
	register char *s;
	int ljust, fill, width, prec, n;
	char buf[128];

	while (c = *fmt++) {
		if (c != '%') {
			putc(c, iop);
			continue;
		}
		ljust = 0;
		fill = ' ';
		width = 0;
		prec = -1;
		if (*fmt == '-') {
			ljust++;
			fmt++;
		}
		if (*fmt == '0') {
			fill = '0';
			fmt++;
		}
		if (*fmt == '*') {
			width = *ip++;
			fmt++;
		} else
			while (*fmt >= '0' && *fmt <= '9')
				width = width*10 + *fmt++ - '0';
		if (*fmt == '.') {
			fmt++;
			prec = 0;
			if (*fmt == '*') {
				prec = *ip++;
				fmt++;
			} else
				while (*fmt >= '0' && *fmt <= '9')
					prec = prec*10 + *fmt++ - '0';
		}
		if (*fmt == 'l')
			fmt++;
		c = *fmt++;
		switch (c) {

		case 'd':
		case 'D':
			n = _prdec(*ip++, buf);
			goto num;

		case 'u':
		case 'U':
			n = _prunum(*ip++, 10, buf);
			goto num;

		case 'o':
		case 'O':
			n = _prunum(*ip++, 8, buf);
			goto num;

		case 'x':
		case 'X':
			n = _prunum(*ip++, 16, buf);
			goto num;

		case 'e':
			n = _pre(*dp++, prec<0? 6: prec, buf);
			goto str;

		case 'f':
			n = _prf(*dp++, prec<0? 6: prec, buf);
			goto str;

		case 'g':
			n = _prg(*dp++, prec<=0? 6: prec, buf);
			goto str;

		case 'c':
			buf[0] = *ip++;
			n = 1;
			goto str;

		case 's':
			s = (char *)*ip++;
			if (s == 0)
				s = "(null)";
			n = 0;
			while (s[n])
				n++;
			if (prec >= 0 && n > prec)
				n = prec;
			_strout(s, n, n<width? (ljust? width-n: n-width): 0,
				iop, ' ');
			continue;

		case '\0':
			return(0);

		default:
			putc(c, iop);
			continue;
		}
	num:
		/* no zero fill on the left of a left-adjusted number */
	str:
		_strout(buf, n, n<width? (ljust? width-n: n-width): 0,
			iop, ljust? ' ': fill);
	}
	return(0);
}

/* signed decimal into buf; returns the length */
static
_prdec(l, buf)
long l;
char *buf;
{
	register char *p;
	register n;

	p = buf;
	if (l < 0) {
		*p++ = '-';
		l = -l;
	}
	n = _prunum(l, 10, p);
	return(n + (p-buf));
}

/* unsigned conversion in the given base; returns the length */
static
_prunum(l, base, buf)
unsigned l;
char *buf;
{
	char t[72];
	register char *p, *q;

	p = t;
	do {
		*p++ = _digits[l % base];
		l /= base;
	} while (l);
	q = buf;
	while (p > t)
		*q++ = *--p;
	return(q - buf);
}

/* %f via fcvt, the way the v7 floating printer used the cvt pair */
static
_prf(v, prec, buf)
double v;
char *buf;
{
	register char *p, *q;
	int decpt, sign, i;

	q = buf;
	p = fcvt(v, prec, &decpt, &sign);
	if (sign)
		*q++ = '-';
	if (decpt <= 0)
		*q++ = '0';
	for (i = 0; i < decpt; i++)
		*q++ = *p ? *p++ : '0';
	if (prec > 0) {
		*q++ = '.';
		while (decpt < 0 && prec > 0) {
			*q++ = '0';
			decpt++;
			prec--;
		}
		for (i = 0; i < prec; i++)
			*q++ = *p ? *p++ : '0';
	}
	*q = '\0';
	return(q - buf);
}

/* %e via ecvt: d.ddddde+xx */
static
_pre(v, prec, buf)
double v;
char *buf;
{
	register char *p, *q;
	int decpt, sign, i, e;

	q = buf;
	p = ecvt(v, prec+1, &decpt, &sign);
	if (sign)
		*q++ = '-';
	*q++ = *p ? *p++ : '0';
	if (prec > 0)
		*q++ = '.';
	for (i = 0; i < prec; i++)
		*q++ = *p ? *p++ : '0';
	*q++ = 'e';
	e = decpt - 1;
	if (v == 0)
		e = 0;
	if (e < 0) {
		*q++ = '-';
		e = -e;
	} else
		*q++ = '+';
	if (e >= 100) {
		*q++ = e/100 + '0';
		e %= 100;
	}
	*q++ = e/10 + '0';
	*q++ = e%10 + '0';
	*q = '\0';
	return(q - buf);
}

/* %g: f unless the exponent falls outside [-4, prec), then e;
 * trailing zeros trimmed, as gcvt did */
static
_prg(v, prec, buf)
double v;
char *buf;
{
	register n;
	register char *p, *q;
	char *e;
	int decpt, sign;

	ecvt(v, prec, &decpt, &sign);
	if (v != 0 && (decpt-1 < -4 || decpt-1 >= prec))
		n = _pre(v, prec-1, buf);
	else
		n = _prf(v, decpt > 0 ? prec-decpt : prec, buf);
	/* trim the zero tail of the fraction, and only of the
	 * fraction: in an e-form the exponent sits beyond it and
	 * slides down over what was trimmed */
	p = buf;
	while (*p && *p != '.')
		p++;
	if (*p) {
		e = p;
		while (*e && *e != 'e')
			e++;
		q = e;
		while (q[-1] == '0' && q > p+2)
			q--;
		if (q[-1] == '.' || q[-2] == '.' && q[-1] == '0')
			q -= (q[-1] == '.') ? 1 : 2;
		while (*q++ = *e++)
			;
		n = q - 1 - buf;
	}
	return(n);
}
