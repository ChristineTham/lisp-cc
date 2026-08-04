#!/bin/sh
# run-cc.sh -- compile-and-run tests for the Tiny C compiler
#
#	test/run-cc.sh brucelisp/bl
#
# Each test/cc/*.c goes through the full bin/cc pipeline -- system cpp,
# the 1987 compiler under the given Lisp, system assembler and linker --
# then the binary is RUN and judged against expectations written in the
# source itself:
#
#	/* EXPECT n */     the program must exit with status n
#	/* OUTPUT text */  it must print exactly that line on stdout
#
# Nothing here trusts the compiler's account of its output; the only
# evidence accepted is what the machine code does.

LISP=${1:-brucelisp/bl}
DIR=$(cd "$(dirname "$0")/.." && pwd)
cd "$DIR" || exit 1
case "$LISP" in /*) ;; *) LISP="$DIR/$LISP" ;; esac

WORK=${TMPDIR:-/tmp}/lisp-cc-cc.$$
mkdir -p "$WORK" || exit 1
trap 'rm -rf "$WORK"' 0

pass=0
fail=0

for src in test/cc/*.c; do
	name=$(basename "$src" .c)
	want=$(sed -n 's|.*/\* *EXPECT  *\([0-9][0-9]*\).*|\1|p' "$src" | head -1)
	wantout=$(sed -n 's|.*/\* *OUTPUT  *\(.*\) \*/.*|\1|p' "$src" | head -1)
	[ -n "$want" ] || want=0

	v7=
	grep -q 'V7LIB' "$src" && v7=-lv7

	if ! TCLISP="$LISP" bin/cc $v7 -o "$WORK/$name" "$src" 2> "$WORK/$name.err"; then
		echo "  FAIL  $name -- did not compile"
		head -4 "$WORK/$name.err" | sed 's/^/          /'
		fail=$((fail + 1))
		continue
	fi

	got=$("$WORK/$name" 2>/dev/null)
	code=$?

	if [ "$code" != "$want" ]; then
		echo "  FAIL  $name -- exit $code, expected $want"
		fail=$((fail + 1))
		continue
	fi
	if [ -n "$wantout" ] && [ "$got" != "$wantout" ]; then
		echo "  FAIL  $name -- output '$got', expected '$wantout'"
		fail=$((fail + 1))
		continue
	fi
	echo "  ok    $name"
	pass=$((pass + 1))
done

echo
echo "-----------------------------------------------"
echo "compiled and ran: $((pass + fail))   FAILURES: $fail"
echo "-----------------------------------------------"
[ "$fail" = 0 ]
