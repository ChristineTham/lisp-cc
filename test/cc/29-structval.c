/* EXPECT 0 -- V7 struct arguments and struct-valued functions */
struct pt { long x; long y; char tag; };

struct pt mk(a, b) long a; long b;
{
	struct pt p;
	p.x = a;
	p.y = b;
	p.tag = 'm';
	return p;
}

long norm2(p) struct pt p;
{
	p.x = p.x * p.x;	/* mutation must stay local */
	p.y = p.y * p.y;
	return p.x + p.y;
}

struct pt bump(p) struct pt p;
{
	p.x = p.x + 1;
	p.y = p.y + 1;
	return p;
}

main()
{
	struct pt a; struct pt b;

	a = mk(3, 4);
	if (a.x != 3 || a.y != 4 || a.tag != 'm') return 1;

	if (norm2(a) != 25) return 2;
	if (a.x != 3) return 3;		/* by value: caller untouched */

	b = bump(a);
	if (b.x != 4 || b.y != 5) return 4;
	if (a.x != 3 || a.y != 4) return 5;

	/* call in expression position: member of a returned struct */
	if (mk(7, 9).y != 9) return 6;

	/* nested calls through struct values */
	b = bump(bump(mk(0, 0)));
	if (b.x != 2 || b.y != 2) return 7;

	return 0;
}
