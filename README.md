# lisp-cc — A C compiler front end written in Lisp (1987)

A Tiny C compiler front end — declaration parser, expression parsers, and semantic
analyser — written in **Franz Lisp** for *Compiler Techniques* (Computer Science Honours,
1987).

> Author: Chris Tham (`christie`), SID 8444828
> Course: CSHons Compiler Techniques / Advanced Compiler Techniques, 1987
> Original platform: Franz Lisp on a VAX running BSD Unix

**It self-hosts.** The 1987 compiler now accepts K&R C, generates arm64 assembly for
macOS and Linux, and **compiles its own interpreter**: every module of
[`brucelisp/`](brucelisp/) — a thirteen-file 1984-style C project — builds under the
compiler, the linked result passes every test, and recompiling through it reproduces
the assembly byte for byte.

```bash
make bootstrap
```
```
rung 1: bl0 (host cc) compiles every brucelisp module
rung 2a: bl1 runs the Lisp suite            tests run: 175   FAILURES: 0
rung 2b: bl1 hosts the compiler             compiled and ran: 34   FAILURES: 0
rung 2c: bl1 runs the maclisp subset        tests run: 33    FAILURES: 0
rung 3: bl1 recompiles every module         all modules byte-identical

BOOTSTRAP FIXED POINT REACHED
```

---

## Quick start

```bash
make             # build brucelisp (seconds, needs only a C compiler)
make test        # 175 Lisp tests
make test-cc     # compile C to arm64, link with the system toolchain, RUN it
make test-elf    # every program compiled for Linux/arm64 and assembled
make test-ml     # the MacLisp-flavoured subset
make bootstrap   # the compiler compiles its own interpreter; fixed point
make test-all    # everything above except bootstrap
make repl        # interactive session with the compiler front end loaded
```

Compile a C file the v7 way:

```bash
bin/cc -o prog prog.c && ./prog
```

Or against the **real 1979 C library** (see [The v7 C library](#the-v7-c-library)):

```bash
bin/cc -lv7 -o prog prog.c && ./prog
```

`bin/cc` is system cpp → the 1987 Lisp compiler (brucelisp hosts it; `TCLISP` overrides)
→ system assembler and linker. The only headers are this repository's own
[`include/`](include/) — five tiny K&R files shared verbatim with clang — or, under
`-lv7`, Seventh Edition's own.

## Verified platforms

All runs on real hardware or real arm64 VMs (Linux via Apple `container`), judged by
executed binaries and the bootstrap fixed point — never by inspection:

| Platform | libc / cc | Lisp suite | compile-and-run | bootstrap fixed point |
|---|---|---|---|---|
| macOS 15 arm64 | Apple clang 21 | 175/175 | 34/34 | ✓ 14,238 lines byte-identical |
| Debian 13 arm64 | glibc, gcc 14.4 | 175/175 | 34/34 | ✓ 14,239 lines byte-identical |
| Ubuntu 24.04 arm64 | glibc, gcc 13.3 | 175/175 | 34/34 | ✓ 14,239 lines byte-identical |
| Alpine 3.20 arm64 | **musl**, gcc 13.2 | 175/175 | 34/34 | ✓ 14,239 lines byte-identical |

(The one-line difference between targets is spelling — ELF's `.lcomm` — not code.)

brucelisp is the host everywhere. During development the same sources also ran on a
second, vendored interpreter — PC-LISP, a Franz dialect in ANSI C — and every suite
passed on both. Once brucelisp was proven end to end on every platform, PC-LISP was
retired; git history keeps all of it. See [Two hosts](#two-hosts) for what the
dual-host phase bought.

In the REPL, compile K&R C:

```lisp
(c:opens "int n; f(x) { return x + n; }")
(c:xdefns)
=> ((function-definition f (ftn-ret int) (x)
      ({ string 1 ((return string 1 (+ x n))))                          ; parse tree
      ({ string 1 ((return string 1                                     ; semantic form
           (+ (int) (arg (int) x) (global (int) n)))))))
```

Or run the 1987 semantic analyser directly on a parse tree:

```lisp
(putprop 'c (list 'var c:typechar) 'c:local)
(putprop 'i (list 'var c:typeint)  'c:local)
(c:exprsem '(|+=| c i))
=> (nil charassop (int) |+=| (local (char) c) (local (int) i))
```

That is byte-for-byte the output the lecturer posted to the course bulletin board in
July 1987 — see [`bl0`](bl0).

Or have [`mkrexpr.l`](mkrexpr.l) *write* a recursive-descent parser, then run it against
the real scanner:

```lisp
(load 'mkrexpr)
(def term (lambda nil (c:token)))     ; the leaf reader, as rexpr.l defines it
(eval (mkrexpr c:binprec))            ; writes expr, expr1 … expr11 and evals them
(c:opens "a + b * c")
(expr)
=> (+ a (* b c))
```

---

## Table of contents

- [Historical context](#historical-context)
- [What it compiles](#what-it-compiles)
- [Architecture](#architecture)
- [File inventory](#file-inventory)
- [Key data structures](#key-data-structures)
- [How it was originally run](#how-it-was-originally-run)
- [How it runs now](#how-it-runs-now)
- [Two hosts](#two-hosts)
- [Bugs fixed](#bugs-fixed)
- [Glossary of Franz Lisp primitives](#glossary-of-franz-lisp-primitives)
- [Version history](#version-history)

---

## Historical context

The course was taught around a **shared compiler framework**. The lecturer (posting as
`brucee`, see [`msgs`](msgs) and [`bl0`](bl0)) supplied the lexer, expression parser,
statement parser, and code generator; students wrote and swapped in individual phases.

Two Lisp dialects were in play, and the code carries interface files for both:

| Dialect | Interface file | Notes |
|---|---|---|
| **Franz Lisp** | [`frexpr.l`](frexpr.l), [`fcc.l`](fcc.l), [`fst.l`](fst.l) | Berkeley's VAX Lisp; the production dialect |
| **BruceLisp** | [`rexpr.l`](rexpr.l), [`cc.l`](cc.l), [`st.l`](st.l) | The lecturer's own Lisp, tracking Franz semantics |

The [`msgs`](msgs) and [`bl0`](bl0) files are archived bulletin-board postings announcing
BruceLisp updates — including the discovery that Franz's `progv` evaluates its first two
arguments, and a working trace of `c:exprsem` on `char c; int i; c += i;`. They are the
only surviving record of how the two dialects were kept in sync.

[`echo.s`](echo.s) is unrelated to the Lisp compiler: a hand-written **VAX-11 assembly**
version of `echo(1)` (note `movl`, `calls`, `sobgtr`, the `ap` argument pointer, and the
`.word 0xc00` register-save mask), almost certainly a warm-up exercise establishing the
target machine's calling convention. The original two-rule `Makefile` that built it is
preserved as a comment in the current [`Makefile`](Makefile).

## What it compiles

**Tiny C** — a deliberately reduced C, defined by the token tables in
[`fst.l:25-36`](fst.l:25):

- **Base types:** `char`, `int`, `void`
- **Storage classes:** `extern`, `static`, `register`, `typedef`
- **Aggregates:** `struct`, `union`, `enum`
- **Derived types:** pointers, arrays, functions
- **Statements:** `if`/`else`, `while`, `do`, `for`, `switch`/`case`/`default`,
  `return`, `break`, `continue`, blocks, null statement
- **Operators:** the full K&R binary precedence ladder plus unary `& * - ! ~ ++ --`,
  casts, calls, `.`, `->`, `[]`, `sizeof`

Notably absent *in 1987*: `float`/`double`, `long`/`short`/`unsigned`, `goto`, the
ternary `?:`, bitfields, and the preprocessor (delegated to `/lib/cpp`, see
[`fst.l:2`](fst.l:2)).

**All of them have since been added as marked extensions** — the compiler now covers
K&R 1978 plus the V7 struct extensions: floating point (all arithmetic in
double, constants carried as text to the assembler), real `unsigned` (udiv/lsr/b.lo),
16-bit `short`, signed bitfields (`sbfx`/`bfi`), array decay in every rvalue context,
`sizeof` of arbitrary expressions, twelve-plus arguments, whole-struct assignment, and
structs passed to and returned from functions by value, the V7 way (callee copies its
argument; returns land in a per-function static buffer, faithfully non-reentrant).
See [PORTING.md](PORTING.md#the-kr-extensions). The preprocessor is still delegated,
now to the system `cpp` via [`bin/cc`](bin/cc), exactly in the 1987 spirit. Deliberate
omission: varargs — Apple arm64 passes them on the stack, and the headers simply never
declare `printf`.

## Architecture

```mermaid
flowchart TD
    SRC["C source"] --> CPP["/lib/cpp -DTINY"]
    CPP --> LEX["clex.o — lex scanner<br/>loaded via cfasl"]
    LEX --> TOK["c:token / c:get / c:unget"]

    TOK --> DECL["decl.l — declaration parser"]
    TOK --> EXPR["expression parser<br/>mkrexpr.l or pexpr.l"]
    TOK --> STAT["stat.l — statement parser<br/>(not in repo)"]

    DECL --> TYPE["type.l — distinguished types"]
    TYPE --> SYM["symbol property lists<br/>c:global / c:local / c:arg / c:member"]

    EXPR --> TREE["parse tree<br/>(|+=| c i)"]
    TREE --> SEM["semp.l — semantic analyser"]
    SYM --> SEM
    SEM --> FORM["semantic form<br/>(nil charassop (int) |+=| ...)"]
    FORM --> ASM["asm.l — code generator<br/>(not in repo)"]
    ASM --> OUT["VAX assembly"]

    style DECL fill:#2d6a4f,color:#fff
    style EXPR fill:#2d6a4f,color:#fff
    style SEM fill:#2d6a4f,color:#fff
    style TYPE fill:#2d6a4f,color:#fff
    style STAT fill:#1d4ed8,color:#fff
    style ASM fill:#6c757d,color:#fff
    style LEX fill:#1d4ed8,color:#fff
```

Green = the 1987 coursework. Blue = [reconstructed](framework/) from the constraints the
coursework imposes. Grey = not recoverable.

### The three parsing techniques

The repository contains **two independent expression parsers**, which is the point of
Assignment 1 — comparing techniques on the same grammar:

1. **Recursive descent, generated** ([`mkrexpr.l`](mkrexpr.l)). Rather than hand-writing
   one function per precedence level, `mkrexpr` takes the precedence table and *writes the
   parser as Lisp source*, which is then `eval`'d. Two prototype function bodies
   (`proto-rleft`, `proto-rright`) contain the placeholder symbols `ME`, `NEXT`, and
   `OPLIST`; `cpproto` walks the prototype substituting the current level's names. Twelve
   precedence levels become twelve functions `expr`, `expr1` … `expr11`, each calling the
   next, with `term` at the bottom. This is macro-writing-macros — the compiler for the
   compiler is itself generated.

2. **Operator precedence** ([`pexpr.l`](pexpr.l)). A single loop with an explicit operator
   stack. Precedence and associativity live on property lists (`opprec`, `opright`) rather
   than in the call graph. Roughly 30 lines replace the twelve generated functions.

3. **Recursive descent, hand-written** ([`decl.l`](decl.l)). Declarations need a different
   approach because C declaration syntax is genuinely awkward — `c:item` recurses through
   `*`, parenthesised groups, `[n]`, and `(args)`, accumulating a *list of type modifiers*
   in inside-out order.

### Semantic analysis

[`semp.l`](semp.l) walks the parse tree and produces a typed, explicitly-coerced form.
It is table-driven: [`fst.l:52-60`](fst.l:52) maps each operator to a handler via the
`c:semfunc` property, so `c:exprsem` dispatches with `(get op 'c:semfunc)` rather than a
large `cond`.

The analyser is where Tiny C's implicit conversions become explicit:

- **Implicit dereferencing** — an array or function identifier decays to `u&` (address-of),
  [`semp.l:60-64`](semp.l:60)
- **`char` promotion** — `char` operands are wrapped in `rchar` (read char) before
  arithmetic; `char` assignment becomes `lchar` (load char), [`semp.l:136-140`](semp.l:136)
- **Pointer arithmetic scaling** — `p + n` becomes `ptradd`, `p - q` becomes `ptrdiff`,
  and `a[i]` is rewritten to `*(a + i * sizeof(*a))`, [`semp.l:70-80`](semp.l:70)
- **Boolean coercion** — conditions become explicit `!= 0` comparisons via `c:makebool`,
  [`semp.l:269-280`](semp.l:269)

## File inventory

### Written for the assignments

| File | Lines | Purpose |
|---|---:|---|
| [`decl.l`](decl.l) | 361 | Declaration parser: storage classes, base types, `struct`/`union`/`enum` elaboration, type-modifier lists, `sizeof`, alignment/offset computation |
| [`semp.l`](semp.l) | 293 | Semantic analyser for expressions: type checking, coercion insertion, L-value validation |
| [`mkrexpr.l`](mkrexpr.l) | 91 | Recursive-descent expression parser **generator** |
| [`pexpr.l`](pexpr.l) | 69 | Operator-precedence expression parser |
| [`type.l`](type.l) | 58 | Distinguished (hash-consed) type construction |

### Drivers and interfaces

| File | Lines | Purpose |
|---|---:|---|
| [`fst.l`](fst.l) | 184 | Franz Lisp driver for the semantic parser; full token/precedence/semantic tables, `c:init`, `cfasl` of the lex scanner |
| [`fcc.l`](fcc.l) | 142 | Franz Lisp driver for the declaration parser |
| [`st.l`](st.l) | 18 | BruceLisp driver for the semantic parser |
| [`cc.l`](cc.l) | 16 | BruceLisp driver for the declaration parser |
| [`rexpr.l`](rexpr.l) | 31 | BruceLisp harness for the expression parsers |
| [`frexpr.l`](frexpr.l) | 45 | Franz Lisp harness for the expression parsers |
| [`franz.l`](franz.l) | 6 | Defines `listp` in terms of Franz's `dtpr` |

### Not Lisp

| File | Purpose |
|---|---|
| [`echo.s`](echo.s) | VAX-11 assembly implementation of `echo(1)` |
| [`msgs`](msgs), [`bl0`](bl0) | Archived BruceLisp update postings from the lecturer |

### Added to make it run (not 1987)

| Path | Purpose |
|---|---|
| [`brucelisp/`](brucelisp/) | A small Franz in K&R C — thirteen modules, a Makefile and a man page, laid out as a 1984 Unix project. See [`brucelisp/README`](brucelisp/README) |
| [`libv7/`](libv7/) | The Unix v7 C library (Bell Labs, 1979), compiled by the 1987 compiler. See [`libv7/README`](libv7/README) |
| [`framework/`](framework/) | Reconstructions of the lecturer's missing files. See [`framework/README.md`](framework/README.md) |
| [`lib/franz.l`](lib/franz.l) | Franz compatibility prelude: `do`, `progn`, `dtpr`, `ncons`, `symbolp`, `terpr`, `load` |
| [`lib/boot.l`](lib/boot.l) | Loads the front end for `make repl` |
| [`test/run-tests.l`](test/run-tests.l) | 175-test suite |
| [`test/lexstub.l`](test/lexstub.l) | Token-list scanner fixture, used to drive the two expression parsers in isolation |
| [`Makefile`](Makefile) | Build, test, REPL. Retains the original `myecho` rule |
| [`PORTING.md`](PORTING.md) | What was supplied, what still cannot work, and why |

### Referenced but **not present**

Supplied by the course framework and left on the 1987 university filesystem:

`c.l` (lexer interface: `c:open`, `c:close`, `c:token`, `c:get`, `c:unget`, `c:error`,
`c:filename`, `c:lineno`) · `expr.l` · `stat.l` · `sem2.l` · `asm.l` · `debug.l` ·
`trace` · `clex.o` (the compiled `lex` scanner)

The absolute paths in [`fst.l:159-164`](fst.l:159) preserve where they lived:
`/user1/staff/john/ct/c` and `/user1/other/brucee/lib/lisp/`.

## Key data structures

### Distinguished types (hash consing)

Types are **interned** so that type equality is pointer equality — `eq` rather than a
recursive walk. [`type.l`](type.l) maintains, for each modifier (`ptr-to`, `ftn-ret`,
`array-of-N`), a binary search tree of every type built with it, ordered by the machine
address of the subtype (`maknum`). `c:findtype` returns the existing node if one exists,
otherwise splices in a new one.

A type is then just a list, readable left to right:

```lisp
(int)                  ; int
(ptr-to char)          ; char *
(ftn-ret int)          ; int ()
(array-of-10 ptr-to int)  ; int *[10]
```

This is why [`semp.l`](semp.l) can test types with `(eq ltype rtype)` and
`(eq ltype c:typeint)` throughout.

### The symbol table *is* the symbol

There is no separate symbol table structure. Every C identifier is a Lisp symbol, and its
declaration lives on its property list:

| Indicator | Value | Meaning |
|---|---|---|
| `c:global` | `(var extern (ftn-ret int))` | file-scope declaration |
| `c:global` | `(typedef (ptr-to char))` | typedef |
| `c:global` | `(enum 3)` | enum constant with value |
| `c:local` | `(… type …)` | block-scope variable |
| `c:arg` | `(… type …)` | function parameter |
| `c:member` | `(aggname type offset)` | struct/union member |

Token classification uses the same trick in reverse: `(c:add 'c:ctoken 'while)` puts `t` on
`while`'s plist under indicator `c:ctoken`, and `(c:in 'c:ctoken x)` tests it — sets as
property lists, giving O(1) membership without a hash table ([`fst.l:10-23`](fst.l:10)).

### Semantic forms

`c:exprsem` returns a list whose **car is an L-value flag** and whose tail is the semantic
form proper:

```
( <lvalue-p> <operation> <type> . <operands> )
```

Callers strip the flag with `(cdr …)` before embedding a subexpression in a parent. The
worked example from [`bl0`](bl0):

```lisp
-> (cx "char c; int i; c += i;")
(|+=| c i)                                                     ; parse tree
(nil charassop (int) |+=| (local (char) c) (local (int) i))    ; semantic form
```

The `+=` on a `char` has become a distinct `charassop` operation with an explicit `int`
result type — exactly the information the code generator needs.

## How it was originally run

```lisp
; Franz Lisp, declaration parser
(load 'fcc)
(cc "test.c")

; Franz Lisp, semantic parser
(load 'fst)
(cc "test.c")

; Compare expression parsers on the same input
(load 'frexpr)
(eval (mkrexpr c:binprec))   ; generated recursive descent
(getexpr 'testfile)

(load 'pexpr)
(mkpexpr c:binprec)          ; operator precedence
(getexpr 'testfile)
```

## How it runs now

Instead of porting the compiler to a modern Lisp, the interpreter was brought to the
compiler: [`brucelisp/`](brucelisp/) hosts the 1987 sources as written. Nothing was
rewritten to suit the host — the only edits to 1987 files are the
[bug fixes](#bugs-fixed) below, and the few genuine Franz primitives the sources need
beyond the C core are reinstated in [`lib/franz.l`](lib/franz.l) — `do`, `progn`,
`dtpr`, `ncons`, `symbolp`, `terpr`.

A Franz-family host fits where a modern Common Lisp would not, for three reasons that
fall directly out of how this code is written:

- **It is dynamically scoped.** `c:declare` reads `c:where`, a variable bound by its
  caller `c:decl` ([`decl.l:116`](decl.l:116)). This is pervasive, not incidental.
- **It has no package system.** In Common Lisp `c:decl` reads as package `C`, external
  symbol `DECL`, and `'c:` — used as a *value* at [`decl.l:279`](decl.l:279) — is a read
  error. Here all ~120 `c:` names read exactly as written.
- **It preserves symbol case.** `(concat "array-of-" 3)` at
  [`decl.l:196`](decl.l:196) and `(concat 'array-of- 3)` at [`type.l:50`](type.l:50)
  produce the *same* symbol. Under Common Lisp's upcasing reader they would not, and the
  two files would silently disagree about the identity of array types.

The original Franz Lisp Opus 38 was considered and rejected: it targets vax, tahoe and
68k only, needs hand-written assembly for stack frames, and assumes a 32-bit address
space.

### Two hosts

Three of the 1987 drivers — [`cc.l`](cc.l), [`st.l`](st.l), [`rexpr.l`](rexpr.l) — were
written not for Franz but for **BruceLisp**, the lecturer's own dialect, which never left
the university. [`brucelisp/`](brucelisp/) reconstructs it: a small Franz in K&R C —
about 2,200 lines in thirteen modules (`eval.c`, `read.c`, `print.c`, `alloc.c`, …,
each owning one concern, the whole laid out like a 1984 Unix project, troff man page
included), 121 primitives, shallow binding, no garbage collector, and
interned small fixnums (which [`mkrexpr.l`](mkrexpr.l) turns out to require — it asks
`(eq count 1)` on a computed number).

The point was never nostalgia. Through development the same Lisp sources —
[`lib/franz.l`](lib/franz.l), the [reconstructed framework](framework/), the 1987
coursework — passed the same 175 tests on **two independent interpreters**: brucelisp,
written from scratch, and PC-LISP, a vendored Franz dialect in ANSI C. For a bug in
either interpreter to hide a bug in the sources, it would have had to be reproduced
twice. Several real divergences were caught exactly this way — argument conventions in
`arg`, `boole`'s PDP-10 opcodes, fixnum interning.

Once brucelisp was proven end to end — every suite, the bootstrap fixed point, four
platforms — the second opinion had served its purpose, and PC-LISP was removed from the
tree. Git history keeps the whole interpreter, its provenance notes and the `maknum`
patch; [PORTING.md](PORTING.md) keeps the porting record.

Only what must be in C is in C: `do`, `progn`, `dtpr`, `ncons`, `symbolp` and `terpr`
stay in [`lib/franz.l`](lib/franz.l), host-independent Lisp then and now.

### The reconstructed framework

The lecturer's files — `c.l`, `expr.l`, `stat.l`, `sem2.l`, `asm.l` — were never in this
repository; the drivers load them from absolute paths on a university machine that no
longer exists. [`framework/`](framework/) contains reconstructions of the first four, and
[`lib/franz.l`](lib/franz.l) maps the old paths to them, so the 1987 drivers resolve
unchanged.

They are **not the originals**. They are files that satisfy every constraint the surviving
code imposes — and those constraints are tighter than they look. The `c:statform` and
`c:statsem` tables agree on slot counts across all 13 statement forms; [`msgs`](msgs)
records the parse-node format verbatim; and every branch of `c:exprsem` pins one node
shape of the expression tree. Confidence is high for [`c.l`](framework/c.l) and
[`expr.l`](framework/expr.l), good for [`stat.l`](framework/stat.l) and
[`decl.l`](framework/decl.l), moderate for [`sem2.l`](framework/sem2.l) — whose output
*shape* is invention. [`asm.l`](framework/asm.l) is **not** reconstructed: only three stub
names survive, so writing one would be new design, not recovery.

Every deduction and every place invention was needed is set out in
[`framework/README.md`](framework/README.md).

### It self-hosts

The full circle, run by `make bootstrap`: clang builds the thirteen brucelisp modules →
that interpreter hosts the 1987 compiler compiling each module in turn → the modules are
linked and the **self-compiled interpreter passes all 175 Lisp tests, hosts the compiler
through all 29 compile-and-run tests, and passes the 33 MacLisp-subset tests** →
recompiling every module through it reproduces all 14,238 lines of assembly byte for
byte. Determinism is by construction — labels from a per-compile counter, tables walked
in source order — so the fixed point is exact, and the whole cycle takes seconds.

The multi-module build is honest separate compilation: each `.c` file is its own
translation unit, `bl.h` carries the `extern` declarations, and the system linker joins
thirteen `.s` files — which is why the compiler had to learn C's
declaration-then-definition rule (`extern int bsp;` in the header, `int bsp;` in
`eval.c`).

Getting brucelisp through the compiler required only period-honest changes to the C: no
varargs (hand-rolled number printing), no `jmp_buf` (bare `int` buffers; `setjmp` only in
the ANSI-restricted forms — which are exactly the forms a stack-machine code generator
can honour), member names prefixed V7-style, and the Lisp `nil` spelled `nilo` in C
because the compiler uses its own `nil` to mean "no name here".

### The v7 C library

`make libv7` compiles **the C library of Seventh Edition Unix** — the 1979 Bell Labs
source, vendored from the Henry Spencer tape — with the 1987 compiler, into
[`libv7/libv7.a`](libv7/). Forty-seven of its files build **byte-for-byte as they came
off the tape**: the real `struct _iobuf` stdio with `getc`/`putc` as macros, `_filbuf`
and `_flsbuf`, the 1979 first-fit `malloc` running over an arena, `doscan` parsing
scanf formats, `ecvt` doing decimal conversion by repeated `modf`. A program compiled
with `bin/cc -lv7` gets all of it; the host libc holds only the floor — a dozen fd
system calls (v7's `open` flags are the host's, unchanged) and `modf`/`ldexp`.

The exceptions are exactly the pdp-11 assembly: `doprnt.s` became a C `_doprnt`, and
the printf/scanf entries — which walked the caller's stack on the pdp-11 — instead
name seven integer and seven floating parameters, which is precisely what the two
arm64 register files hold. `sbrk` moves the break through a static arena. Every
departure is marked at the site and catalogued in [`libv7/README`](libv7/README).

Getting the 1979 source through taught the compiler its last K&R lessons: constant
expressions and address constants in initialisers (`&_iob[_NFILE]`), arrays sized by
their initialisers, braces around scalars — and one genuine codegen bug: a cast may
lawfully retype a pointer expression (`(int)(p)|01` is how v7 malloc tags busy
blocks), so pointer arithmetic now carries its element size in the node, where a
retype cannot lose it. The v7 tests run on macOS and all three Linux distros; the
whole library is in the ELF sweep.

### It generates code

[`framework/asm.l`](framework/asm.l) emits **arm64 assembly** for Apple/Mach-O, which
`clang` assembles and links:

```lisp
(c:compile "prog.c" "prog.s")
```
```bash
cc prog.s -o prog && ./prog
```

The 1987 target was a VAX; only three stub names survived (`a:globl`, `a:comm`,
`a:lcomm`), so the generator is new work rather than a reconstruction. Retargeting also
made `int` the machine word — 8 bytes — which is what K&R means by "the natural size of
the machine", and is forced anyway: Tiny C has no `long`, so unless `int` is as wide as a
pointer no program in this language can hold an address.

`make test-cc` compiles seven programs, links them with the system toolchain, runs them
and checks the result. Nothing in that loop trusts the compiler's own account of its
output.

`cfasl` ([`fst.l:176`](fst.l:176)) loaded `clex.o`, a VAX object file, into the running
Lisp; it is stubbed with a diagnostic.

Full detail in [`PORTING.md`](PORTING.md).

### Tests

`make test` runs 175 tests. Beyond the original phases — type interning, both expression
parsers agreeing on the same input, `semp.l`'s coercions — they cover the scanner's
maximal munch and escapes, struct offsets and padding, a complete K&R C function compiled
from source text to semantic form, and error recovery. All pass.

They also **assert the 1987 bugs** listed below, so that a future fix shows up as a
failure rather than passing unnoticed.

## Bugs fixed

Running the code for the first time in 38 years surfaced defects that inspection had
missed. All are now fixed in place, each with a comment at the site, and the test suite
carries a regression for every one. The full table is in
[`framework/README.md`](framework/README.md); the ones that mattered most:

- **Array decay.** [`semp.l`](semp.l) made `int a[10]` decay to `(ptr-to array-of-10 int)`
  — a pointer to the *array* — where C requires a pointer to the element. Subscripting a
  pointer worked; subscripting an array did not, which is why `switch (table[i])` used to
  report "switch expression must be an integer".
- **Subscript scaling.** The index was scaled by `sizeof` the *pointer*, always 4. For a
  `char` array it must be 1.
- **`|.|` and `|->|` were never registered** in `c:semfuncs` ([`fst.l`](fst.l)), so every
  member access called `apply` with `nil`. The handlers existed in [`semp.l`](semp.l) all
  along under exactly the name the table's convention requires.
- **Struct member alignment.** [`decl.l`](decl.l) placed each member *before* aligning, so
  in `struct { int a; char b; int c; }` the third member landed at offset 5 instead of 8.
- **Array dimensions were symbols.** `c:mktype` recorded `array-of-10` as the dimension
  instead of `10`, so `c:sizeof` multiplied by a symbol.
- **`c:enum` lost a token**, discarding its lookahead and pushing back a literal `{` that
  was never in the source — so `enum col x;` mis-parsed.

Plus `c:convint`'s free `right`, `c:funcsem`'s unbound `ftype`, `parseenum` registering
the closing brace as the enum name, two calls to a nonexistent `c:ungetc`, a `mod` by zero
in `c:align`, and three defects in [`fcc.l`](fcc.l).

One change is **not** a bug fix: `constype` used backquote, which PC-LISP's reader lacks,
so [`decl.l`](decl.l) silently stopped loading there and everything below it was left
undefined — which is why the `fcc.l` + `decl.l` stack had never run at all. It is now
`(list nil nil m)`, exactly equivalent given the `rplacd` that follows.

### Left alone

- **`c:function` is still a stub** ([`decl.l`](decl.l)) — function bodies were the next
  assignment. [`framework/stat.l`](framework/stat.l) implements them for the `fst.l` stack.
- **Two `c:findtype` conventions.** [`type.l`](type.l) keys the type tree as
  `(get m 'c:type)`, [`decl.l`](decl.l) as `(get 'c:type m)`. Both are self-consistent —
  alternatives, not defects. Each stack uses one, which is why they cannot be loaded
  together.
- **`c:init` is duplicated** across [`fcc.l`](fcc.l), [`fst.l`](fst.l) and `c.l`.
  `fst.l` is the later and fuller version.

## What is deliberately not here

The circle is closed — source in, running binary out, interpreter self-compiled — so
what remains missing is missing on purpose:

- **general varargs** — the pdp-11 trick (`&arg`, walk upward) cannot survive an ABI
  that splits arguments across two register files, so `varargs.h` stays out and this
  repository's own headers still never declare `printf`. The v7 library's printf and
  scanf families exist under a documented convention instead — seven integer and seven
  floating arguments per call, the register files named in full ([`libv7/README`](libv7/README));
  brucelisp itself still prints numbers by hand.
- **The external struct-by-value ABI** — struct arguments and returns use the internal
  V7 convention; calling an *external* function that takes or returns a struct by value
  would need AAPCS64 aggregate classing for no user in this tree.
- **A garbage collector** — the interpreter exists to run one program whose peak heap a
  modern machine shrugs at; see [`brucelisp/README`](brucelisp/README).
- **An optimizer** — every value round-trips through the stack, nothing lives in a
  register across a statement, and that is exactly why `setjmp` needs no special
  handling and the bootstrap is deterministic.

## Glossary of Franz Lisp primitives

For readers who know Common Lisp but not Franz:

| Franz | Common Lisp | Notes |
|---|---|---|
| `(def f (lambda …))` | `(defun f …)` | |
| `dtpr` | `consp` | "dotted pair" |
| `ncons` | `(list x)` | cons onto `nil` |
| `putprop` | `(setf (get sym ind) val)` | argument order: `(putprop sym val ind)` |
| `concat` | `intern` + `format` | **builds a symbol** from parts |
| `maknum` | — | machine address of an object |
| `add1` / `sub1` | `1+` / `1-` | |
| `lessp` / `greaterp` | `<` / `>` | |
| `add` / `diff` / `product` | `+` / `-` / `*` | |
| `fixp` | `integerp` | |
| `terpr` | `terpri` | |
| `cfasl` | — | load a compiled C object file |
| `progv` | `progv` | Franz evaluates *both* list arguments (see [`bl0`](bl0)) |

---

## Version history

Every stage below was gated the same way: suites of executed binaries, never
inspection. Hashes are the merge points in `git log`.

**1987 — the coursework.** The front end as submitted: declaration parser,
expression parsers, semantic analyser, drivers for two Lisp dialects, and the
lecturer's bulletin-board postings. Preserved in `b3bd639` with its VAX
artifacts intact (`echo.s`, [`msgs`](msgs), [`bl0`](bl0)).

**Running again** (`1e8c66f`..`902b966`). PC-LISP vendored as a Franz host;
[`lib/franz.l`](lib/franz.l) reinstates the missing Franz primitives; the 1987
sources load and run unmodified.

**Reconstruction** (`b897636`..`2b8c28b`). The lecturer's never-present framework
files — scanner, expression parser, statement parser, semantics — rebuilt from
the constraints the surviving code imposes; the 175-test suite pins them down.
Genuine 1987 bugs fixed, each commented at the site.

**A second opinion** (`1bdc838`..`5a801a3`). BruceLisp reconstructed from scratch
in K&R C. The same sources now pass the same tests on two independent
interpreters; the disagreements (`arg`, `boole`, fixnum interning) were all real
bugs in one of them.

**Code generation** (`caff5a2`). [`framework/asm.l`](framework/asm.l)
written new — three stub names were all that survived — targeting arm64/Mach-O:
accumulator plus stack, nothing in registers across a statement. First executed
binaries; the compile-and-run suite starts.

**One source, two compilers** (`b1db8d4`). This repository's own K&R
[`include/`](include/) headers, the v7-flavoured [`bin/cc`](bin/cc) driver, and
the interpreter reworked until clang and the 1987 compiler accept the same C.

**Self-hosting** (`ca2e793`..`e304a98`). The remaining gaps the interpreter's own
source needed — ternary, the 32/64-bit libc boundary, `goto`, local initialisers
— then the bootstrap: the compiler builds its own interpreter, the result passes
every suite, and recompiling through it is byte-identical.

**Linux** (`2a9cab6`..`fc0f091`). Same ABI, different spelling: ELF sections, GOT
relocations, `.comm` alignment conventions. Proven on real arm64 VMs — Debian,
Ubuntu, musl Alpine — same fixed point on all three.

**Full K&R 1978** (`d06c691`..`f37646b`). Floating point with constants carried
as text so the compiler never computes a float; real `unsigned`; `short`;
bitfields (`sbfx`/`bfi`); decay in every rvalue context; `sizeof` of expressions;
twelve-plus arguments.

**The V7 profile** (`da9465a`..`dd9095c`). Struct assignment, then struct
arguments and returns by value the way pcc did them — callee copies, static
return buffer, faithfully non-reentrant. Plus the MacLisp-flavoured subset:
read-time backquote, `*catch`/`*throw`.

**A 1984 project** (`9a4c564`..`8cd7c31`). The toolchain learns separate
compilation — per-file translation units, declaration-then-definition — and the
interpreter is restructured into thirteen modules with a Makefile, plain-text
README and man page, laid out the way a Unix programmer would have done it the
year the course's VAX was new. The bootstrap now proves multi-file compilation.

**Sole host** (`2a4a5f4`). brucelisp proven end to end on four platforms;
PC-LISP retired to git history. 88 files, one interpreter, one compiler, and a
fixed point.

**The 1979 C library.** The v7 libc vendored from the Henry Spencer tape and
compiled — 47 files byte-for-byte, stdio and malloc and doscan among them — by
the 1987 compiler; the pdp-11 assembly corners (doprnt, the printf entries,
sbrk) rewritten in period C under a documented register-file convention. The
last compiler lessons: initialiser address constants, arrays sized by their
initialisers, and pointer arithmetic that survives a retyping cast. Verified
by executed binaries on macOS and three Linux distros.

## Licence

No licence specified. Coursework from 1987, preserved as-is.
