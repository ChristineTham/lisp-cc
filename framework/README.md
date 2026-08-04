# framework/ — reconstructed course files

The 1987 coursework was written against a shared framework supplied by the
lecturer. Those files are not in this repository; the drivers load them from
absolute paths on a university machine that no longer exists:

```lisp
(load '/user1/staff/john/ct/c)              ; fst.l:159, fcc.l:1, frexpr.l:15
(load '/user1/other/brucee/lib/lisp/decl)   ; fst.l:161
(load '/user1/other/brucee/lib/lisp/expr)   ; fst.l:162
(load '/user1/other/brucee/lib/lisp/stat)   ; fst.l:163
(load '/user1/other/brucee/lib/lisp/sem2)   ; fst.l:164
```

This directory contains reconstructions. `lib/franz.l` maps the old paths here,
so the 1987 drivers find them at their original paths.

**These are not the originals.** They are files that satisfy every constraint the
surviving code imposes. Where the surviving code pins a decision, it is followed
exactly; where it does not, a choice was made and is flagged in the source.

---

## How much is evidence?

| File | Confidence | What determines it |
|---|---|---|
| [`c.l`](c.l) | **High** | Interface fixed by ~40 call sites; token vocabulary enumerated verbatim in [fst.l:28-36](../fst.l:28); token representation pinned by `(fixp …)`, `(stringp …)`, `(c:ident …)` tests |
| [`expr.l`](expr.l) | **High** | Output shape pinned by every branch of `c:exprsem` ([semp.l:9-39](../semp.l:9)); implicit-declaration rule quoted verbatim in [`msgs`](../msgs) |
| [`stat.l`](stat.l) | **Good** | Grammar given by the `c:statforms` table; node shape given verbatim in [`msgs`](../msgs) |
| [`sem2.l`](sem2.l) | **Moderate** | Dispatch mechanism and names given by `c:statsems`; output *shape* is invention |
| [`decl.l`](decl.l) | **Good** | The student's own [decl.l](../decl.l) was a reimplementation of this same spec |
| [`asm.l`](asm.l) | **Not reconstructed** | Only three stub names survive. See the file |

## The load-bearing deductions

Three constraints determined the design and would have caused silent, hard-to-find
breakage if guessed wrong.

**1. Unary operators need distinguished names.** [semp.l:15-20](../semp.l:15) tests
`c:binop` *before* `c:unop`, and `|&|`, `|*|`, `|-|` are in both sets. A unary `&`
emitted as plain `|&|` would be analysed as binary AND, silently. That is why
`|u&|`, `|u*|`, `|u-|` exist in [fst.l:64](../fst.l:64) — the parser is obliged to
disambiguate because the analyser cannot.

**2. A direct call must be `(call (function f) …)`.** [semp.l:219](../semp.l:219)
requires the callee's type to be `(ftn-ret …)`, but [semp.l:60](../semp.l:60) decays
a bare function identifier to `(ptr-to ftn-ret …)`. `c:funcsem` is the only path
that returns an undecayed `ftn-ret`, so `(call f …)` could never type-check.

**3. Slot counts match checker counts.** Each `c:statform` template has *N*
non-literal slots and its `c:statsem` entry has exactly *N* checkers after the head
action — `if` 3 and 3, `for` 4 and 4, `break` 0 and 0, across all 13 forms. Combined
with the node format quoted in [`msgs`](../msgs):

```lisp
`(|;| ,c:filename ,c:lineno nil)
```

this fixes the statement parse tree as `(head file line . slots)`.

## Where invention was necessary

- **The shape of statement semantic forms.** `sem2.l` keeps the parse form's shape
  with slots replaced by their checked versions. Nothing records what the original
  emitted, and since `asm.l` is gone there is no consumer to match against.
- **`c:opens`**, scanning from a string rather than a file. Not in the original
  interface, but the lecturer's `(cx "char c; int i; c += i;")` in [`bl0`](../bl0)
  implies something like it existed, and it makes the compiler testable.
- **`c:xdefns` returning the definition list.** The original probably drove `asm.l`
  as a side effect.
- **Scope retraction** (`c:popscope`). Without it a local name reused in two
  functions would collide, since the symbol table is global property lists.
- **`?:` is scannable but rejected.** `?` is absent from `c:chartoks`, so Tiny C
  genuinely excludes the conditional operator. The scanner tokenises it anyway so
  that the diagnostic is "not supported" rather than "unknown character".

## Bugs found in the 1987 sources — now fixed

Running the code for the first time in 38 years surfaced defects that inspection
alone had not. They are **fixed in place**, each with a comment at the site saying
what was wrong. The test suite has a regression for every one.

| Where | Was | Now |
|---|---|---|
| [semp.l](../semp.l) `c:identsem` | An array decayed to a pointer to the *array* | Pointer to the **element**, so `a[i]` works like `p[i]` |
| [semp.l](../semp.l) `\|c:[sem\|` | Index scaled by `sizeof` the *pointer* — always 4 | Scaled by `sizeof` the **element**: 1 for `char[]` |
| [semp.l](../semp.l) `c:convint` | Read the free variable `right` for its own parameter `expr` | Uses `expr` |
| [semp.l](../semp.l) `c:funcsem` | `ftype` assigned but never bound, leaking a global | Bound in the `prog` |
| [fst.l](../fst.l) `c:semfuncs` | No entry for `\|.\|` or `\|->\|`, so member access applied `nil` | Both registered |
| [decl.l](../decl.l) `c:enum` | Discarded the lookahead token and unget a literal `{` | Keeps it in `newc`, as `c:agg` already did |
| [decl.l](../decl.l) `c:mktype` | `setq` ran first, so the array *dimension* recorded was the symbol `array-of-10`, not `10` | Records the number |
| [decl.l](../decl.l) `c:declare` | Members placed before alignment, so `int` after `char` landed at 5; union members took a running offset | Aligned then placed; union members at 0 |
| [decl.l](../decl.l) `parseenum` | Reported and registered the free `c` — the closing `}` — instead of `name` | Uses `name` |
| [decl.l](../decl.l) `c:align` | `mod` by zero for an aggregate with no members | Guarded |
| [decl.l](../decl.l) ×2 | Called `c:ungetc`, which does not exist | `c:unget` |
| [fcc.l](../fcc.l) `c:init` | `setq p` with `p` unbound — the `do` bound an unused `r` | Binds `p` |
| [fcc.l](../fcc.l) `c:statsems` | Stray literal `while` in the `do` entry; bare `nil` where `case` needs a checker | Matches `fst.l` |
| [semp.l](../semp.l) `\|c:.sem\|` | Handed `\|c:->sem\|` an already-flagless form, which then took the operand for the type — so **every** `s.m` was "bad accessing of aggregate member" | Passes the flagged form |
| [semp.l](../semp.l) `c:arithsem` | `p - n` emitted `ptradd`, so it **added**. `ptrsub` was in `c:binops` all along and never generated | Emits `ptrsub` |
| [semp.l](../semp.l) `c:makebool` | Called `c:rchar` with a flagless form, so its `(cdr expr)` stripped the *operator*; `while (*s)` lost its address computation | Re-flags before the call |
| [decl.l](decl.l) `c:defn` | A definition could not follow a declaration of the same function — `struct O *rd();` then `rd(){...}` was "already defined" | Allows it |
| [sem2.l](sem2.l) `c:chkretexpr` | `return a == b;` was rejected: a comparison has type `c:bool`, not `int` | Accepts `c:bool` |

### A gap in the reconstruction, found by compiling real code

`c:const` in [`expr.l`](expr.l) folded only literals and arithmetic, so a `case`
label naming an enum constant — `case RED:` — was rejected as "not a constant
expression". In C an enum constant *is* a constant expression, and
[`decl.l`](decl.l) already records them as `(enum <value>)` on `c:global`, which
is exactly how [semp.l:52](../semp.l:52) reads them. `c:foldconst` now resolves
them. This was a defect in the reconstruction, not in the 1987 sources.

### Not a bug — a dialect gap

`constype` at [decl.l:186](../decl.l:186) used backquote, which PC-LISP's reader does
not have, so `decl.l` **stopped loading there** and everything below it —
`c:mktype`, `c:enum`, `c:agg`, `parseagg`, `c:sizeof` — was left undefined. That is
why the `fcc.l` + `decl.l` stack had never run. Rewritten as `(list nil nil m)`,
which the following `rplacd` makes exactly equivalent. It is the only backquote in
the repository; if more appear, install a reader macro with `setsyntax`.

### Left alone

- **`c:function` is still a stub** ([decl.l](../decl.l)). Not a bug — function bodies
  were the next assignment. [`framework/stat.l`](stat.l) implements them for the
  `fst.l` stack.
- **Two `c:findtype` conventions.** [type.l](../type.l) keys the tree as
  `(get m 'c:type)`, `decl.l` as `(get 'c:type m)`. Both are self-consistent; they
  are alternatives, not defects, and the two stacks each use one.

## A PC-LISP trap worth knowing

**Never give a `prog` a label with the same name as one of its variables.** PC-LISP
binds such a variable to the remainder of the body rather than to `nil`, so the
function silently returns fragments of its own source. `c:statlist` hit this with a
label and variable both called `stats`; the label is now `getstat`.
