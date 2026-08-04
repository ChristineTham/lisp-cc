/* EXPECT 0 -- real unsigned semantics: division, shift, comparison */
unsigned ug = 0;
main()
{
	unsigned u; int i; unsigned big;

	/* unsigned wraparound and comparison */
	u = 0;
	u = u - 1;			/* all ones */
	if (u < 1) return 1;		/* unsigned: huge, not -1 */
	if (!(u > 1000000)) return 2;

	/* unsigned right shift brings zeros in */
	big = 1;
	big = big << 63;
	if (big >> 60 != 8) return 3;	/* lsr, not asr */
	i = 1;
	i = i << 63;
	if (i >> 60 != -8) return 4;	/* asr on signed */

	/* unsigned division of a huge value */
	u = 0;
	u = u - 2;			/* 2^64 - 2 */
	if (u / 2 != 9223372036854775807) return 5;
	if (u % 3 == u) return 6;

	/* mixed signed/unsigned comparison goes unsigned, the K&R rule */
	i = -1;
	u = 1;
	if (i < u) return 7;		/* -1 becomes huge */

	/* compound assignment on unsigned slots */
	u = 0; u -= 1; u /= 2;
	if (u != 9223372036854775807) return 8;
	u = 64; u >>= 3;
	if (u != 8) return 9;

	/* unsigned to double goes through ucvtf */
	u = 0; u = u - 1;
	if ((u + 0.0) < 1e18) return 10;

	if (sizeof(unsigned) != 8) return 11;
	return 0;
}
