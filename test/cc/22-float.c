/* EXPECT 0 -- K&R floating point: all arithmetic in double */
#include <math.h>
double gd = 2.5;
float  gf = 1.5;
double garr[3] = { 1.0, 2.0, 3.5 };
struct pt { double x; float y; int tag; };
struct pt origin = { 3.0, 4.0, 7 };

double dsum(a, b) double a; double b; { return a + b; }
double dmix(a, n, b) double a; int n; double b; { return a + n * b; }
int    near(a, b) double a; double b;
{
	double d;
	d = a - b;
	if (d < 0.0) d = -d;
	return d < 1e-9;
}

main()
{
	double d; float f; int i;

	/* literal arithmetic and precedence */
	if (!near(1.5 + 2.25, 3.75)) return 1;
	if (!near(2.0 * 3.5 - 1.0, 6.0)) return 2;
	if (!near(7.0 / 2.0, 3.5)) return 3;

	/* mixed int/double: int converts, result is double */
	i = 3;
	if (!near(i + 0.5, 3.5)) return 4;
	if (!near(i / 2.0, 1.5)) return 5;

	/* conversions: truncation toward zero, both signs */
	d = 3.9;
	if ((int) d != 3) return 6;
	d = -3.9;
	if ((int) d != -3) return 7;
	if (!near((double) 7, 7.0)) return 8;

	/* float storage narrows; value comes back as double */
	f = 0.1;
	if (near(f, 0.1)) return 9;		/* 0.1f != 0.1 exactly */
	if (!near((double) (float) 0.5, 0.5)) return 10;	/* exact in float */

	/* globals, arrays, struct members, initialised data */
	if (!near(gd, 2.5)) return 11;
	if (!near(gf, 1.5)) return 12;
	if (!near(garr[0] + garr[1] + garr[2], 6.5)) return 13;
	if (!near(origin.x, 3.0)) return 14;
	if (!near(origin.y, 4.0)) return 15;
	if (origin.tag != 7) return 16;

	/* calls: double args and returns, mixed classes */
	if (!near(dsum(1.25, 2.25), 3.5)) return 17;
	if (!near(dmix(1.0, 3, 0.5), 2.5)) return 18;

	/* compound assignment and increment */
	d = 10.0;
	d += 2.5;  if (!near(d, 12.5)) return 19;
	d -= 0.5;  if (!near(d, 12.0)) return 20;
	d *= 2.0;  if (!near(d, 24.0)) return 21;
	d /= 3.0;  if (!near(d, 8.0)) return 22;
	d++;       if (!near(d, 9.0)) return 23;
	--d;       if (!near(d, 8.0)) return 24;
	f = 1.5;
	f += 1.0;  if (!near(f, 2.5)) return 25;

	/* comparisons drive branches; double condition truthiness */
	d = 0.0;
	if (d) return 26;
	d = 0.0000001;
	if (!d) return 27;
	if (1.5 > 2.5) return 28;
	if (2.5 <= 1.5) return 29;

	/* ternary with floating arms; unary minus */
	d = i > 0 ? 1.5 : -1.5;
	if (!near(d, 1.5)) return 30;
	if (!near(-d, -1.5)) return 31;

	/* libm through the ordinary call path */
	if (!near(sqrt(16.0), 4.0)) return 32;
	if (!near(pow(2.0, 10.0), 1024.0)) return 33;

	/* float in condition, mixed compare */
	f = 2.5;
	if (f < 2) return 34;
	if (!(f > i - 1)) return 35;

	return 0;
}
