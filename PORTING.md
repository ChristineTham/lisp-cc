# Porting notes

How the 1987 Franz Lisp sources were made to run again, what had to be
supplied, and what still cannot work.

The short version: everything needed to *run* the 1987 sources lives in
[`lib/franz.l`](lib/franz.l), one added C builtin, and the reconstructions in
[`framework/`](framework/). The sources themselves were then edited only to
fix genuine defects — see [Bugs fixed](#bugs-fixed-in-the-1987-sources).

---

## Approach

Rather than translate the compiler to a modern Lisp, the *interpreter* was
brought to the compiler — twice. First **PC-LISP**, a Franz Lisp dialect
that builds on current Linux, macOS and Windows, was vendored under
`interp/` (its `PROVENANCE.md` recorded why that choice and not the
original Franz Lisp Opus 38, which targets vax, tahoe and 68k only). Then
[`brucelisp/`](brucelisp/) was written from scratch, and once it was proven
end to end — every suite, the bootstrap fixed point, four platforms —
PC-LISP had done its job and was removed. Git history keeps all of it;
this file keeps the porting record, so the PC-LISP observations below are
in the present tense they were written in.

Nothing was rewritten to suit either host: the only edits to 1987 files are
bug fixes, each commented at the site, plus one backquote that PC-LISP's
reader cannot parse.

## What PC-LISP already provides

*(The record of probing the first host. Every property in this table was
then matched by brucelisp, which is what made it a genuine second
opinion.)*

These were verified by probing the interpreter, not assumed. The ones that
would have been fatal if missing:

| Requirement | Status | Why it matters |
|---|---|---|
| Dynamic scoping | works | `c:declare` reads `c:where`, bound by its caller `c:decl` ([decl.l:116](decl.l:116)). Pervasive — `aggtype`, `c:args`, `c:offset`, `lev`/`maxl`/`syms` in [mkrexpr.l](mkrexpr.l) all rely on it |
| `\|vertical bar\|` symbols | works | `\|+=\|`, `\|c:[sem\|`, the whole operator vocabulary |
| Symbol property lists | works | The symbol table *is* the symbol; `putprop`/`get` carry every declaration |
| `prog` / `go` / `return` | works | Every parser is written in this style |
| `(macro (form) ...)` | works | Macro receives the whole call form, Franz convention |
| `concat` building symbols | works | `(concat 'c: aggtype 'elab)` → `c:structelab` |

Two properties of PC-LISP remove problems that a Common Lisp port would
have had to solve:

- **No package system.** In Common Lisp `c:decl` reads as package `C`,
  external symbol `DECL`, and `'c:` — used as a value at
  [decl.l:279](decl.l:279) and [decl.l:320](decl.l:320) — is a read error.
  Here `c:` is an ordinary symbol character and all ~120 names read as
  written.
- **Case is preserved.** `(concat "array-of-" 3)` at
  [decl.l:196](decl.l:196) and `(concat 'array-of- 3)` at
  [type.l:50](type.l:50) produce the *same* symbol. Under Common Lisp's
  upcasing reader they would not, and the two files would silently disagree
  about the identity of array types.

## What had to be supplied

Everything below is a genuine Franz Lisp primitive that PC-LISP omits,
reinstated in [`lib/franz.l`](lib/franz.l). Nothing here is new invention.

| Missing | Supplied as | Notes |
|---|---|---|
| `do` | macro | The Franz/MacLisp iteration form. Used 28 times across these sources |
| `progn` | macro | Load-bearing: [mkrexpr.l:59](mkrexpr.l:59) returns `(progn (def expr ...) ...)` for `eval` |
| `dtpr` | function | "Dotted pair". Distinct from PC-LISP's `listp`, which is also true of `nil` |
| `ncons` | function | `(cons x nil)` |
| `symbolp` | function | PC-LISP has `type` but no `symbolp` |
| `terpr` / `terpri` | function | Neither spelling exists |
| `defprop` | nlambda | Non-evaluating `putprop`; provided for completeness |
| `maknum` | **C builtin** | See below |
| `load` | function | See below |

The `c[ad]+r` family (`caar`, `cadddr`, `cddar` …) *is* present — it is
handled dynamically by `iscadar()` rather than registered as individual
builtins, so it does not show up in a `getd` probe.

### `do`

Two subtleties, both exercised by the test suite:

- **Parallel binding.** Inits are evaluated before any variable is bound.
  Obtained by expanding to an immediate lambda application, since arguments
  are evaluated before binding.
- **Parallel stepping.** A step form must see the *previous* value of every
  other loop variable. [decl.l:189](decl.l:189) depends on this:

  ```lisp
  (do ((x b (c:findtype z x)) (y m) (z (car m) (car y))) ...)
  ```

  where `x`'s step reads `z` and `z`'s step reads `y`. Implemented with a
  second lambda over gensym temporaries. The `do-parallel-step` test asserts
  a swap returns `(2 1)`; sequential stepping yields `(2 2)`.

### `maknum`

Added to PC-LISP as a C builtin rather than shimmed, because it returns an
object's machine address and cannot be written in Lisp (brucelisp simply
has it). The vendored implementation and the GC-stability argument are in
git history with the rest of `interp/`.

### `load`

PC-LISP's built-in `load` already retries a `.l` suffix, so `(load 'decl)`
would find `decl.l` unaided. It was replaced for a different reason: **a
load of a missing file raises an error, which aborts the rest of the
enclosing file.**

Every original driver opens by loading the lecturer's framework from an
absolute path on a 1987 university machine:

```lisp
(load '/user1/staff/john/ct/c)      ; fst.l:159, fcc.l:1, frexpr.l:15
```

With the built-in `load`, [fst.l](fst.l) stops at line 159 and none of the
token tables, precedence tables or `c:init` are ever defined. The
replacement reports and skips a missing file, so the rest of the driver
still runs and everything that *is* present comes up.

It is written out longhand (open, `read`, `eval`, `close`) rather than
wrapping the builtin, because `(getd 'load)` on a PC-LISP builtin returns
the marker `binary` rather than anything callable.

## A PC-LISP scanner quirk to know about

**An unescaped `|` inside a double-quoted string terminates the string.**
PC-LISP's scanner treats `|` as a symbol delimiter without first checking
whether it is inside a string literal, so

```lisp
(princ "has |bars| in it")
```

silently truncates and then tries to evaluate `bars` as a variable. Write
`\|` instead:

```lisp
(princ "has \|bars\| in it")
```

None of the 1987 sources are affected — none of their string literals
contains a vertical bar — but anything newly written for this repository
must take care, since the operator vocabulary is full of names like `|+=|`.

## The missing course framework

The lecturer's files — `c.l`, `expr.l`, `stat.l`, `sem2.l`, `asm.l` — are not
in this repository. Reconstructions of the first four live in
[`framework/`](framework/), and [`lib/franz.l`](lib/franz.l) maps the 1987
absolute paths to them, so the original drivers resolve unchanged.

They are **not the originals**: they are files satisfying every constraint the
surviving code imposes. Confidence ranges from high (`c.l`, `expr.l`, whose
interfaces and output formats are pinned by dozens of call sites) to moderate
(`sem2.l`, whose output *shape* is invention). `asm.l` is not reconstructed at
all — only three stub names survive. The evidence for each decision, and every
place invention was needed, is set out in
[`framework/README.md`](framework/README.md).

With them in place the compiler runs K&R C end to end: source → tokens →
parse tree → typed semantic form → **arm64 assembly** ([`framework/asm.l`](framework/asm.l),
new work — see the README's self-hosting section for how far that now goes).

## What still cannot work

| | |
|---|---|
| `cfasl` | Loaded a compiled C object into the running Lisp. [fst.l:176](fst.l:176) used it for `clex.o`, the lex-generated Tiny C scanner — a VAX object file not in this repository. Stubbed with a diagnostic |
| `fork` / `wait` | Used only by `startcc` in [fst.l:172](fst.l:172). Stubbed |
| the original `asm.l` | The VAX generator is not reconstructible — three stub names survive. [`framework/asm.l`](framework/asm.l) is a new arm64 generator in its place |

## The K&R extensions

The compiler grew from Tiny C to **K&R 1978 plus the V7 struct-assignment extension**,
every step demanded by real code and marked EXTENSION at the site:

- **floating point** — all arithmetic in double, K&R style; `float` is a storage width
  (`rfloat` widens on read, `lfloat` narrows on store); constants travel as *text* from
  scanner to a `.double` literal pool the assembler parses, so the compiler never
  computes with floats and the Lisp hosts need no flonums; AAPCS64 register classing on
  both sides of every call
- **unsigned** — a real type: udiv/lsr, `b.lo`-family comparisons, the K&R rule that a
  signed operand meeting an unsigned one goes unsigned, ucvtf widening
- **short** — 16-bit storage, ldrsh/strh, promoting to int on every read
- **bitfields** — LSB-first packing into 8-byte containers, `sbfx` read, `bfi`
  read-modify-write, `:0` and unnamed padding, signed fields, address-of impossible by
  construction
- **initialised data, the full K&R rules** — constant expressions folded at file
  scope (`_U|_L`, `(1<<4)|2`), address constants (`buf`, `&_iob[_NFILE]`, emitted as
  `.quad sym+off`), arrays sized by their initialisers (`char _ctype_[] = {...}`),
  partial initialisation zero-filled, braces around scalars — everything v7's
  `data.c` and `ctype_.c` write
- **the v7-command idioms** — array parameters adjust to pointers (`char
  *argv[]` then `argv++`); enum values are integral in comparison and
  assignment; one name may be a member of any number of aggregates; the
  two-token base `unsigned short` (folded by the scanner, zero-extending on
  read); K&R's int/pointer interchange both ways; `sizeof(x)` keeps x's
  declared type; a char array takes a braced string initialiser; a goto
  label may sit against `default:`; local names are function-flat, a
  same-type redeclaration sharing its slot; `main` returns through `exit`
- **block-scope `static`** — a file-scope object with a hidden name (`fn.name`
  in `.bss`), reached through the scope's own entry; frame layout skips it and
  the value persists across calls, which v7's `_filbuf` buffer and the
  interpreter's cell pool both rely on
- **pointer arithmetic that survives a cast** — `ptradd`/`ptrsub`/`ptrdiff` carry
  their element size inside the node, because `(int)(p)|01` (v7 malloc's busy tag)
  lawfully retypes the expression after semantics and before code generation
- **struct assignment** (V7, not K&R-1978) — unrolled block copy
- **struct arguments and returns** (V7, not K&R-1978) — by value, the V7 way: an
  aggregate value travels as its address; the *callee* copies the argument into its
  own frame, so mutations stay local; a struct return lands in a per-function static
  buffer `fn.rv` — faithfully non-reentrant, exactly as pcc did it.  Internal ABI
  only: calling an *external* function that takes or returns a struct by value is
  not supported (nothing in this repository does)
- **decay everywhere** — arrays become pointers in every rvalue context, so member
  arrays pass to functions and `grid[i][j]` subscripts through
- `long`/`signed` folded to the 8-byte `int` in the scanner; `sizeof` of arbitrary
  expressions; twelve-plus arguments (stack-passed beyond eight per class); calls
  through function pointers including `(*p->f)()`; initialised data walked against
  ordered member lists; the conditional operator; `goto`; local initialisers; relational
  pointer comparison; chained `case` labels; `static` linkage; block-scope `extern`; and
  the 32/64-bit libc boundary (`sxtw` after a named list of 32-bit-returning externals —
  `setjmp` proves the scheme, since both of its returns land on the fix-up instruction)

Deliberately absent: **varargs** (Apple arm64 passes them on the stack; the headers
simply never declare `printf`), struct passing/return *by value* (assignment only — even
V7 wobbled here), and `#include` of *system* headers — those are ANSI and no K&R
compiler can read them, which is why [`include/`](include/) exists.

## What runs

```bash
make test
```

175 tests, all passing. They cover:

- the reconstructed scanner: maximal munch, octal/hex/suffixed integers,
  character escapes, `/* */` comments (and that `//` is *not* one, per K&R)
- the reconstructed expression parser: precedence, associativity, the
  distinguished unary spellings, casts, `sizeof`, calls, K&R implicit
  declaration
- the reconstructed statement parser: every `c:statform` shape
- declarations: struct offsets and padding, unions, enums, typedefs, arrays,
  function types
- a full K&R C function compiled from source text to typed semantic form
- error detection and recovery, including that the compiler survives a bad
  definition and carries on

and, from before the reconstruction:

- the reinstated Franz primitives, including `do`'s parallel semantics
- [`fst.l`](fst.l) loading and `c:init` building every token, precedence and
  semantic dispatch table
- [`type.l`](type.l) — distinguished types interning correctly, so that
  `eq` is type equality
- [`mkrexpr.l`](mkrexpr.l) — generating a 12-level recursive descent parser
  and *running* it, with correct precedence and associativity
- [`pexpr.l`](pexpr.l) — the operator-precedence parser, and a check that
  **both parsers produce the same tree** for the same input, which was the
  point of Assignment 1
- [`semp.l`](semp.l) — semantic analysis, including implicit coercions

The `bl0-1987-trace` test reproduces the trace the lecturer posted to the
course bulletin board in July 1987 ([`bl0`](bl0)):

```
-> (cx "char c; int i; c += i;")
(|+=| c i)
(nil charassop (int) |+=| (local (char) c) (local (int) i))
```

`(c:exprsem '(|+=| c i))` returns that list exactly.

## Bugs fixed in the 1987 sources

Every defect found is now fixed in place, with a comment at the site recording
what was wrong, and a regression test for each. The full table is in
[`framework/README.md`](framework/README.md). Summary:

**Found only by running the code** — invisible to inspection:

- **Array decay** ([semp.l](semp.l) `c:identsem`) produced a pointer to the array
  rather than to its element, so arrays could not be subscripted.
- **Subscript scaling** (`|c:[sem|`) used the size of the pointer, always 4,
  rather than of the element.
- **`|.|` and `|->|` were absent from `c:semfuncs`** ([fst.l](fst.l)), so every
  member access reached `apply` with `nil`.
- **Struct members were placed before being aligned** ([decl.l](decl.l)
  `c:declare`), putting an `int` after a `char` at offset 5 instead of 8; union
  members took a running offset instead of starting at 0.
- **Array dimensions were recorded as symbols** (`c:mktype`) — `array-of-10`
  instead of `10` — so `c:sizeof` multiplied by a symbol.
- **`c:enum` discarded its lookahead token** and pushed back a literal `{` that
  was never in the source, mis-parsing every tagged enum reference.
- **`c:align` divided by zero** for an aggregate with no members.
- **`fcc.l`** assigned an unbound `p` in `c:init`, and its `c:statsems` carried a
  stray literal `while` in the `do` entry and a bare `nil` where `case` needs a
  checker. `fst.l` had already corrected all three.

**Visible by inspection:**

- **`c:convint`** ([semp.l](semp.l)) read the free variable `right` where it meant
  its own parameter `expr`. It worked only when the caller happened to have a
  binding of that name in scope, as `c:compsem` does.
- **`c:funcsem`** assigned `ftype` without binding it, leaking a global.
- **`parseenum`** ([decl.l](decl.l)) reported and registered the free `c` — the
  closing `}` — where it meant `name`.
- **`c:ungetc`** was called at two sites and does not exist; every other call
  spells it `c:unget`.

### One change that is not a bug fix

`constype` ([decl.l](decl.l)) used backquote. PC-LISP has no backquote reader
macro, so the form failed to read and **`decl.l` stopped loading at that point**,
leaving `c:mktype`, `c:enum`, `c:agg`, `parseagg` and `c:sizeof` undefined. That is
why the `fcc.l` + `decl.l` stack had never run. It is now `(list nil nil m)`, which
the following `rplacd` makes exactly equivalent. This is the only backquote in the
repository; if more appear, install a reader macro with `setsyntax`.

### Deliberately left alone

- **`c:function` is a stub** ([decl.l](decl.l)) — not a bug, function bodies were
  the next assignment. [framework/stat.l](framework/stat.l) implements them.
- **Two `c:findtype` conventions.** [type.l](type.l) keys the tree as
  `(get m 'c:type)`, [decl.l](decl.l) as `(get 'c:type m)`. Both are
  self-consistent alternatives; each stack uses one, which is why they cannot be
  loaded together.
- **`c:init` is duplicated** across [fcc.l](fcc.l), [fst.l](fst.l) and `c.l`.
