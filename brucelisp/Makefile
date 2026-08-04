# bl - brucelisp
#
# K&R C.  The dialect must be pinned: C23 removed these function
# definitions outright.  ../include holds the only headers used --
# system headers are ANSI and no K&R compiler reads them.

CFLAGS=	-std=gnu89 -O -fwrapv -fno-builtin -nostdinc -I../include \
	-Wno-deprecated-non-prototype -Wno-return-type \
	-Wno-incompatible-library-redeclaration

OBJS=	main.o eval.o read.o print.o alloc.o atom.o sym.o list.o \
	arith.o io.o form.o error.o init.o

bl:	$(OBJS)
	$(CC) $(CFLAGS) -o bl $(OBJS)

$(OBJS): bl.h

clean:
	rm -f *.o bl
