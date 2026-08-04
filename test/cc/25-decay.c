/* EXPECT 0 -- decay everywhere, sizeof forms, block extern, multidim */
#include <string.h>
struct box { int j[4]; char name[8]; };
struct box b;
int grid[2][3];
int take(p) int *p; { return p[1]; }
int slen(s) char *s; { extern long strlen(); return strlen(s); }
main()
{
	struct box *pb; int i;

	/* member arrays decay as call arguments and operands */
	b.j[0] = 10; b.j[1] = 20; b.j[2] = 30;
	if (take(b.j) != 20) return 1;
	pb = &b;
	if (take(pb->j) != 20) return 2;
	if (*(b.j + 2) != 30) return 3;
	strcpy(b.name, "hello");
	if (slen(b.name) != 5) return 4;

	/* sizeof: declared array type vs decayed expression */
	if (sizeof b.name != 8) return 5;
	if (sizeof(b.j) != 32) return 6;
	if (sizeof(struct box) != 40) return 7;
	if (sizeof(b.j[0] + 1) != 8) return 8;
	if (sizeof(1.5) != 8) return 9;
	if (sizeof "abc" != 8) return 10;	/* decayed: a pointer */

	/* multidimensional arrays */
	for (i = 0; i < 6; i++)
		grid[i / 3][i % 3] = i * i;
	if (grid[1][2] != 25) return 11;
	if (grid[0][2] != 4) return 12;
	if (sizeof grid != 48) return 13;
	if (sizeof grid[0] != 24) return 14;
	return 0;
}
