/*
 * sbrk -- the floor under malloc.
 *
 * On the PDP-11 this was a system call that moved the program
 * break.  Here the break moves through a static arena instead;
 * eight megabytes is more memory than the machine v7 shipped on
 * could address, and malloc above this line is the 1979 code
 * unchanged.  Failure returns -1 exactly as brk(2) did.
 */
#define	NARENA	(8*1024*1024/sizeof(long))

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
