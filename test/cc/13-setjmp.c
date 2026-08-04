/* EXPECT 0 -- setjmp/longjmp in the restricted ANSI forms */
#include <setjmp.h>
int env[JBLEN];
int trace;

deep(n) int n;
{
	trace = trace + 1;
	if (n == 0)
		longjmp(env, 7);
	deep(n - 1);
	trace = 1000000;	/* must never run */
}

main()
{
	int r; int count;
	count = 0;
	r = 0;
	if (setjmp(env)) {
		/* second return: longjmp value in hand */
		count = count + 1;
		if (count > 1) return 1;	/* looped? */
		if (trace != 6) return 2;	/* five frames + first call */
		return 0;
	}
	trace = 0;
	deep(5);
	return 3;				/* fell through longjmp */
}
