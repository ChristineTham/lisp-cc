#!/bin/sh
# run-cc.sh -- compile-and-run tests for the Tiny C compiler
#
#	test/run-cc.sh brucelisp/bl
#	test/run-cc.sh interp/src/pc-lisp
#
# For each test/cc/*.c: run the 1987 compiler over it under the given
# Lisp, assemble and link the generated arm64 with cc, run the result,
# and check it against the expectations written into the source:
#
#	/* EXPECT n */     the program must exit with status n
#	/* OUTPUT text */  it must print exactly that line on stdout
#
# The point is that nothing here trusts the compiler's own opinion of
# what it produced. The only thing checked is whether the machine code
# does what the C says.

LISP=${1:-brucelisp/bl}
DIR=$(cd "$(dirname "$0")/.." && pwd)
cd "$DIR" || exit 1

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

	# 1. Lisp compiler: C -> arm64 assembly
	printf '(load "lib/franz.l")(load (quote fst))(load (quote framework/asm))
(c:compile "%s" "%s/%s.s")\n' "$src" "$WORK" "$name" \
	| $LISP > "$WORK/$name.cc" 2>&1
	if [ ! -s "$WORK/$name.s" ]; then
		echo "  FAIL  $name -- compiler produced no assembly"
		grep -vE 'skipping missing|^cfasl|^PC-LISP|^-->' "$WORK/$name.cc" \
			| head -3 | sed 's/^/          /'
		fail=$((fail + 1))
		continue
	fi

	# 2. system assembler and linker
	if ! cc "$WORK/$name.s" -o "$WORK/$name" 2> "$WORK/$name.as"; then
		echo "  FAIL  $name -- would not assemble or link"
		head -3 "$WORK/$name.as" | sed 's/^/          /'
		fail=$((fail + 1))
		continue
	fi

	# 3. run it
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
