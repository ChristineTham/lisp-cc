/* EXPECT 0 -- initialised file-scope data */
int  n = 42;
int  neg = -7;
int  arr[5] = { 1, 2, 3 };
char msg[8] = "hi";
char *p = "world";
int  (*fp)() = getn;
getn() { return 99; }
main()
{
	if (n != 42) return 1;
	if (neg != -7) return 2;
	if (arr[0] != 1 || arr[2] != 3 || arr[4] != 0) return 3;
	if (msg[0] != 104 || msg[1] != 105 || msg[2] != 0) return 4;
	if (p[0] != 119) return 5;
	if (fp() != 99) return 6;
	return 0;
}
