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
BL       = brucelisp/bl
TESTOUT  = test/.last-run
BLOUT    = test/.last-run-bl

# K&R function definitions were removed in C23, so the dialect is pinned.
# -Wno-return-type: a K&R function with no value returns implicit int,
# which every caller here ignores.
# -nostdinc -Iinclude: brucelisp uses this repository's own headers -- the
# same four files the Tiny C compiler uses -- so both compilers see one
# truth. -fno-builtin stops clang second-guessing them; -fwrapv gives the
# signed wrap the hash function relies on.
BLCFLAGS = -std=gnu89 -O2 -fwrapv -fno-builtin -nostdinc -Iinclude \
	-Wno-deprecated-non-prototype -Wno-return-type \
	-Wno-incompatible-library-redeclaration

.PHONY: all interp test test-bl test-cc test-cc-bl test-elf test-ml test-all bootstrap repl repl-bl clean

all: interp $(BL)

interp: $(LISP)

$(LISP):
	$(MAKE) -C interp/src

$(BL): brucelisp/bl.c include/stdio.h include/stdlib.h include/string.h include/setjmp.h
	$(CC) $(BLCFLAGS) -o $@ brucelisp/bl.c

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

# The same suite on the other interpreter. BruceLisp has no REPL banner
# and no prompt, so its output needs no filtering.
test-bl: $(BL)
	@printf '(load "test/run-tests.l")\n' | $(BL) 2>&1 > $(BLOUT); \
	cat $(BLOUT); \
	if grep -q 'FAILURES: 0' $(BLOUT); then \
		echo "PASS (brucelisp)"; \
	else \
		echo "*** TESTS FAILED (brucelisp) ***"; exit 1; \
	fi

# Compile C to arm64, assemble and link it with the system toolchain,
# run it, and check what it actually did. Nothing here trusts the
# compiler's own account of its output.
test-cc: $(LISP)
	@test/run-cc.sh $(LISP)

test-cc-bl: $(BL)
	@test/run-cc.sh $(BL)

# The Linux/arm64 target, checked as far as a Mac can: every program
# compiled for ELF and assembled by clang's aarch64-linux assembler.
# Linking and running need real Linux hardware.
test-elf: $(BL)
	@test/run-elf.sh $(BL)

# The MacLisp-flavoured subset: backquote and *catch/*throw live in
# brucelisp's reader and C core, so this suite runs under bl alone.
test-ml: $(BL)
	@printf '(load "test/run-maclisp.l")\n' | $(BL) 2>&1 > test/.last-run-ml; \
	cat test/.last-run-ml; \
	if grep -q 'FAILURES: 0' test/.last-run-ml; then \
		echo "PASS (maclisp subset)"; \
	else \
		echo "*** TESTS FAILED ***"; exit 1; \
	fi

test-all: test test-bl test-cc test-cc-bl test-elf test-ml

# The self-hosting proof: the compiler builds its own interpreter, the
# result passes every suite, and recompiling through it reproduces the
# assembly byte for byte. See test/bootstrap.sh.
bootstrap: $(BL)
	@test/bootstrap.sh

repl: $(LISP)
	@$(LISP) lib/boot.l

repl-bl: $(BL)
	@$(BL) lib/boot.l

# PC-LISP's own "clean" keeps the binary; "realclean" removes it too.
clean:
	-$(MAKE) -C interp/src realclean
	rm -f $(TESTOUT) $(BLOUT) $(BL) echo.o myecho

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
