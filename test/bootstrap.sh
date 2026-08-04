#!/bin/sh
# bootstrap.sh -- the self-hosting proof, in three rungs.
#
#	rung 1   bl0, built by the host C compiler against the host
#	         libc, hosts the 1987 Lisp compiler compiling the
#	         WHOLE WORLD: every module of the v7 C library and
#	         every module of the interpreter, each its own
#	         translation unit under -lv7.  The system linker
#	         joins them into bl1 -- an interpreter standing on
#	         the 1979 library, both compiled by the 1987
#	         compiler.
#	rung 2   bl1 must pass the full Lisp suite, host the compiler
#	         well enough to pass every compile-and-run test, and
#	         pass the maclisp subset.
#	rung 3   bl1 compiles the whole world again; the assembly
#	         must be byte-identical to what bl0 produced.  A
#	         compiler that reproduces its own host exactly --
#	         library and all -- has nothing left to hide behind.
#
# Nothing here trusts intent; every rung is judged by artifacts.

DIR=$(cd "$(dirname "$0")/.." && pwd)
cd "$DIR" || exit 1

WORK=${TMPDIR:-/tmp}/lisp-cc-boot.$$
mkdir -p "$WORK" || exit 1
trap 'rm -rf "$WORK"' 0

WORLD="libv7/gen/*.c libv7/stdio/*.c brucelisp/*.c"

echo "rung 1: bl0 (host cc) compiles the v7 library and every bl module"
mkdir -p "$WORK/s1"
for f in $WORLD; do
	n=$(echo "$f" | tr / .)
	TCLISP=brucelisp/bl bin/cc -lv7 -S -o "$WORK/s1/${n%.c}.s" "$f" || exit 1
done
cc "$WORK"/s1/*.s -lm -o "$WORK/bl1" || exit 1
echo "        bl1: $(wc -c < "$WORK/bl1" | tr -d ' ') bytes from $(ls "$WORK/s1" | wc -l | tr -d ' ') modules, standing on the 1979 libc"

echo "rung 2a: bl1 runs the Lisp suite"
printf '(load "test/run-tests.l")\n' | "$WORK/bl1" 2>&1 \
	| grep -E 'tests run|FAILURES' | tail -1 | sed 's/^/        /'
printf '(load "test/run-tests.l")\n' | "$WORK/bl1" 2>&1 \
	| grep -q 'FAILURES: 0' || exit 1

echo "rung 2b: bl1 hosts the compiler for the compile-and-run suite"
if test/run-cc.sh "$WORK/bl1" > "$WORK/cc.out" 2>&1; then
	grep 'compiled and ran' "$WORK/cc.out" | sed 's/^/        /'
else
	cat "$WORK/cc.out"
	exit 1
fi

echo "rung 2c: bl1 runs the maclisp subset (catch/throw, backquote)"
printf '(load "test/run-maclisp.l")\n' | "$WORK/bl1" 2>&1 \
	| grep -E 'tests run' | tail -1 | sed 's/^/        /'
printf '(load "test/run-maclisp.l")\n' | "$WORK/bl1" 2>&1 \
	| grep -q 'FAILURES: 0' || exit 1

echo "rung 3: bl1 recompiles the world; fixed point"
mkdir -p "$WORK/s2"
for f in $WORLD; do
	n=$(echo "$f" | tr / .)
	TCLISP="$WORK/bl1" bin/cc -lv7 -S -o "$WORK/s2/${n%.c}.s" "$f" || exit 1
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
