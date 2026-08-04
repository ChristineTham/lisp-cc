/* EXPECT 0 -- wide immediates, negative division, shifts */
long big = 4611686018427387904;	/* 1 << 62 */
main()
{
	long x; long y;
	x = 65536;
	if (x >> 16 != 1) return 1;
	x = 1;
	x = x << 40;
	if (x != 1099511627776) return 2;
	if (big >> 62 != 1) return 3;
	x = -7; y = 2;
	if (x / y != -3) return 4;	/* C truncates toward zero */
	if (x % y != -1) return 5;
	x = 305419896;			/* 0x12345678 */
	if ((x & 255) != 120) return 6;
	if (((x >> 24) & 255) != 18) return 7;
	return 0;
}
