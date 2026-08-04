/*
 * bl - brucelisp: print.c -- the printer
 */

#include <stdio.h>
#include "bl.h"

/* -------------------------------------------------------------- printer */

FILE *op;

needbar(s)
	char *s;
{
	char *e;

	if(*s == 0)
		return 1;
	for(e = s; *e; e++)
		if(term(*e) || *e=='|' || *e=='\\')
			return 1;
	if(*s == '.' && s[1] == 0)
		return 1;
	/* a sign and digits and nothing else would read back as a number */
	e = s;
	if(*e == '-' || *e == '+')
		e++;
	if(*e == 0)
		return 0;
	for( ; *e; e++)
		if(*e < '0' || *e > '9')
			return 0;
	return 1;
}

pratom(o, q)
	O *o;
	int q;
{
	char *p;

	switch(o->t){
	case FIX:
		fprintf(op, "%ld", o->u.i);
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
