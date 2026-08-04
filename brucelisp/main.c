/*
 * bl - brucelisp: main.c -- top level
 */

#include <stdio.h>
#include <stdlib.h>
#include <setjmp.h>
#include "bl.h"

int topjb[JBLEN];		/* the top level errset buffer */

main(argc, argv)
	int argc;
	char **argv;
{
	O *o;
	int i;

	op = stdout;
	ip = stdin;
	init();
	for(i = 1; i < argc; i++)
		if(loadf(argv[i]) == nilo){
			fputs("bl: cannot load ", stderr);
			fputs(argv[i], stderr);
			putc('\n', stderr);
		}
	ip = stdin;
	pback = -2;
	for(;;){
		ejmp = topjb;
		if(setjmp(topjb)){
			catchsp = 0;
			diag(errbuf);
		}
		for(;;){
			o = rd();
			if(o == eofo)
				exit(0);	/* not return: v7 stdio flushes in exit */
			ev(o);
		}
	}
}
