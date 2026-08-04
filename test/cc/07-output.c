/* EXPECT 0 -- calling out to libc, and stdout */
/* OUTPUT hello world */
extern int putchar();
extern int puts();
puts_(s) char *s; { while (*s) { putchar(*s); s++; } }
main()
{
	puts_("hello world");
	putchar(10);
	return 0;
}
