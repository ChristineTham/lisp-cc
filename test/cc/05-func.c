/* EXPECT 0 -- calls, recursion, arguments, struct and union layout */
struct pt { char tag; int x; int y; };
union u { int i; char c; };
enum col { RED, GREEN = 5, BLUE };

struct pt origin;

add3(a, b, c) int a; int b; int c; { return a + b + c; }
fact(n) int n; { if (n < 2) return 1; return n * fact(n - 1); }
fib(n) int n; { if (n < 2) return n; return fib(n-1) + fib(n-2); }
eight(a,b,c,d,e,f,g,h) int a;int b;int c;int d;int e;int f;int g;int h;
{ return a+b+c+d+e+f+g+h; }
getx(p) struct pt *p; { return p->x; }

main()
{
	struct pt *p;
	if (add3(1, 2, 3) != 6) return 1;
	if (fact(6) != 720) return 2;
	if (fib(10) != 55) return 3;
	if (eight(1,2,3,4,5,6,7,8) != 36) return 4;
	if (sizeof(struct pt) != 24) return 5;
	if (sizeof(union u) != 8) return 6;
	if (RED != 0) return 7;
	if (GREEN != 5) return 8;
	if (BLUE != 6) return 9;
	origin.x = 3;
	origin.y = 4;
	p = &origin;
	if (p->x != 3) return 10;
	if (getx(p) != 3) return 11;
	p->y = 9;
	if (origin.y != 9) return 12;
	return 0;
}
