# Provenance of `interp/`

This directory is a vendored copy of **PC-LISP**, a Franz Lisp dialect
interpreter and compiler written in C. It is not part of the original 1987
coursework; it was added so that the coursework can be run.

| | |
|---|---|
| **Upstream** | https://github.com/blakemcbride/PC-LISP |
| **Original author** | Peter J. Ashwood-Smith (PC-LISP, 1984–2015) |
| **Current maintainer** | Blake McBride |
| **Version** | PC-LISP V6.00 |
| **Vendored commit** | `161a27acd29b9af0cee2ba41d4baa0765b568153` (2026-04-30), recorded in `.upstream-rev` |
| **Licence** | BSD 2-Clause — see [`License.txt`](License.txt) |

## Why PC-LISP

The sources in this repository were written for **Franz Lisp Opus 38** and
for BruceLisp, the lecturer's Franz-compatible dialect. Neither can be run
today:

- **Franz Lisp Opus 38.93b** survives (the CMU AI Repository copy is
  mirrored at https://github.com/omasanori/franz-lisp) but targets **vax,
  tahoe and 68k only**. Its core depends on hand-written assembly for stack
  frame manipulation (`pushframe.s`, `retfrom.s`) and even supplies its own
  `crt0.s`; it is pre-ANSI K&R C throughout, and its BIBOP collector assumes
  a 32-bit address space. Porting it to arm64 or x86-64 would mean writing
  new assembly and rebuilding the collector — and the result would no longer
  be authentic Franz.
- **BruceLisp** never left the university. No copy is known to exist.

PC-LISP is a genuine Franz Lisp dialect that is ANSI C, 64-bit clean,
BSD-licensed, still maintained, and builds on Linux, macOS and Windows
without configuration. It provides the four things these sources cannot do
without:

1. **Dynamic scoping** — pervasive here; `c:declare` reads `c:where` as a
   free variable bound by its caller `c:decl` ([`decl.l:116`](../decl.l)).
2. **Symbol property lists** — the entire symbol table and type system.
3. **`|vertical bar|` symbol syntax** — for `|+=|`, `|c:[sem|` and the rest.
4. **`prog` / `go` / `return`** and Franz-style `(macro (form) ...)`.

It also has no package system, which means the roughly 120 `c:`-prefixed
names read exactly as written in 1987, and it preserves symbol case. Both
would have required source changes under Common Lisp.

## Local modifications

The vendored tree is upstream-identical except for the following. Keeping
this list short and explicit is deliberate: updating to a newer upstream
should be a matter of re-copying and re-applying these.

### 1. Added `src/bumaknum.c` — the `maknum` builtin

Franz's `(maknum x)` returns the machine address of `x` as a fixnum,
letting a program impose an arbitrary but stable total order on objects
that have no natural one. [`type.l`](../type.l) and [`decl.l`](../decl.l)
use it to key the binary search tree of distinguished types. PC-LISP had no
equivalent.

Supporting changes:

- `src/liinst.c` — one `extern` declaration and one `funcinstall` call
- `src/Makefile` and `src/Makefile.msc` — added `bumaknum` to the object list

**Stability note.** PC-LISP's memory manager compacts the *heap* (string and
array bodies — see `CompactHeapBlock` in `src/limman.c`), so an address
taken of a string may change across a collection. Cons cells and symbols are
managed by mark-and-gather over fixed blocks and are **never relocated**, so
their addresses are stable for the life of the process. The Tiny C type
tables order lists only, so this is safe. The test suite asserts the
property directly (`maknum-stable`, `maknum-distinct`, `maknum-nil`).

## Building

```bash
make -C interp/src
```

produces `interp/src/pc-lisp`. The top-level `Makefile` does this for you.
A full build takes a few seconds and needs nothing but a C compiler.
