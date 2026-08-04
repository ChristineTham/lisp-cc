#!/bin/sh
# run-elf.sh -- the Linux/arm64 target, checked as far as a Mac can.
#
# Every test program is compiled with the ELF target and assembled by
# clang's integrated assembler for aarch64-unknown-linux-gnu.  That
# validates the emitted syntax -- sections, :lo12:, GOT spelling,
# .comm byte alignment -- against a second assembler with no Mach-O
# sympathy.  LINKING and RUNNING need a real Linux box; this script
# does not pretend otherwise.

LISP=${1:-brucelisp/bl}
DIR=$(cd "$(dirname "$0")/.." && pwd)
cd "$DIR" || exit 1

# On Linux the native assembler IS the ELF assembler; on macOS use
# clang's integrated one in cross mode.
if [ "$(uname -s)" = Linux ]; then
	ASM="cc -c"
else
	ASM="clang --target=aarch64-unknown-linux-gnu -c"
fi

WORK=${TMPDIR:-/tmp}/lisp-cc-elf.$$
mkdir -p "$WORK" || exit 1
trap 'rm -rf "$WORK"' 0

pass=0
fail=0

for src in test/cc/*.c brucelisp/*.c libv7/*/*.c v7cmd/*.c; do
	name=$(basename "$src" .c)
	inc="-Iinclude"
	case "$src" in libv7/*|v7cmd/*) inc="-Ilibv7/include -Iinclude" ;; esac
	grep -q 'V7LIB' "$src" && inc="-Ilibv7/include -Iinclude"
	cc -E -nostdinc $inc -D__TINYC__ -D__linux__ -U__APPLE__ "$src" > "$WORK/$name.i"
	printf '(load "lib/franz.l")(load (quote fst))(load (quote framework/asm))\n(a:settarget (quote linux))(c:compile "%s" "%s")\n' \
		"$WORK/$name.i" "$WORK/$name.s" | "$LISP" > "$WORK/$name.log" 2>&1
	if [ ! -s "$WORK/$name.s" ] || grep -q 'failed:' "$WORK/$name.log"; then
		echo "  FAIL  $name -- did not compile for linux"
		fail=$((fail + 1))
		continue
	fi
	if $ASM "$WORK/$name.s" -o "$WORK/$name.o" 2> "$WORK/$name.as"; then
		echo "  ok    $name"
		pass=$((pass + 1))
	else
		echo "  FAIL  $name -- ELF assembler rejected the output"
		head -3 "$WORK/$name.as" | sed 's/^/          /'
		fail=$((fail + 1))
	fi
done

echo
echo "-----------------------------------------------"
echo "compiled and assembled for linux/arm64: $((pass + fail))   FAILURES: $fail"
echo "-----------------------------------------------"
[ "$fail" = 0 ]
