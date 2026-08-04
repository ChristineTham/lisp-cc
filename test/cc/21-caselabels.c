/* EXPECT 0 -- chained case labels share one statement */
classify(c) int c;
{
	switch (c) {
	case 0: case 1: case 2:
		return 10;
	case 3:
	case 4:
		return 20;
	case 5: default: case 6:
		return 30;
	}
}
main()
{
	if (classify(0) != 10) return 1;
	if (classify(1) != 10) return 2;
	if (classify(2) != 10) return 3;
	if (classify(3) != 20) return 4;
	if (classify(4) != 20) return 5;
	if (classify(5) != 30) return 6;
	if (classify(6) != 30) return 7;
	if (classify(99) != 30) return 8;
	return 0;
}
