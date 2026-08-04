/*
 * sbrk -- the floor under malloc.
 *
 * On the PDP-11 this was a system call that moved the program
 * break.  Here the break moves through a static arena instead,
 * and malloc above this line is the 1979 code unchanged.  The
 * arena is 256 megabytes -- absurd by v7 lights, but the biggest
 * customer is a Lisp interpreter that never frees a cons, hosting
 * a compiler over files a pdp-11 could not hold either.  Untouched
 * pages cost nothing.  Failure returns -1 exactly as brk(2) did.
 */
#define	NARENA	(256*1024*1024/sizeof(long))

static long arena[NARENA];
static char *brkp;

char *
sbrk(n)
register n;
{
	register char *p;

	if (brkp == 0)
		brkp = (char *)arena;
	if (n < 0 || brkp + n > (char *)&arena[NARENA])
		return((char *)-1);
	p = brkp;
	brkp += n;
	return(p);
}

/* brk(2)'s other face: set the break outright.  sort feels for the
 * top of memory this way, lowering its request until brk says yes. */
brk(p)
register char *p;
{
	if (brkp == 0)
		brkp = (char *)arena;
	if (p < (char *)arena || p > (char *)&arena[NARENA])
		return(-1);
	brkp = p;
	return(0);
}
