/* EXPECT 0 -- twelve arguments: four ride the stack */
sum12(a,b,c,d,e,f,g,h,i,j,k,l)
int a;int b;int c;int d;int e;int f;int g;int h;int i;int j;int k;int l;
{
	return a + b*2 + c*3 + d*4 + e*5 + f*6 + g*7 + h*8
	     + i*9 + j*10 + k*11 + l*12;
}
main()
{
	int r;
	r = sum12(1,2,3,4,5,6,7,8,9,10,11,12);
	/* sum of n*n for 1..12 = 650 */
	if (r != 650) return 1;
	if (sum12(12,11,10,9,8,7,6,5,4,3,2,1) != 364) return 2;
	return 0;
}
