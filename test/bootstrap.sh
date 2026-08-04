#!/bin/sh
# bootstrap.sh -- the self-hosting proof, in three rungs.
#
#	rung 1   bl0, built by the host C compiler, hosts the 1987 Lisp
#	         compiler compiling bl.c into bl1
#	rung 2   bl1 -- an interpreter the compiler built -- must pass
#	         the full Lisp suite, and must host the compiler well
#	         enough to pass every compile-and-run test
#	rung 3   bl1 compiles bl.c again; the assembly must be
#	         byte-identical to what bl0 produced.  A compiler that
#	         reproduces its own host exactly has nothing left to
#	         hide behind.
#
# Nothing here trusts intent; every rung is judged by artifacts.

DIR=$(cd "$(dirname "$0")/.." && pwd)
cd "$DIR" || exit 1

WORK=${TMPDIR:-/tmp}/lisp-cc-boot.$$
mkdir -p "$WORK" || exit 1
trap 'rm -rf "$WORK"' 0

echo "rung 1: bl0 (host cc) compiles bl.c"
TCLISP=brucelisp/bl bin/cc -S -o "$WORK/bl1.s" brucelisp/bl.c || exit 1
cc "$WORK/bl1.s" -o "$WORK/bl1" || exit 1
echo "        bl1: $(wc -c < "$WORK/bl1" | tr -d ' ') bytes"

echo "rung 2a: bl1 runs the Lisp suite"
printf '(load "test/run-tests.l")\n' | "$WORK/bl1" > "$WORK/lisp.out" 2>&1
grep -E 'tests run' "$WORK/lisp.out" | sed 's/^/        /'
grep -q 'FAILURES: 0' "$WORK/lisp.out" || { echo "        LISP SUITE FAILED"; exit 1; }

echo "rung 2b: bl1 hosts the compiler for the compile-and-run suite"
test/run-cc.sh "$WORK/bl1" > "$WORK/cc.out" 2>&1
grep -E 'compiled and ran' "$WORK/cc.out" | sed 's/^/        /'
grep -q 'FAILURES: 0' "$WORK/cc.out" || { echo "        CC SUITE FAILED"; exit 1; }

echo "rung 2c: bl1 runs the maclisp subset (catch/throw, backquote)"
printf '(load "test/run-maclisp.l")\n' | "$WORK/bl1" > "$WORK/ml.out" 2>&1
grep -E 'tests run' "$WORK/ml.out" | sed 's/^/        /'
grep -q 'FAILURES: 0' "$WORK/ml.out" || { echo "        MACLISP SUITE FAILED"; exit 1; }

echo "rung 3: bl1 compiles bl.c; fixed point"
TCLISP="$WORK/bl1" bin/cc -S -o "$WORK/bl2.s" brucelisp/bl.c || exit 1
if cmp -s "$WORK/bl1.s" "$WORK/bl2.s"; then
	echo "        bl1.s == bl2.s ($(wc -l < "$WORK/bl1.s" | tr -d ' ') lines, byte-identical)"
	echo
	echo "BOOTSTRAP FIXED POINT REACHED"
	exit 0
fi
echo "        DIVERGED:"
diff "$WORK/bl1.s" "$WORK/bl2.s" | head -10
exit 1
