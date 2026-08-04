# lisp-cc -- Tiny C compiler front end (CSHons Compiler Techniques, 1987)
#
#   make          build the vendored Franz Lisp interpreter
#   make test     build, then run the test suite
#   make repl     build, then start an interactive session with the
#                 compiler front end loaded
#   make clean    remove build products
#
# The 1987 sources are Franz Lisp. They run here on PC-LISP, a Franz Lisp
# dialect vendored under interp/. See PORTING.md.

LISP     = interp/src/pc-lisp
TESTOUT  = test/.last-run

.PHONY: all interp test repl clean

all: interp

interp: $(LISP)

$(LISP):
	$(MAKE) -C interp/src

# PC-LISP always exits 0, so success is determined from the summary line
# the suite prints rather than from the exit status.
test: $(LISP)
	@printf '(load "test/run-tests.l")\n(exit)\n' | $(LISP) 2>&1 \
		| grep -vE '^--> *$$|loaded ---' > $(TESTOUT); \
	cat $(TESTOUT); \
	if grep -q 'FAILURES: 0' $(TESTOUT); then \
		echo "PASS"; \
	else \
		echo "*** TESTS FAILED ***"; exit 1; \
	fi

repl: $(LISP)
	@$(LISP) lib/boot.l

# PC-LISP's own "clean" keeps the binary; "realclean" removes it too.
clean:
	-$(MAKE) -C interp/src realclean
	rm -f $(TESTOUT) echo.o myecho

# ---------------------------------------------------------------------
# Historical target, retained from the original 1987 Makefile, which read:
#
#	myecho: echo.o
#		cc -o myecho $*.o
#	echo.o: echo.s
#
# echo.s is hand-written VAX-11 assembly (movl / calls / sobgtr, the ap
# argument pointer, a 0xc00 register save mask). It assembles only on a
# VAX, so this target cannot succeed on any machine you are likely to be
# reading this on. It is kept because it records the target architecture
# the course was generating code for.
# ---------------------------------------------------------------------
myecho: echo.o
	cc -o myecho echo.o

echo.o: echo.s
	cc -c echo.s
