/* EXPECT 0 -- integer arithmetic and precedence */
main()
{
	int a; int b;
	a = 17; b = 5;
	if (a + b != 22) return 1;
	if (a - b != 12) return 2;
	if (a * b != 85) return 3;
	if (a / b != 3)  return 4;
	if (a % b != 2)  return 5;
	if (2 + 3 * 4 != 14) return 6;
	if ((2 + 3) * 4 != 20) return 7;
	if (-a + 20 != 3) return 8;
	if ((a & b) != 1) return 9;
	if ((a | b) != 21) return 10;
	if ((a ^ b) != 20) return 11;
	if ((b << 2) != 20) return 12;
	if ((a >> 2) != 4) return 13;
	if (~0 != -1) return 14;
	return 0;
}
