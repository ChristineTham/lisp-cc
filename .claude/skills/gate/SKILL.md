---
name: gate
description: Run the repository's verification ritual — local suites and bootstrap, and optionally the three Linux container gates — and report the green/red verdict with the exact evidence lines.
disable-model-invocation: true
---

# /gate [local | linux | all]

Run the verification ritual. Default argument: `local`. `linux` runs only the
containers; `all` runs both. Nothing here trusts a compile that merely
succeeded — every claim comes from an executed binary.

## local

```bash
make test-all 2>&1 | grep -E "tests run|compiled|commands|assembled|PASS|FAIL"
make bootstrap 2>&1 | tail -6
```

Green means exactly:
- `tests run: 175   FAILURES: 0` (twice is fine: PC-LISP era printed one; today one)
- `compiled and ran: <N>   FAILURES: 0` — N is the current test/cc count
- `compiled and assembled for linux/arm64: <M>   FAILURES: 0`
- `tests run: 33   FAILURES: 0` and `PASS (maclisp subset)`
- `v7 commands checked: 34   FAILURES: 0`
- `BOOTSTRAP FIXED POINT REACHED` — line count may shift after compiler
  changes; byte-identical is the invariant, the count is reportage.

If a `-lv7` result looks impossible, suspect stale objects first:
`make -C libv7 clean && make libv7` and rebuild `v7cmd/bin` (make does not
track the compiler).

## linux

Requires Apple `container`. Start the runtime, then run all three distros in
parallel. **Never omit `--platform linux/arm64`** — once any image has been
pulled, the default platform can silently be s390x.

```bash
container system start
cd "$(git rev-parse --show-toplevel)"
for D in "gcc:14|apt-get update >/dev/null 2>&1 && apt-get install -y ed >/dev/null 2>&1" \
         "ubuntu:24.04|apt-get update >/dev/null 2>&1 && apt-get install -y gcc make ed >/dev/null 2>&1" \
         "alpine:3.20|apk add --no-cache build-base ed >/dev/null 2>&1"; do
  IMG=${D%%|*}; PREP=${D#*|}
  N=$(echo $IMG | tr :. __)
  container run --rm --platform linux/arm64 --volume "$PWD:/src" $IMG sh -c "
$PREP
cp -r /src /work && cd /work && make clean >/dev/null 2>&1
echo \"== $IMG\"
make test 2>&1 | grep 'tests run'
make test-cc 2>&1 | grep 'compiled and ran'
make test-v7cmd 2>&1 | grep 'commands checked'
make bootstrap 2>&1 | grep -E 'byte-identical|FIXED POINT|Error'
" > /tmp/gate_$N.log 2>&1 &
done
wait
grep -h "==\|tests run\|compiled\|commands\|byte-identical\|FIXED\|Error" /tmp/gate_*.log
```

Green: every distro shows 175, the full cc count, 34 commands, and
`BOOTSTRAP FIXED POINT REACHED`. The ELF line count differs from macOS by a
handful of lines (spelling: `.lcomm` vs `.local`+`.comm`) — that is expected
and documented.

## Reporting

State the verdict first, then the evidence lines verbatim. If the platform
table in README.md is being widened, only claim cells this run actually
produced.
