/* Assembly version of echo.c */
/* christie */

/* Define data segment */
	.data	1
space:	.byte	0x20,0			/* " " */
newl:	.byte	0xa,0			/* "\n" */

/* define text segment */
	.text
	.align	2

/* define main(argc, argv) int argc; char *argv[]; */
	.globl	_main
_main:
	.word	0xc00
	movl	4(ap),r10		/* r10 = argc; */
	cmpl	r10,$1
	jeql	finish			/* if (argc == 0) don't bother */
	movl	8(ap),r11		/* r11 = argv; */
	jbr	loop1			/* go to loop */

loop:
	pushl	$space			/* printf(" "); */
	calls	$1,_printf

loop1:
	addl2	$4,r11			/* increment argv by sizeof(char *) */
	pushl	(r11)			/* printf(*argv); */
	calls	$1,_printf
	sobgtr	r10, loop		/* if (--argc) goto loop; */

finish:
	pushl	$newl			/* printf("\n"); */
	calls	$1,_printf
	clrl	r0			/* return 0; */
	ret
