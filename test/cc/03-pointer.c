/* EXPECT 0 -- pointers, address-of, dereference, pointer arithmetic */
int g;
int arr[6];
main()
{
	int *p; int i; int **q;
	g = 11;
	p = &g;
	if (*p != 11) return 1;
	*p = 22;
	if (g != 22) return 2;
	q = &p;
	if (**q != 22) return 3;
	for (i = 0; i < 6; i++) arr[i] = i * 10;
	p = arr;
	if (*p != 0) return 4;
	if (*(p + 3) != 30) return 5;
	p = p + 5;
	if (*p != 50) return 6;
	p = p - 2;
	if (*p != 30) return 7;
	if (arr[4] != 40) return 8;
	return 0;
}
