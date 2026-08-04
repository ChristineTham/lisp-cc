#!/bin/sh
# bootstrap.sh -- the self-hosting proof, in three rungs.
#
#	rung 1   bl0, built by the host C compiler, hosts the 1987 Lisp
#	         compiler compiling every brucelisp module; the system
#	         linker joins them into bl1
#	rung 2   bl1 -- an interpreter the compiler built -- must pass
#	         the full Lisp suite, and must host the compiler well
#	         enough to pass every compile-and-run test
#	rung 3   bl1 compiles every module again; the assembly must be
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

echo "rung 1: bl0 (host cc) compiles every brucelisp module"
mkdir -p "$WORK/s1"
for f in brucelisp/*.c; do
	b=$(basename "$f" .c)
	TCLISP=brucelisp/bl bin/cc -S -o "$WORK/s1/$b.s" "$f" || exit 1
done
cc "$WORK"/s1/*.s -lm -o "$WORK/bl1" || exit 1
echo "        bl1: $(wc -c < "$WORK/bl1" | tr -d ' ') bytes from $(ls "$WORK/s1" | wc -l | tr -d ' ') modules"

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

echo "rung 3: bl1 recompiles every module; fixed point"
mkdir -p "$WORK/s2"
for f in brucelisp/*.c; do
	b=$(basename "$f" .c)
	TCLISP="$WORK/bl1" bin/cc -S -o "$WORK/s2/$b.s" "$f" || exit 1
done
cat "$WORK"/s1/*.s > "$WORK/all1.s"
cat "$WORK"/s2/*.s > "$WORK/all2.s"
if cmp -s "$WORK/all1.s" "$WORK/all2.s"; then
	echo "        all modules byte-identical ($(wc -l < "$WORK/all1.s" | tr -d ' ') lines of assembly)"
	echo
	echo "BOOTSTRAP FIXED POINT REACHED"
	exit 0
fi
echo "        DIVERGED:"
for f in "$WORK"/s1/*.s; do
	b=$(basename "$f")
	cmp -s "$f" "$WORK/s2/$b" || echo "        $b differs"
done
exit 1
