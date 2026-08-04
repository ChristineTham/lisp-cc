# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A K&R 1978 C compiler written in Bruce Lisp (a MacLisp subset), the C interpreter
that hosts it (`brucelisp/`), the Unix V7 C library it compiles (`libv7/`), and 26
V7 user commands as a conformance suite (`v7cmd/`). Started as 1987 university
coursework; the 1987 sources are still the compiler's core and are edited only for
bug fixes and blocks marked `EXTENSION`. README.md describes the present,
HISTORY.md the story, PORTING.md the catalogue of extensions/omissions,
framework/README.md the reconstruction evidence. arm64 only (macOS Mach-O and
Linux ELF); everything is judged by executed binaries, never by inspection.

## Project automation (.claude/)

`/gate [local|linux|all]` runs the verification ritual; `/v7-port <cmd>`
walks the whole vendor-a-V7-command workflow; the `period-reviewer` agent
checks diffs for anachronisms before commits. Two hooks are live: editing
any `*.l` injects the stale-artifact reminder (make does not track the
compiler), and editing vendored 1979 sources under libv7/ or v7cmd/ asks
for confirmation of the verbatim policy.

## Commands

```bash
make              # build brucelisp/bl (the seed interpreter, clang + host libc)
make test         # 175-test Lisp suite (test/run-tests.l) on bl
make test-cc      # test/cc/*.c: compile via bin/cc, link, RUN, judge (run-cc.sh)
make test-ml      # 33 MacLisp-subset tests (test/run-maclisp.l)
make test-elf     # every unit cross-assembled for linux/arm64 (no run)
make libv7        # V7 libc compiled by the Lisp compiler into libv7/libv7.a
make test-v7cmd   # 26 V7 commands compiled AND run against goldens/oracles
make test-all     # all of the above
make bootstrap    # the proof: see below. ~20s
make repl         # bl with the compiler loaded (c:opens / c:xdefns / c:exprsem)
```

Compile one file: `bin/cc [-c|-S] [-lv7] -o out file.c`. `-lv7` puts
`libv7/include` first on the include path and links `libv7/libv7.a`. `TCLISP=path`
overrides the hosting interpreter (the bootstrap uses this).

Run a single C test: `bin/cc -o /tmp/t test/cc/NN-name.c && /tmp/t; echo $?`
(expectations are `/* EXPECT n */` and `/* OUTPUT text */` comments; `-lv7` tests
carry a `V7LIB` marker the harnesses grep for). The Lisp suite has no single-test
runner — pipe `(load "test/run-tests.l")` into `brucelisp/bl` and grep the name.

Debug a compile the harness swallowed (bin/cc greps logs for `failed:` but errsets
can eat codegen errors, leaving a truncated `.s`):

```bash
cc -E -nostdinc -Iinclude -D__TINYC__ file.c > /tmp/f.i    # add -Ilibv7/include first for -lv7
printf '(load "lib/franz.l")(load (quote fst))(load (quote framework/asm))\n(a:settarget (quote macos))(c:compile "/tmp/f.i" "/tmp/f.s")\n' | brucelisp/bl
```

Linux verification runs in Apple `container` (start with `container system start`).
ALWAYS pass `--platform linux/arm64` — once any image has been pulled, the default
platform can silently be wrong:

```bash
container run --rm --platform linux/arm64 --volume "$PWD:/src" gcc:14 sh -c \
  'cp -r /src /work && cd /work && make clean >/dev/null 2>&1 && make test-all bootstrap'
```

(gcc:14 has no `ed`; the diff-ed oracle check skips itself. Ubuntu/Alpine need
`apt-get install gcc make ed` / `apk add build-base ed` first.)

## The bootstrap

`test/bootstrap.sh`, three rungs: (1) bl0 (clang seed) hosts the compiler
compiling every module of libv7 AND brucelisp under `-lv7`, linked flat into bl1 —
an interpreter standing on the 1979 libc; (2) bl1 must pass all suites;
(3) bl1 recompiles the world and every `.s` must be byte-identical. Determinism is
by construction (labels from a per-compile counter, tables walked in source
order) — never emit timestamps, host paths, or anything nondeterministic into
assembly. After ANY compiler change, run `make bootstrap` and expect the fixed
point to hold (line counts may legitimately shift).

## Architecture

Pipeline: system cpp → scanner → parsers → semantic analysis → arm64 codegen →
system as/ld. All Lisp, dynamically scoped, loaded fresh per `bin/cc` invocation.

Who owns what (this matters — there are dead twins):

- `framework/c.l` — scanner AND the LIVE token/precedence/semantic tables and
  `c:init`. The similar tables in `fst.l` are a dead 1987 copy kept for history;
  editing them does nothing. `c:foldsyn` in c.l is the one authority for
  multi-token type spellings (`unsigned short` → `ushort`).
- `framework/decl.l` — declaration parser used by the live stack (`c:declare`,
  `c:defn`, member registration, `c:sizeof`). Root `decl.l` is the 1987 original,
  exercised by the test suite via the separate `fcc.l` stack — the two stacks use
  different `c:findtype` keying and cannot be loaded together.
- `framework/expr.l` / `framework/stat.l` / `framework/sem2.l` — expression
  parser + initialisers; statement parser + `c:xdefn`/`c:function`; statement
  semantics. Root `semp.l` (1987) is the live expression-semantics file.
- `framework/asm.l` — the arm64 code generator (not a reconstruction; new work).
- `lib/franz.l` — Franz prelude and the load-alias table that maps the 1987
  absolute paths (`/user1/...`) to `framework/`. Loaded before everything.
- `lib/maclisp.l`, `lib/boot.l` — MacLisp layer; REPL boot.

Key data structures (pervasive, from 1987):

- Types are hash-consed lists — equality is `eq`, tested everywhere. An array
  type is `(array-of-N . elt)` with the dimension on the head symbol's
  `c:arraydim` property. Never build a type by consing; go through `c:findtype`.
- The symbol table is symbol property lists: `c:global` holds
  `(var <sc> <type>)` / `(typedef <type>)` / `(enum <value>)`; `c:local` holds
  `(local <type> <off>)` or `(staticlocal <type> <hidden-name>)`; `c:member`
  holds a LIST of `(aggname type offset)` entries keyed by aggregate (one name
  may be a member of many structs).
- Expression semantic forms are `(<lvalue-p> <op> <type> . operands)`; statement
  forms are `(head file line . slots)`. Parents strip the flag with `cdr`.
- A cast may lawfully retype a node in place (`rplaca` in `c:castsem`), so any
  operation whose codegen needs a size (`ptradd`/`ptrsub`/`ptrdiff`, struct
  assignment) carries that size as an explicit node argument. Never derive a
  scale from a node's type slot at codegen time.

Codegen model: x0 accumulator + 16-byte push stack, d0 for doubles; nothing lives
in a register across a statement (this is why `setjmp` needs no special case).
Contracts to respect:

- Arguments class per AAPCS64 with SEPARATE counters: ints walk x0..x7, doubles
  d0..d7, in both caller and callee. >8 int-class args spill to the caller stack;
  floats never do (error).
- The V7 printf/scanf family is NOT varargs: entries name seven long and seven
  double parameters (the register files, in full) and `_doprnt` draws from two
  streams. There is no general varargs anywhere; headers never declare printf.
- Struct args/returns use the internal V7 ABI: aggregates travel as addresses,
  the callee copies, returns land in a static `fn.rv` buffer. External functions
  taking/returning structs by value are unsupported.
- Host libc functions returning 32-bit int need `sxtw` after the call: they are
  listed in `a:ext32` in framework/asm.l. Adding any new host-libc call with an
  `int` return means adding it there (64-bit returns like `read`/`lseek` no).
- `main` gets the crt0 contract: its epilogue calls `exit`, so V7 stdio flushes.
  V7-linked programs must not rely on returning from main flushing anything else.
- `float` constants travel as TEXT (`fconst` nodes) to `.double` directives; the
  compiler itself never computes floating point, so the Lisp hosts need no flonums.

## Editing rules and landmines

- 1987 files (root `*.l`) and vendored 1979 C (`libv7/`, `v7cmd/`): bug fixes and
  additions carry a comment at the site; larger additions are marked `EXTENSION`.
  libv7/v7cmd files are verbatim tape source wherever possible — every departure
  is commented in place and catalogued in that directory's plain-text README.
  Don't modernise them (no strtol, no prototypes, keep K&R definitions).
- brucelisp C must compile three ways: clang + host libc, tinyc + host libc,
  tinyc + libv7. Stick to the API subset common to both libcs; printf formats use
  `%ld` (host printf would truncate `%d` at 32 bits; our int is 8 bytes).
- Bruce Lisp traps: `return` inside `do` exits the do, not the enclosing prog;
  prog labels must sit at prog top level, not inside a cond arm; never give a
  prog label the same name as a prog variable; an unescaped `|` inside a string
  ends it — write `\|`.
- make does not track the compiler: after ANY change to `*.l`, `make clean` in
  `libv7/` and rebuild before trusting `-lv7` results (stale `.o` compiled by the
  old compiler was the cause of a long phantom-bug hunt once).
- The switch case collectors (`a:cases`/`a:dflt` in asm.l) dive through `case`,
  `default` AND plain `label` nodes; anything walking statement chains must too.
- Local names are function-flat: a same-type redeclaration in a sibling block
  shares the slot; a different type is refused. Initialised block statics fill
  their hidden `fn.name` object at load time via the file-scope init machinery.
- The libv7 sbrk arena is a 256 MB static (`libv7/gen/sbrk.c`); bl has no GC and
  allocates cells a page at a time (BIBOP) — per-cons malloc against V7's
  first-fit allocator is quadratic and once cost a 74-minute bootstrap.
- test/run-tests.l asserts internal SHAPES (e.g. the c:member entry list). If a
  representation legitimately changes, those assertions move with it.

## Conventions

- Commit messages are short prose narratives (see `git log`), subject line in the
  repo's voice, no conventional-commit prefixes.
- README.md stays present-tense about current scope; history goes to HISTORY.md;
  compiler capability changes update PORTING.md's extensions list; the
  brucelisp/libv7/v7cmd READMEs are plain text in a 1984 Unix voice.
- The verified-platforms table in README.md claims only what has actually been
  run on that platform — re-run the container gates before widening a claim.
