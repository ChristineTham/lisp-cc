/*
 * bl - brucelisp: read.c -- the reader, backquote included
 */

#include <stdio.h>
#include <stdlib.h>
#include "bl.h"

/* --------------------------------------------------------------- reader */

FILE *ip;

int pback = -2;

rdc()
{
	int c;

	if(pback != -2){
		c = pback;
		pback = -2;
		return c;
	}
	return getc(ip);
}

unrdc(c)
	int c;
{
	pback = c;
}

term(c)
	int c;
{
	return c=='(' || c==')' || c=='\'' || c=='"' || c==';'
	    || c==' ' || c=='\t' || c=='\n' || c=='\r' || c=='\f' || c==EOF;
}

skip()
{
	int c;

	for(;;){
		c = rdc();
		if(c == ';'){
			while((c = rdc()) != EOF && c != '\n')
				;
			continue;
		}
		if(c==' '||c=='\t'||c=='\n'||c=='\r'||c=='\f')
			continue;
		return c;
	}
}

O *
rdlist()
{
	O *hd, *tl, *o;
	int c;

	hd = nilo;
	tl = 0;
	for(;;){
		c = skip();
		if(c == EOF)
			err("eof in list", (O *)0);
		if(c == ')')
			return hd;
		unrdc(c);
		o = rd();
		if(o == dot){
			if(tl == 0)
				err("bad dot", (O *)0);
			D(tl) = rd();
			if(skip() != ')')
				err("bad dot tail", (O *)0);
			return hd;
		}
		o = cons(o, nilo);
		if(tl)
			D(tl) = o;
		else
			hd = o;
		tl = o;
	}
}

/*
 * a token is a run of non-terminators.  |...| quotes anything, which is
 * how |+=| and |c:[sem| survive, and \ quotes one character.
 */
O *
rdtok(c)
	int c;
{
	char b[512];
	char *e;
	int n, bars;
	long v;

	n = 0;
	bars = 0;
	for(;;){
		/*
		 * inside bars a backslash quotes the next character, which
		 * is how fst.l writes |\|| for the symbol | and |\|\|| for
		 * the symbol ||.
		 */
		if(c == '|'){
			bars = 1;
			for(;;){
				if((c = rdc()) == EOF)
					err("eof in |symbol|", (O *)0);
				if(c == '|')
					break;
				if(c == '\\' && (c = rdc()) == EOF)
					err("eof in |symbol|", (O *)0);
				if(n < 500)
					b[n++] = c;
			}
			c = rdc();
			continue;
		}
		if(term(c))
			break;
		if(c == '\\'){
			bars = 1;
			if((c = rdc()) == EOF)
				break;
		}
		if(n < 500)
			b[n++] = c;
		c = rdc();
	}
	if(c != EOF)
		unrdc(c);
	b[n] = 0;
	if(n == 0)
		err("empty token", (O *)0);
	if(!bars){
		if(n == 1 && b[0] == '.')
			return dot;
		if(b[0]=='-' ? n>1 : (b[0]>='0' && b[0]<='9')){
			for(e = b + (b[0]=='-'); *e >= '0' && *e <= '9'; e++)
				;
			if(*e == 0)
				return fix(atol(b));
		}
	}
	return intern(b);
}

O *
rdstr()
{
	char b[4096];
	int c, n;

	n = 0;
	while((c = rdc()) != EOF && c != '"'){
		if(c == '\\'){
			c = rdc();
			switch(c){
			case 'n': c = '\n'; break;
			case 't': c = '\t'; break;
			case 'b': c = '\b'; break;
			case 'r': c = '\r'; break;
			case 'f': c = '\f'; break;
			}
		}
		if(n < 4090)
			b[n++] = c;
	}
	b[n] = 0;
	return mkstr(b);
}

O *
rd()
{
	int c;

	c = skip();
	if(c == EOF)
		return eofo;
	if(c == '(')
		return rdlist();
	if(c == ')')
		err("unbalanced )", (O *)0);
	if(c == '"')
		return rdstr();
	if(c == '\'')
		return cons(quot, cons(rd(), nilo));
	/*
	 * backquote, expanded at read time into cons/append calls, the
	 * classic maclisp way; , and ,@ are read as markers that bq()
	 * consumes.  (maclisp subset -- see brucelisp/README.md.)
	 */
	if(c == '`')
		return bq(rd());
	if(c == ','){
		c = rdc();
		if(c == '@')
			return cons(splo, cons(rd(), nilo));
		unrdc(c);
		return cons(unqo, cons(rd(), nilo));
	}
	return rdtok(c);
}

O *
bq(x)
	O *x;
{
	if(x == 0 || x->t != CONS){
		if(x == nilo || x->t == FIX || x->t == STR)
			return x;
		return list2(quot, x);
	}
	if(A(x) == unqo)
		return A(D(x));
	if(A(x) == splo)
		err(",@ outside a list", (O *)0);
	if(A(x)->t == CONS && A(A(x)) == splo)
		return list3(appendo, A(D(A(x))), bq(D(x)));
	return list3(conso, bq(A(x)), bq(D(x)));
}
