/* EXPECT 0 -- if/else, while, do, for, break, continue, switch */
main()
{
	int i; int s;
	s = 0;
	for (i = 0; i < 10; i++) {
		if (i == 3) continue;
		if (i == 7) break;
		s = s + i;
	}
	if (s != 0+1+2+4+5+6) return 1;
	i = 5; s = 0;
	while (i) { s = s + i; i--; }
	if (s != 15) return 2;
	i = 0; s = 0;
	do { s = s + 1; i++; } while (i < 4);
	if (s != 4) return 3;
	s = 0;
	switch (2) {
	case 1: s = 10; break;
	case 2: s = 20; break;
	case 3: s = 30; break;
	default: s = 99;
	}
	if (s != 20) return 4;
	switch (77) {
	case 1: s = 1; break;
	default: s = 42;
	}
	if (s != 42) return 5;
	if (1 && 0) return 6;
	if (0 || 0) return 7;
	if (!(1 && 1)) return 8;
	return 0;
}
