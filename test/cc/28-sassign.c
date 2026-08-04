/* EXPECT 0 -- V7 structure assignment: block copy, exact tail */
struct pt { double x; int tag; char name[5]; };
struct pt a;
struct pt b;
main()
{
	struct pt c;
	a.x = 2.5;
	a.tag = 7;
	a.name[0] = 'h'; a.name[4] = 'z';
	b = a;
	if (b.tag != 7) return 1;
	if (b.x != 2.5) return 2;
	if (b.name[0] != 'h' || b.name[4] != 'z') return 3;
	c = b;
	c.tag = 9;
	if (a.tag != 7 || b.tag != 7) return 4;	/* copies, not aliases */
	if (c.name[4] != 'z') return 5;
	b = c;
	if (b.tag != 9) return 6;
	return 0;
}
