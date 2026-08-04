/*
 * bl - brucelisp: print.c -- the printer
 */

#include <stdio.h>
#include <stdlib.h>
#include "bl.h"

pnum(f, n)
	FILE *f;
	long n;
{
	if(n < 0){
		putc('-', f);
		n = -n;
	}
	if(n > 9)
		pnum(f, n/10);
	putc('0' + n%10, f);
}

numstr(b, n)
	char *b;
	long n;
{
	char t[24];
	int i, j;

	i = 0;
	j = 0;
	if(n < 0){
		b[j++] = '-';
		n = -n;
	}
	if(n == 0)
		t[i++] = '0';
	while(n > 0){
		t[i++] = '0' + n%10;
		n = n/10;
	}
	while(i > 0)
		b[j++] = t[--i];
	b[j] = 0;
}

/* -------------------------------------------------------------- printer */

FILE *op;

needbar(s)
	char *s;
{
	char *p, *e;

	if(*s == 0)
		return 1;
	for(p = s; *p; p++)
		if(term(*p) || *p=='|' || *p=='\\')
			return 1;
	if(*s == '.' && s[1] == 0)
		return 1;
	strtol(s, &e, 10);
	return *e == 0;
}

pratom(o, q)
	O *o;
	int q;
{
	char *p;

	switch(o->t){
	case FIX:
		pnum(op, o->u.i);
		return;
	case STR:
		if(!q){
			fputs(o->u.str, op);
			return;
		}
		putc('"', op);
		for(p = o->u.str; *p; p++)
			switch(*p){
			case '\n': fputs("\\n", op); break;
			case '\t': fputs("\\t", op); break;
			case '"':  fputs("\\\"", op); break;
			default:   putc(*p, op);
			}
		putc('"', op);
		return;
	case SYM:
		if(q && needbar(NM(o))){
			putc('|', op);
			for(p = NM(o); *p; p++){
				if(*p == '|' || *p == '\\')
					putc('\\', op);
				putc(*p, op);
			}
			putc('|', op);
		} else
			fputs(NM(o), op);
		return;
	default:
		fputs("#binary", op);
	}
}

pr(o, q)
	O *o;
	int q;
{
	if(o == 0){
		fputs("#unbound", op);
		return;
	}
	if(o->t != CONS){
		pratom(o, q);
		return;
	}
	putc('(', op);
	for(;;){
		pr(A(o), q);
		o = D(o);
		if(o == nilo)
			break;
		if(o->t != CONS){
			fputs(" . ", op);
			pr(o, q);
			break;
		}
		putc(' ', op);
	}
	putc(')', op);
}
