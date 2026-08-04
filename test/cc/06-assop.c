/* EXPECT 0 -- compound assignment and increment/decrement */
int arr[4];
main()
{
	int a; char c; int *p;
	a = 10;
	a += 5;  if (a != 15) return 1;
	a -= 3;  if (a != 12) return 2;
	a *= 2;  if (a != 24) return 3;
	a /= 4;  if (a != 6)  return 4;
	a %= 4;  if (a != 2)  return 5;
	a <<= 3; if (a != 16) return 6;
	a >>= 2; if (a != 4)  return 7;
	a &= 6;  if (a != 4)  return 8;
	a |= 1;  if (a != 5)  return 9;
	a ^= 3;  if (a != 6)  return 10;
	a = 5;
	if (a++ != 5) return 11;
	if (a != 6) return 12;
	if (++a != 7) return 13;
	if (a-- != 7) return 14;
	if (--a != 5) return 15;
	c = 'a';
	c += 1;
	if (c != 98) return 16;
	arr[0] = 1; arr[1] = 2; arr[2] = 3; arr[3] = 4;
	p = arr;
	p++;
	if (*p != 2) return 17;
	p += 2;
	if (*p != 4) return 18;
	return 0;
}
