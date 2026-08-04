# brucelisp

A small Franz Lisp in K&R C — enough to run the Tiny C compiler in this
repository, and nothing more. **The compiler returns the favour:** `bl.c` is
written in the C the 1987 compiler accepts, and `make bootstrap` proves the
circle — the compiler builds this interpreter, the result passes every test
and hosts the compiler, and recompiling through it reproduces the assembly
byte for byte. One source file, two compilers (clang and the 1987 one), one
set of headers in [`include/`](../include/).

```bash
make test-bl        # the same 175 tests, on this interpreter
make repl-bl        # interactive, with the compiler loaded
```

**This is a reconstruction.** The real BruceLisp never left the university and
no copy is known to exist. What follows separates what the surviving sources
prove from what is invention.

---

## Why it exists

Three of the 1987 drivers are written for BruceLisp rather than Franz, and load
the framework by plain name rather than absolute path:

| BruceLisp | Franz equivalent |
|---|---|
| [`cc.l`](../cc.l) | [`fcc.l`](../fcc.l) |
| [`st.l`](../st.l) | [`fst.l`](../fst.l) |
| [`rexpr.l`](../rexpr.l) | [`frexpr.l`](../frexpr.l) |

So half the drivers in this repository target a dialect that has been gone for
38 years. With `bl` they run.

It is also the strongest check available on everything else here: the same Lisp
sources — [`lib/franz.l`](../lib/franz.l), the [reconstructed
framework](../framework/), the 1987 coursework — pass the same 175 tests on two
completely independent interpreters, one vendored and one written from scratch.
A bug in either that happened to cancel out a bug in the sources would have to
be reproduced twice.

## What the sources prove about BruceLisp

Not much survives, but it is specific. From [`msgs`](../msgs), July 1987:

> `(dtpr l)` is the franzish `(lisp l)` or `(consp l)`.

So BruceLisp spelled the cons test `lisp` and `consp`, and `dtpr` was the *Franz*
name being added for compatibility. `bl` provides all three (`dtpr` comes from
[`lib/franz.l`](../lib/franz.l), on top of `consp`).

The same posting introduces `c:typebool`, `c:typeftnretint` and `c:typeptrtochar`
"see `c:init` in `c.l`", and adds `c:nullstat` — evidence about the framework
rather than the dialect, used in [`framework/`](../framework/).

From [`bl0`](../bl0):

> Another franz suprise (thanks christie). Apparently `progv` is a strangish
> animal which evaluates its first two arguments … BruceLisp now does this, too.
> And you thought `do` was weird.

So BruceLisp had `progv` with Franz's argument evaluation, and `do`. `bl`
implements `progv` the same way even though the compiler never calls it:

```lisp
(progv '(i j) '(1 2) (plus i j))   =>  3
```

And from [`franz.l`](../franz.l) — the student's *reverse* shim, making
BruceLisp-flavoured code run under Franz — BruceLisp had `listp` true of `nil`
as well as of a cons.

Everything else is inference from what the coursework calls.

## What is invention

The internals. Nothing records how BruceLisp was built, so:

- **Shallow binding.** Each symbol carries a value cell; `prog` and lambda save
  and restore it on a stack. This is how MacLisp and Franz did it, and it makes
  dynamic scoping — which this coursework leans on everywhere — the cheap case.
- **No garbage collector.** A compiler reads a file and exits, so the arena is
  bounded and the operating system is the collector. Running the whole test
  suite costs a few megabytes. This is the one place `bl` is definitely unlike
  the original, which tracked Franz and therefore collected.
- **`go` and `return` by `longjmp`** to the enclosing `prog` frame.
- **Small fixnums are interned**, so `eq` works on them. That one is not
  optional: [`mkrexpr.l`](../mkrexpr.l)'s `mkexprnam` asks `(eq count 1)` where
  `count` came out of `add1`. Franz got this from its BIBOP layout — "small
  integers represented uniquely by pointers to fixed values". Here a plain table
  does it. Without it the generated parser names its first function `expr0`
  instead of `expr` and nothing calls it.

## Style

K&R C, because that is what 1987 was. No prototypes, no `void`, parameters
declared between the argument list and the body:

```c
O *
cons(a, d)
	O *a, *d;
{
	...
}
```

The real Franz Lisp Opus 38 sources use `void` in exactly one file of 37 and no
`typedef` at all; `bl` uses no `void` and one `typedef`, which is within K&R
(typedef is in the 1978 reference manual, `void` is not).

The terse idiom — short names, dense expressions, few comments, everything in
one file — is after Bruce Ellis, who taught this course and wrote the code for
[Mark V. Shaney](https://en.wikipedia.org/wiki/Mark_V._Shaney) from Rob Pike's
design, later a worked example in Kernighan and Pike's *The Practice of
Programming*. His voice survives here only in the bulletin-board postings in
[`msgs`](../msgs) and [`bl0`](../bl0); the C is an impression of a house style,
not a recovery of his code. Comments are lowercase and explain *why*, which is
the one habit worth copying.

**Building needs an old dialect selected explicitly:**

```
-std=gnu89 -Wno-deprecated-non-prototype -Wno-return-type
```

C23 removed K&R function definitions outright and compilers have been
deprecating them for years, so this will need attention eventually. The
`-Wno-return-type` is because a K&R function that returns no value returns
implicit `int`, which every caller here ignores.

## What it implements

About 110 primitives — everything the compiler actually calls, measured rather
than guessed. Anything expressible in Lisp is left to
[`lib/franz.l`](../lib/franz.l), which is why `do`, `progn`, `dtpr`, `ncons`,
`symbolp` and `terpr` are not in the C.

| | |
|---|---|
| Special forms | `quote cond and or setq def prog go return errset err progv trace untrace` |
| Function types | `lambda nlambda lexpr macro` — a macro takes the whole form, Franz-style |
| Lists | `car cdr cons list append nconc reverse length nth nthcdr memq member assoc mapcar mapc rplaca rplacd` and the `c[ad]+r` family |
| Predicates | `eq equal null not atom listp consp lisp type fixp stringp boundp zerop` |
| Symbols | `get putprop remprop plist getd putd set gensym concat implode explode get_pname ascii substring maknum` |
| Arithmetic | `add1 sub1 minus sum diff times quotient mod max min lessp greaterp lsh boole` |
| I/O | `princ print terpr read readc fileopen close filestat load exit` |
| Other | `apply eval arg` |

## The MacLisp-flavoured subset

By design a **useful subset, with no compatibility claim**. The C core
provides read-time backquote (`` ` `` `,` `,@` expanded into cons/append,
the classic MacLisp way), `*catch`/`*throw` (each catch frame owns a setjmp
buffer in `scatch`'s C frame and a throw unwinds the binding and lexpr
stacks), `funcall`, `assq`, `delq`, `delete`, `nreverse`, `last`, `subst`,
and n-ary `lessp`/`greaterp`. [`lib/maclisp.l`](../lib/maclisp.l) adds the
comfortably-Lisp layer — `maplist`, `mapcan`, `prog1`/`prog2`, `sublis`,
`sort`, `neq` — plus portable fallbacks so the same code runs under
PC-LISP, and the shared `do` macro accepts the old-style
`(do var init step endtest body...)` spelling. `make test-ml` runs the
subset suite, and the bootstrap runs it again under the self-compiled
interpreter.

Deliberately **not** attempted: bignums, flonums, arrays and hunks,
readtables beyond backquote, obarrays, fasl, NCOMPLR, and the PDP-10
system interface. Those are what "full MacLisp" would mean, and this
is not that.

## What it does not implement

Deliberately, under "just enough":

- **No garbage collector — a decision, not a gap.** The workload is a
  compiler pass: read a bounded file, emit, exit. The arena never grows
  past a few megabytes, the operating system reclaims it, and `maknum`
  ordering stays trivially stable because nothing ever moves. A collector
  would buy generality this program does not use at the price of the
  hardest class of bug there is.
- **No bignums, floats, arrays or hunks.** Fixnums are `long`. Tiny C has only
  `char`, `int` and `void`, so nothing needs more.
- **`trace` and `untrace` are no-ops** that return their argument. They are
  special forms because [`fcc.l`](../fcc.l) writes `(trace c:defn)` with the
  name unevaluated. Real tracing would be a nice addition and is not needed to
  compile anything.
- **No `cfasl`.** It loaded VAX object code; [`lib/franz.l`](../lib/franz.l)
  stubs it with a diagnostic.
- **The reader has no backquote.** Neither does PC-LISP, and there is now no
  backquote left in the sources — see the note on `constype` in
  [`../PORTING.md`](../PORTING.md).

## Differences from PC-LISP worth knowing

Both interpreters pass the same tests, but they are not identical:

- **`bl` prints `+=` where PC-LISP prints `|+=|`.** `+` and `=` are ordinary
  symbol constituents, so the bars are unnecessary and `+=` reads back as
  itself. PC-LISP is the odd one here. Nothing depends on it: the tests compare
  structures, not printed text.
- **`bl` has no REPL prompt or banner**, which is why `make test-bl` needs no
  output filtering and `make test` does.
- **PC-LISP's scanner ends a string at an unescaped `|`**; `bl`'s does not.
- **`bl` ignores surplus arguments; PC-LISP rejects them.** Calling a
  zero-argument lambda with one argument is an error there and silently
  ignored here. Franz was the lenient one, but code that works on `bl` may
  still be rejected by PC-LISP, so run both.
