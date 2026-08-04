---
name: v7-port
description: Vendor another Unix V7 user command into v7cmd/ — fetch from the v7unix tape, run the syscall-floor scan, apply marked adaptations in the house style, wire the build and the judged test, update the READMEs. Use when asked to port, vendor, or add a V7 command or utility.
---

# /v7-port <command>

Port one more V7 user command into `v7cmd/`, end to end. The standard is the
one the existing 26 set: verbatim tape source wherever possible, every
departure commented at the site and catalogued in `v7cmd/README`, and the
result RUN and judged, not merely compiled.

## 1. Fetch

```bash
curl -s https://raw.githubusercontent.com/v7unix/v7unix/master/v7/usr/src/cmd/<name>.c -o v7cmd/<name>.c
```

Multi-file commands live in `v7/usr/src/cmd/<name>/`. Support data (like
`units.lib`, which is `/usr/lib/units` off the tape) sits next to the sources.

## 2. The floor scan

The library floor is: `open creat read write close lseek unlink access isatty
getpid _exit brk sbrk`, the `environ` vector, and `modf`/`ldexp` from libm.
Scan for everything else:

```bash
grep -oE "\b(signal|fork|execl|execv|wait|stat|fstat|ioctl|gtty|stty|getpw|pipe|dup|alarm|pause|nice|kill|link|chmod|chdir|chown|mknod|utime|getuid|setuid|umask|times|ftime|popen|system)\(" v7cmd/<name>.c | sort -u
```

- **CLEAN** → vendor verbatim; add nothing but the build/test wiring.
- **Peripheral hits** (cleanup handlers on `signal`, an identity check on
  `stat`, an `exec` of a helper) → marked adaptation, pattern below. The
  existing four are the exemplars: `cat` (fstat guard removed), `units`
  (SIGFPE handler removed), `diff` (directory args, signals, `-h`),
  `sort` (signals, `-o` identity check, `end` symbol → break).
- **Load-bearing hits** (the program IS fork/exec/stat/tty work: sh, ls, ps,
  ed, tar) → do not port; record why in `v7cmd/README`'s NOT TAKEN paragraph.

## 3. Marked adaptations

House style — explain the 1979 assumption, then the departure, at the site:

```c
	/* v7 asked fstat whether stdout was a file, to catch
	 * "cat x >x"; fstat is not in this library's floor, so the
	 * guard is gone and that ancient footgun is loaded again. */
```

Drop the now-unused `#include <signal.h>` / `<sys/stat.h>` lines with the
calls they served. Never modernise anything else: no prototypes, no `strtol`
(V7 has `atol`), K&R definitions stay K&R.

## 4. Compiler gaps

Real 1979 code finds them. If the compile fails, reduce to a micro-repro,
fix the compiler (marked `EXTENSION`), and add a regression to `test/cc/`
before returning to the port. `CLAUDE.md` lists the landmines; the ones the
first 26 hit are catalogued at the end of `v7cmd/README`.

## 5. Wire the build

Add `bin/<name>` to `CMDS` in `v7cmd/Makefile` (alphabetical). Confirm:

```bash
bin/cc -lv7 -o v7cmd/bin/<name> v7cmd/<name>.c
```

## 6. Wire the judgement

Add a check to `test/run-v7cmd.sh`. Prefer, in order:

1. **An oracle** — the host's own tool or an inverse operation
   (`sort` vs `LC_ALL=C sort`; `diff -e` replayed through `ed`).
2. **A self-validating property** (split pieces re-concatenate; tsort output
   respects every edge).
3. **A frozen golden** — only after eyeballing the output against the V7
   manual page, and beware quirks that are authentic (od pads the last word;
   `getw` moves 16-bit words). Guard host-dependent oracles with
   `command -v`.

Run `test/run-v7cmd.sh` and `make test-cc` before calling it done.

## 7. Documents

- `v7cmd/README`: move the name into VERBATIM or add an ADAPTED entry;
  extend WHAT THEY TAUGHT THE COMPILER if step 4 fired.
- README.md: bump the command count and the checks count in the platforms
  table only after `/gate all` has actually produced those numbers.
- PORTING.md: new compiler capability → one bullet in the extensions list.

## 8. Gate

`/gate local` at minimum; `/gate all` before widening any README claim.
