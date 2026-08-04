#!/bin/sh
# run-v7cmd.sh -- the v7 user commands, run and judged.
#
# Each check runs a 1979 binary compiled by the 1987 compiler against
# the 1979 library, and compares what it DID against fixed expectations
# or against an oracle (diff -e is replayed through ed; sort against
# sort).  Nothing here trusts a compile that merely succeeded.

DIR=$(cd "$(dirname "$0")/.." && pwd)
cd "$DIR" || exit 1
B=v7cmd/bin
W=${TMPDIR:-/tmp}/v7cmd.$$
mkdir -p "$W" || exit 1
trap 'rm -rf "$W"' 0

pass=0; fail=0
ok()   { echo "  ok    $1"; pass=$((pass+1)); }
bad()  { echo "  FAIL  $1"; fail=$((fail+1)); }
chk()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1"; echo "        got:  [$2]"; echo "        want: [$3]"; fi }

printf 'the quick brown fox\njumps over the lazy dog\nthe end\n' > $W/f1
printf 'apple\nbanana\ncherry\n' > $W/f2
printf 'a\nb\nc\nd\n' > $W/s1
printf 'b\nd\ne\n' > $W/s2
printf 'a 3\nb 4\nc 1\n' > $W/j1
printf 'a x\nb y\nd z\n' > $W/j2
printf 'a b\nb c\nb d\nd c\n' > $W/ts
printf 'one\ntwo\nthree\nfour\nfive\nsix\nseven\n' > $W/L7
printf 'x\ny\n' > $W/d1
printf 'x\nz\n' > $W/d2

chk echo     "$($B/echo hello v7 world)" "hello v7 world"
chk cat      "$($B/cat $W/f1 $W/f2 | $B/wc | tr -s ' ')" " 6 14 72"
chk wc       "$($B/wc $W/f1 | tr -s ' ')" " 3 11 52 $W/f1"
chk rev      "$($B/rev $W/f2 | head -1)" "elppa"
chk tr       "$(echo banana | $B/tr abn XYZ)" "YXZXZX"
chk basename "$($B/basename /usr/src/cmd/cat.c .c)" "cat"
chk yes      "$($B/yes | head -3 | tr '\n' .)" "y.y.y."
chk sum      "$($B/sum $W/f1)" "37308     1"
chk uniq     "$(printf 'a\na\nb\nb\nb\nc\n' | $B/uniq -c | tr -s ' ')" "$(printf ' 2 a\n 3 b\n 1 c')"
chk look     "$(printf 'alpha\nbravo\ncharlie\n' > $W/dict; $B/look bra $W/dict)" "bravo"
chk cmp      "$($B/cmp $W/d1 $W/d2; echo rc=$?)" "$W/d1 $W/d2 differ: char 3, line 2
rc=1"
chk cmp-same "$($B/cmp $W/f1 $W/f1; echo rc=$?)" "rc=0"
chk comm     "$($B/comm $W/s1 $W/s2 | tr '\t' ,)" "a
,,b
c
,,d
,e"
chk join     "$($B/join $W/j1 $W/j2 | tr '\n' /)" "a 3 x/b 4 y/"
chk grep     "$($B/grep -c the $W/f1)" "3"
chk grep-re  "$($B/grep '^ju.*g$' $W/f1)" "jumps over the lazy dog"
chk grep-v   "$($B/grep -v '^the' $W/f1)" "jumps over the lazy dog"
chk fgrep    "$($B/fgrep two $W/L7)" "two"
chk tsort    "$($B/tsort $W/ts | tr '\n' ' ')" "a b d c "
chk split    "$(cd $W && rm -f xa?; $DIR/$B/split -3 L7 && cat xaa xab xac | cmp -s - L7 && wc -l xaa xab xac | tr -s ' \n' ' ')" " 3 xaa 3 xab 1 xac 7 total "
chk sort     "$($B/sort -r $W/f2 | head -1)" "cherry"
chk sort-n   "$(printf '10\n2\n33\n4\n' | $B/sort -n | tr '\n' ' ')" "2 4 10 33 "
chk sort-u   "$(printf 'b\na\nb\na\n' | $B/sort -u | tr '\n' ' ')" "a b "
seq 2000 | sed 's/^/k/' | awk '{print (NR%7) $0}' > $W/big
LC_ALL=C sort $W/big > $W/bigref
chk sort-big "$($B/sort $W/big | cmp -s - $W/bigref && echo SORTED)" "SORTED"
chk cal      "$($B/cal 2 1979 | sed -n 2p)" " S  M Tu  W Th  F  S"
chk cal-day  "$($B/cal 2 1979 | sed -n 3p)" "             1  2  3"
chk od       "$(printf 'hello world' | $B/od -c | head -1 | tr -s ' ')" "0000000 h e l l o w o r l d \\0"
chk od-b     "$(printf 'AB' | $B/od -b | head -1 | tr -s ' ')" "0000000 101 102"
chk cb       "$(printf 'main(){if(x)y;else z;}\n' | $B/cb | tr -d '\t\n')" "main(){if(x)y;else z;}"
chk deroff   "$(printf '.PP\nplain words here\n' | $B/deroff | tr '\n' ,)" ",plain words here,"
chk col      "$(printf 'plain line\n' | $B/col)" "plain line"
chk units    "$(printf 'in\ncm\n' | $B/units v7cmd/units.lib 2>/dev/null | grep -o '2.540000e+00')" "2.540000e+00"
chk diff     "$($B/diff $W/d1 $W/d2 | tr '\n' /)" "2c2/< y/---/> z/"
if command -v ed >/dev/null 2>&1; then
	$B/diff -e $W/d1 $W/d2 > $W/ed1; cp $W/d1 $W/d1c
	(cat $W/ed1; echo w; echo q) | ed - $W/d1c >/dev/null 2>&1
	if cmp -s $W/d1c $W/d2; then ok diff-ed-roundtrip; else bad diff-ed-roundtrip; fi
else
	echo "  skip  diff-ed-roundtrip (no ed on this host)"
fi

echo
echo "-----------------------------------------------"
echo "v7 commands checked: $((pass+fail))   FAILURES: $fail"
echo "-----------------------------------------------"
[ "$fail" = 0 ]
