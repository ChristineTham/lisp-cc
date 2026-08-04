# libv7 -- the Unix v7 C library, compiled by the 1987 compiler.
#
# Every .c goes through ../bin/cc, which is to say through the Lisp
# compiler; the host toolchain supplies only the assembler, ar, and
# the dozen fd-level calls listed in the README.

CC	= ../bin/cc
CFLAGS	= -c -lv7

STDIO	= stdio/clrerr.o stdio/data.o stdio/doprnt.o stdio/doscan.o \
	  stdio/endopen.o stdio/fdopen.o stdio/fgetc.o stdio/fgets.o \
	  stdio/filbuf.o stdio/findiop.o stdio/flsbuf.o stdio/fopen.o \
	  stdio/fprintf.o stdio/fputc.o stdio/fputs.o stdio/freopen.o \
	  stdio/fseek.o stdio/ftell.o stdio/gcvt.o stdio/getchar.o \
	  stdio/gets.o stdio/getw.o stdio/printf.o stdio/putchar.o \
	  stdio/puts.o stdio/putw.o stdio/rdwr.o stdio/rew.o \
	  stdio/scanf.o stdio/setbuf.o stdio/sprintf.o stdio/strout.o \
	  stdio/ungetc.o

GEN	= gen/abs.o gen/atof.o gen/atoi.o gen/atol.o gen/calloc.o \
	  gen/ctype_.o gen/ecvt.o gen/exit.o gen/getenv.o gen/index.o \
	  gen/malloc.o gen/mktemp.o gen/qsort.o gen/rand.o gen/rindex.o \
	  gen/sbrk.o gen/strcat.o gen/strcmp.o gen/strcpy.o gen/strlen.o \
	  gen/strncat.o gen/strncmp.o gen/strncpy.o gen/swab.o

libv7.a: $(STDIO) $(GEN)
	ar rc libv7.a $(STDIO) $(GEN)
	ranlib libv7.a

$(STDIO) $(GEN): include/stdio.h include/ctype.h

.c.o:
	$(CC) $(CFLAGS) -o $@ $<

clean:
	rm -f $(STDIO) $(GEN) libv7.a
