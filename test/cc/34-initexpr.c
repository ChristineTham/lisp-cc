/* EXPECT 0 -- initialiser constant expressions and address constants,
 * pointer arithmetic surviving a cast: everything v7 malloc and stdio
 * demanded of the compiler */
#define A 01
#define B 02
#define HI (1<<4)

char buf[4];
struct iob { char *p; int n; char f; } tab[3] = { {buf, 1, A|B}, {0, HI} };
struct iob *last = { &tab[3] };
char ct[] = { A, A|B, 0100 };
char msg[] = "ok";
short sh[8] = { 1, 2 };

main()
{
	register union u { union u *ptr; int x; } *q;
	union u arena[8];

	if (tab[0].p != buf || tab[0].f != 3) return 1;
	if (tab[1].n != HI || tab[2].n != 0) return 2;
	if (last - tab != 3) return 3;
	if (sizeof ct != 3 || ct[1] != 3 || ct[2] != 0100) return 4;
	if (sizeof msg != 3 || msg[0] != 'o') return 5;
	if (sh[1] != 2 || sh[7] != 0) return 6;

	q = (union u *)((int)(arena+5) | 1);
	if ((union u *)((int)q & ~1) != &arena[5]) return 7;

	switch (HI|B) {
	case HI|B:
		return 0;
	case HI|A:
		return 8;
	}
	return 9;
}
