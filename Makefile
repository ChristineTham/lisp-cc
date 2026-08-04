# lisp-cc -- Tiny C compiler front end (CSHons Compiler Techniques, 1987)
#
#   make          build brucelisp, the interpreter that hosts the compiler
#   make test     run the Lisp suite
#   make test-cc  compile C programs to arm64 and run them
#   make repl     start an interactive session with the front end loaded
#   make clean    remove build products
#
# The 1987 sources are Franz Lisp. They run here on brucelisp, a
# reconstruction of the lecturer's own dialect -- see brucelisp/.
# PC-LISP, a vendored Franz dialect that served as the first host and as
# a second opinion, was retired once brucelisp was proven end to end on
# every platform; git history keeps all of it.

BL     = brucelisp/bl
BLOUT  = test/.last-run-bl

.PHONY: all test test-bl test-cc test-cc-bl test-elf test-ml test-all bootstrap repl repl-bl clean

all: $(BL)

BLSRC = $(wildcard brucelisp/*.c) brucelisp/bl.h

$(BL): $(BLSRC) $(wildcard include/*.h)
	cd brucelisp && $(MAKE)

# The v7 C library, compiled by the 1987 compiler itself.
V7LIB = libv7/libv7.a

$(V7LIB): $(BL) $(wildcard libv7/*/*.c) $(wildcard libv7/include/*.h)
	cd libv7 && $(MAKE)

libv7: $(V7LIB)
.PHONY: libv7

# The v7 user commands: the conformance suite.
V7CMDS = $(wildcard v7cmd/*.c)

v7cmd: $(BL) $(V7LIB) $(V7CMDS)
	cd v7cmd && $(MAKE)
.PHONY: v7cmd

# BruceLisp has no REPL banner and no prompt, so the suite's output
# needs no filtering. Success is judged from the summary line.
test: $(BL)
	@printf '(load "test/run-tests.l")\n' | $(BL) 2>&1 > $(BLOUT); \
	cat $(BLOUT); \
	if grep -q 'FAILURES: 0' $(BLOUT); then \
		echo "PASS"; \
	else \
		echo "*** TESTS FAILED ***"; exit 1; \
	fi

# Compile C to arm64, assemble and link it with the system toolchain,
# run it, and check what it actually did. Nothing here trusts the
# compiler's own account of its output.
test-cc: $(BL) $(V7LIB)
	@test/run-cc.sh $(BL)

# The Linux/arm64 target, checked as far as a Mac can: every program
# compiled for ELF and assembled by clang's aarch64-linux assembler.
# Linking and running need real Linux hardware.
test-elf: $(BL)
	@test/run-elf.sh $(BL)

# The MacLisp-flavoured subset: backquote and *catch/*throw live in
# brucelisp's reader and C core.
test-ml: $(BL)
	@printf '(load "test/run-maclisp.l")\n' | $(BL) 2>&1 > test/.last-run-ml; \
	cat test/.last-run-ml; \
	if grep -q 'FAILURES: 0' test/.last-run-ml; then \
		echo "PASS (maclisp subset)"; \
	else \
		echo "*** TESTS FAILED ***"; exit 1; \
	fi

# Every v7 command compiled, then run and judged against expectations.
test-v7cmd: v7cmd
	@test/run-v7cmd.sh

test-all: test test-cc test-elf test-ml test-v7cmd

# The self-hosting proof: the compiler builds its own interpreter, the
# result passes every suite, and recompiling through it reproduces the
# assembly byte for byte. See test/bootstrap.sh.
bootstrap: $(BL) $(V7LIB)
	@test/bootstrap.sh

repl: $(BL)
	@$(BL) lib/boot.l

# Old names, from when the vendored PC-LISP ran the same suites first
# and brucelisp second. Kept so habits and old transcripts still work.
test-bl: test
test-cc-bl: test-cc
repl-bl: repl

clean:
	cd brucelisp && $(MAKE) clean
	cd libv7 && $(MAKE) clean
	cd v7cmd && $(MAKE) clean
	rm -f $(BLOUT) test/.last-run test/.last-run-ml echo.o myecho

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
