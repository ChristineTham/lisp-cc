# How a 1987 assignment became a self-hosting compiler

This repository began as coursework for *Compiler Techniques* (Computer Science
Honours, University of Sydney, 1987): a Tiny C compiler front end written in
**Franz Lisp** on a VAX running BSD Unix. Thirty-eight years later the same
sources — grown, debugged, and completed — are a full **K&R C compiler** that
generates arm64 code, hosted by a reconstruction of the lecturer's own Lisp,
compiling the real **Unix V7 C library** and its own interpreter to a
byte-identical fixed point.

This file is the story. The [README](README.md) describes only what the
repository is today.

- [1987: the course](#1987-the-course)
- [The bulletin board](#the-bulletin-board)
- [What was submitted](#what-was-submitted)
- [How it was originally run](#how-it-was-originally-run)
- [The 1987 design](#the-1987-design)
- [2026: running it again](#2026-running-it-again)
- [Bugs found after 38 years](#bugs-found-after-38-years)
- [Two hosts, one truth](#two-hosts-one-truth)
- [The compiler, then and now](#the-compiler-then-and-now)
- [Milestones](#milestones)
- [Glossary of Franz Lisp primitives](#glossary-of-franz-lisp-primitives)

## 1987: the course

The course was taught around a **shared compiler framework**. The lecturer —
posting as `brucee` — supplied the lexer, the expression parser, the statement
parser and the code generator; students wrote and swapped in individual phases.
The target machine was the department VAX, and [`echo.s`](echo.s) — a
hand-written VAX-11 assembly `echo(1)`, register-save mask and all — survives
as the warm-up exercise that established the calling convention. The original
two-rule Makefile that built it is preserved as a comment in the current
[`Makefile`](Makefile).

Two Lisp dialects were in play, and the coursework carries interface files for
both:

| Dialect | Interface files | Notes |
|---|---|---|
| **Franz Lisp** | [`frexpr.l`](frexpr.l), [`fcc.l`](fcc.l), [`fst.l`](fst.l) | Berkeley's VAX Lisp; the production dialect |
| **BruceLisp** | [`rexpr.l`](rexpr.l), [`cc.l`](cc.l), [`st.l`](st.l) | The lecturer's own Lisp, tracking Franz semantics |

BruceLisp never left the university; no copy is known to exist. The
[`brucelisp/`](brucelisp/) directory of this repository is a from-scratch
reconstruction of it — see [Two hosts](#two-hosts-one-truth).

## The bulletin board

The [`msgs`](msgs) and [`bl0`](bl0) files are archived bulletin-board postings
announcing BruceLisp updates — the only surviving record of how the two
dialects were kept in sync. From `msgs`, 21 July 1987:

> `(dtpr l)` is the franzish `(lisp l)` or `(consp l)`.
> Introducing `c:typebool`, `c:typeftnretint`, `c:typeptrtochar`
> which are distinguished types (see `c:init` in `c.l`).
> `expr.l` has been changed to declare undefined idents which
> are followed by a '(' as:
>
> ```
> `(var extern ,c:typeftnretint)
> ```
>
> on indicator `c:global`. `c:nullstat` has been added to `stat.l`
> for the benefit of the `c:statform` of `|;|` […] The
> parse form for a null statement is now:
>
> ```
> `(|;| ,c:filename ,c:lineno nil)
> ```
>
> but who cares?

Every clause of that posting later became a load-bearing constraint on the
[reconstruction](framework/README.md): it fixes the implicit-declaration rule,
the distinguished-type names, and the parse-node format `(head file line …)`
verbatim.

From [`bl0`](bl0), 29 July 1987 — a Franz quirk found by this repository's
author, acknowledged by the lecturer:

> Another franz suprise (thanks christie). Apparently `progv` is a
> strangish animal which evaluates its first two arguments […]
>
> ```
> (progv '(i j) '(1 2) (+ i j))
> ```
>
> evaluates to 3. BruceLisp now does this, too. And you thought
> `do` was weird.

The same posting ends with a worked trace of the semantic analyser:

```
-> (cx "char c; int i; c += i;")
(|+=| c i)
(nil charassop (int) |+=| (local (char) c) (local (int) i))
```

Today, `(c:exprsem '(|+=| c i))` in `make repl` reproduces that output byte
for byte — it is one of the 175 tests.

## What was submitted

The 1987 tree, preserved exactly in the first commit (`b3bd639`): 1,371 lines
of Lisp, of which about 920 are the compiler proper —

| File | Lines | What it is |
|---|---:|---|
| [`decl.l`](decl.l) | 396 | Declaration parser: storage classes, `struct`/`union`/`enum` elaboration, type-modifier lists, `sizeof`, alignment |
| [`semp.l`](semp.l) | 306 | Semantic analyser: type checking, coercion insertion, L-value validation |
| [`mkrexpr.l`](mkrexpr.l) | 91 | Recursive-descent expression parser **generator** — it writes the parser as Lisp source and `eval`s it |
| [`pexpr.l`](pexpr.l) | 69 | Operator-precedence expression parser — 30 lines of loop replace twelve generated functions |
| [`type.l`](type.l) | 58 | Distinguished (hash-consed) types: type equality is pointer equality |

plus the drivers and harnesses for both dialects, and
[`franz.l`](franz.l) — six lines defining `listp` in terms of `dtpr`.

The two expression parsers are the point of Assignment 1: two techniques on
one grammar. `mkrexpr` takes the precedence table and *generates* twelve
functions `expr`, `expr1` … `expr11` from two prototype bodies; `pexpr` does
the same job with an explicit operator stack and precedences on property
lists.

What it compiled was **Tiny C**: `char`/`int`/`void`, pointers, arrays,
structs, unions, enums, the full binary-operator ladder — but no floating
point, no `long`/`short`/`unsigned`, no `goto`, no ternary, no bitfields.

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

The framework files these drivers load — `c.l`, `expr.l`, `stat.l`, `sem2.l`,
`asm.l` — lived at absolute paths on the university machine
(`/user1/staff/john/ct/`, `/user1/other/brucee/lib/lisp/`) and were never in
the student's tree. The paths are still in [`fst.l`](fst.l), and
[`lib/franz.l`](lib/franz.l) now aliases them to the
[reconstructions](framework/).

## The 1987 design

Three ideas from the coursework still carry the whole system:

**Distinguished types** ([`type.l`](type.l)). Types are interned in binary
search trees keyed by machine address (`maknum`), so type equality is `eq` —
pointer equality — and a type is a list readable left to right:
`(array-of-10 ptr-to int)` is `int *[10]`.

**The symbol table is the symbol.** A C identifier is a Lisp symbol; its
declaration lives on its property list under `c:global`, `c:local`, `c:arg`
or `c:member`. Token classification uses the same trick in reverse — sets as
property lists, O(1) membership, no hash tables anywhere.

**Table-driven everything.** Operators map to semantic handlers through the
`c:semfunc` property; statement forms and their checkers live in parallel
tables (`c:statform`, `c:statsem`); the expression grammar is one precedence
table that both parsers consume. Growing the compiler from Tiny C to full K&R
was mostly growing the tables.

Semantic forms make every implicit conversion explicit — the shape the
lecturer's `bl0` posting fixed in 1987:

```
( <lvalue-p> <operation> <type> . <operands> )
(nil charassop (int) |+=| (local (char) c) (local (int) i))
```

## 2026: running it again

The revival had one rule, set early and never broken: **bring the
interpreter to the compiler, not the compiler to a modern Lisp.** The 1987
sources run as written — dynamically scoped, package-less, case-preserving.
The only edits to 1987 files are bug fixes and marked `EXTENSION` blocks.

The stages, each gated by suites of executed binaries (details under
[Milestones](#milestones)):

1. **PC-LISP vendored** as a first Franz-dialect host; the sources load.
2. **The framework reconstructed** from the constraints the surviving code
   imposes ([`framework/`](framework/)) — and the missing `asm.l` written
   new, targeting arm64 instead of the VAX.
3. **BruceLisp reconstructed** ([`brucelisp/`](brucelisp/)) and proven
   against PC-LISP — two independent interpreters, one test suite.
4. **Code generation**: executed binaries, then Linux/ELF alongside Mach-O.
5. **Full K&R 1978**: floating point, `unsigned`, `short`, bitfields, decay,
   `sizeof(expr)`, many-argument calls — then the **V7 profile**: struct
   assignment, struct arguments and returns by value, pcc-style.
6. **Self-hosting**: the compiler compiles its own interpreter,
   byte-identical on recompilation. PC-LISP retired.
7. **The Unix V7 C library** ([`libv7/`](libv7/)) vendored from the Henry
   Spencer tape and compiled — 47 files byte-for-byte as they came off the
   tape — then brucelisp itself rebuilt against it, so the bootstrap now
   compiles library and interpreter both.

## Bugs found after 38 years

Running the code for the first time since 1987 surfaced defects that
inspection had missed. All are fixed in place, each with a comment at the
site and a regression test. The ones that mattered most:

- **Array decay.** `semp.l` made `int a[10]` decay to a pointer to the
  *array* where C requires a pointer to the element — `switch (table[i])`
  reported "switch expression must be an integer".
- **Subscript scaling** used `sizeof` the pointer (always 4 on the VAX)
  instead of the element.
- **`|.|` and `|->|` were never registered** in the semantic dispatch table,
  so every member access called `apply` with `nil`. The handlers had existed
  all along.
- **Struct member alignment** happened after placement instead of before, so
  `struct { int a; char b; int c; }` put `c` at offset 5.
- **Array dimensions were recorded as symbols** (`array-of-10` instead of
  `10`), so `c:sizeof` multiplied by a symbol.
- **`c:enum` lost a token**, pushing back a `{` that was never in the source.

Plus a free variable in `c:convint`, an unbound `ftype` in `c:funcsem`,
`parseenum` registering the closing brace as the enum name, two calls to a
nonexistent `c:ungetc`, a `mod` by zero in `c:align`, and three defects in
`fcc.l`. One change is *not* a bug fix: `constype` used backquote, which the
first host's reader could not parse — `decl.l` had silently stopped loading
at that line, which is why the declaration-parser stack had never run at all.

The test suite asserts several of these fixes *and* the original behaviours
around them, so a regression shows up as a failure rather than passing
unnoticed.

## Two hosts, one truth

Three of the 1987 drivers were written for **BruceLisp**, the lecturer's own
dialect. [`brucelisp/`](brucelisp/) reconstructs it from what the postings
prove and the sources demand: about 2,200 lines of K&R C in thirteen modules,
121 primitives, shallow binding, interned small fixnums (which
[`mkrexpr.l`](mkrexpr.l) turns out to require — it asks `(eq count 1)` of a
computed number), and no garbage collector — it exists to run one compiler
whose peak heap a modern machine shrugs at.

Through development the same Lisp sources passed the same 175 tests on **two
independent interpreters** — brucelisp, written from scratch, and PC-LISP, a
vendored Franz dialect in ANSI C. For a bug in either interpreter to hide a
bug in the sources, it would have had to be reproduced twice. Real
divergences were caught exactly this way: the argument conventions of `arg`,
`boole`'s PDP-10 opcode numbering, fixnum interning.

Once brucelisp was proven end to end — every suite, the bootstrap fixed
point, four platforms — the second opinion had served its purpose and
PC-LISP was removed. Git history keeps the whole interpreter;
[PORTING.md](PORTING.md) keeps the porting record, in the present tense it
was written in.

## The compiler, then and now

The 1987 submission was a *front end* for a *subset* of C, resting on a
framework that is lost. Today the same code is a whole compiler. Where the
lines came from:

| Component | 1987 | today | what happened |
|---|---:|---:|---|
| [`decl.l`](decl.l) — declarations | 396 | 402 | bug fixes only; the 1987 parser was essentially complete |
| [`semp.l`](semp.l) — expression semantics | 306 | 604 | doubled by the K&R extensions: floating point, unsigned, bitfields, struct values, pointer-node scaling |
| [`type.l`](type.l), [`mkrexpr.l`](mkrexpr.l), [`pexpr.l`](pexpr.l) | 218 | 218 | untouched |
| [`fst.l`](fst.l) — tables and driver | 189 | 195 | `float`/`double`/`unsigned`/`short`, `goto`, `?:` added to the tables |
| [`framework/`](framework/) — scanner, expression and statement parsers, statement semantics | — | 2,215 | reconstructed from the constraints the coursework imposes |
| [`framework/asm.l`](framework/asm.l) — arm64 code generator | — | 1,470 | written new; only three stub names survived 1987 |
| **compiler total** | **≈ 1,100** | **≈ 5,100** | |

And around the compiler:

| Component | lines | language |
|---|---:|---|
| [`brucelisp/`](brucelisp/) — the interpreter | 2,170 | K&R C |
| [`libv7/`](libv7/) — the V7 C library | 2,429 | K&R C (mostly 1979 Bell Labs) |
| [`lib/`](lib/) — Franz prelude, MacLisp layer | 431 | Lisp |
| test suites | 734 lines + 34 C programs | |

The compiler is roughly **4.6× its 1987 size** and does incomparably more:
then, Tiny C source → semantic forms, on a lost framework; now, full K&R 1978
with the V7 extensions → running arm64 binaries on macOS and Linux, compiling
the 1979 Unix C library and its own interpreter to a byte-identical fixed
point.

## Milestones

Every stage was gated the same way: suites of executed binaries, never
inspection. Hashes are the merge points in `git log`.

**1987 — the coursework.** The front end as submitted, preserved in
`b3bd639` with its VAX artifacts intact (`echo.s`, [`msgs`](msgs),
[`bl0`](bl0)).

**Running again** (`1e8c66f`..`902b966`). PC-LISP vendored as a Franz host;
[`lib/franz.l`](lib/franz.l) reinstates the missing Franz primitives; the
1987 sources load and run unmodified.

**Reconstruction** (`b897636`..`2b8c28b`). The lecturer's never-present
framework files rebuilt from the constraints the surviving code imposes; the
175-test suite pins them down. Genuine 1987 bugs fixed, each commented at
the site.

**A second opinion** (`1bdc838`..`5a801a3`). BruceLisp reconstructed from
scratch in K&R C. The same sources pass the same tests on two independent
interpreters; the disagreements were all real bugs in one of them.

**Code generation** (`caff5a2`). [`framework/asm.l`](framework/asm.l) written
new — targeting arm64/Mach-O: accumulator plus stack, nothing in registers
across a statement. First executed binaries.

**One source, two compilers** (`b1db8d4`). The repository's own K&R
[`include/`](include/) headers, the v7-flavoured [`bin/cc`](bin/cc) driver,
and the interpreter reworked until clang and the 1987 compiler accept the
same C.

**Self-hosting** (`ca2e793`..`e304a98`). Ternary, the 32/64-bit libc
boundary, `goto`, local initialisers — then the bootstrap: the compiler
builds its own interpreter, the result passes every suite, and recompiling
through it is byte-identical.

**Linux** (`2a9cab6`..`fc0f091`). Same ABI, different spelling: ELF sections,
GOT relocations, `.comm` conventions. Proven on real arm64 VMs — Debian,
Ubuntu, musl Alpine — same fixed point on all three.

**Full K&R 1978** (`d06c691`..`f37646b`). Floating point with constants
carried as text so the compiler never computes a float; real `unsigned`;
`short`; bitfields; decay in every rvalue context; `sizeof` of expressions;
twelve-plus arguments.

**The V7 profile** (`da9465a`..`dd9095c`). Struct assignment, then struct
arguments and returns by value the way pcc did them — callee copies, static
return buffer, faithfully non-reentrant. Plus the MacLisp-flavoured subset:
read-time backquote, `*catch`/`*throw`.

**A 1984 project** (`9a4c564`..`8cd7c31`). Separate compilation — per-file
translation units, declaration-then-definition — and the interpreter
restructured into thirteen modules with a Makefile, plain-text README and
man page.

**Sole host** (`2a4a5f4`). brucelisp proven end to end on four platforms;
PC-LISP retired to git history.

**The 1979 C library** (`4e2178f`..`7753b79`). The V7 libc vendored from the
Henry Spencer tape and compiled — 47 files byte-for-byte — by the 1987
compiler; the pdp-11 assembly corners (doprnt, the printf entries, sbrk)
rewritten in period C under a documented register-file convention.

**The world bootstrap.** brucelisp itself rebuilt against the V7 library —
`fprintf` and `atol` where hand-rolled printers had been — and the bootstrap
widened to compile the whole world: every module of the library and the
interpreter, twice, to one byte-identical fixed point. Two period lessons
were paid for on the way. A Lisp with no collector asking `malloc` for every
cons makes v7's first-fit allocator walk its whole arena once per cell — the
first world bootstrap ran seventy-four minutes before cells were batched a
page at a time, BIBOP style, the way Franz carved its own heap. And the cell
pool's `static` locals exposed that the compiler had been giving block-scope
statics a frame slot; they now live in `.bss` under hidden `fn.name` symbols,
which also quietly fixed the dangling buffer v7's own `_filbuf` had been
handed all along.

**The v7 commands.** Twenty-six user commands off the same tape —
grep, sort, diff, od, cal, units, tsort, cb, deroff and the rest —
compiled against the 1979 library and run, judged by fixed
expectations and by oracles: sort against the host's sort over two
thousand keys, diff -e replayed through ed. Twenty-two build from
verbatim source; four carry marked adaptations where they touched
fstat, signal or exec. They taught the compiler its final K&R
lessons — array parameters adjust to pointers, enums are integral,
member names may be shared between structs, unsigned short is a base
type, a goto label may lean on default:, and main's return flushes
stdio through exit, exactly what crt0 did.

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
