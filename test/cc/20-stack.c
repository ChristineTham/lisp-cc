/* EXPECT 0 -- evaluation stack discipline: deep expressions, 8 args */
f8(a,b,c,d,e,f,g,h) int a;int b;int c;int d;int e;int f;int g;int h;
{
	return a + 2*b + 3*c + 4*d + 5*e + 6*f + 7*g + 8*h;
}
main()
{
	int r;
	r = ((1+2)*(3+4) + (5+6)*(7+8)) * ((9+10)*(11+12) - (13+14)*(15+16));
	if (r != 186 * (437 - 837)) return 1;
	if (f8(1,2,3,4,5,6,7,8) != 1+4+9+16+25+36+49+64) return 2;
	/* calls as arguments to calls */
	if (f8(f8(1,0,0,0,0,0,0,0), 1, 0,0,0,0,0,0) != 3) return 3;
	return 0;
}
