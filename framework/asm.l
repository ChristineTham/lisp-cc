; asm.l -- VAX code generator
;
; NOT RECONSTRUCTED. Unlike c.l, expr.l, stat.l and sem2.l, there is
; almost nothing in the surviving sources to reconstruct this from, and
; writing one would be new design rather than recovery. This file supplies
; only the three primitives that ARE evidenced, so that (load 'asm)
; succeeds and the front end runs.
;
; THE EVIDENCE, in full:
;
;   1. fst.l:178-184 stubs exactly three entry points, under the comment
;      "simulate asm primitives":
;
;		(def a:globl (lambda (v)))
;		(def a:comm (lambda (v s)))
;		(def a:lcomm (lambda (v s)))
;
;      Those are the three storage-declaration directives of Unix as(1):
;      .globl for an exported symbol, .comm for a common (tentative)
;      definition with a size, .lcomm for a file-local one. The student
;      stubbed them to run the semantic parser without generating code,
;      which tells us the naming convention -- an a: prefix for the code
;      generator, as c: is for the compiler -- and that these three were
;      called from the declaration phase, since that is the only phase
;      fst.l exercises.
;
;   2. echo.s in the repository root is hand-written VAX-11 assembly, so
;      the target was a VAX under 4.xBSD: movl / calls / sobgtr, the ap
;      argument pointer, a .word register save mask at each entry point,
;      and a leading underscore on external names.
;
;   3. semp.l names the operations the generator had to emit: ptradd,
;      ptrdiff, ptrassop, charassop, lchar, rchar, sxtchar, u&, u*, u-,
;      and the c:bool pseudo-type for conditions.
;
; WHAT IS NOT RECOVERABLE: register allocation, the stack frame layout,
; how c:localoff maps to negative fp offsets, label generation, the switch
; jump table format, and -- most importantly -- the shape of the statement
; semantic forms that this file consumed. sem2.l's output shape is itself
; a reconstruction (see the caveat at the end of framework/sem2.l), so
; there is no fixed point to work back from. Any code generator written
; now would be defining that interface, not recovering it.

;-----------------------------------------------------------------------
; Storage declaration directives
;-----------------------------------------------------------------------
; Reinstated from fst.l:178, but emitting rather than discarding. The
; output is VAX/BSD as(1) syntax, matching echo.s.
;
; (a:globl v)      .globl _v
; (a:comm v s)     .comm  _v,s        -- external tentative definition
; (a:lcomm v s)    .lcomm _v,s        -- file-local definition

(setq a:port nil)			; nil means standard output

(def a:out (lexpr (n)
	(prog (i)
		(setq i 1)
		(do () ((greaterp i n))
			(cond
				(a:port (princ (arg i) a:port))
				(t (princ (arg i))))
			(setq i (add1 i)))
		(cond
			(a:port (princ "
" a:port))
			(t (terpr)))
		(return nil))))

(def a:name (lambda (v)
	(concat '_ v)))

(def a:globl (lambda (v)
	(a:out "	.globl	" (a:name v))))

(def a:comm (lambda (v s)
	(a:out "	.comm	" (a:name v) "," s)))

(def a:lcomm (lambda (v s)
	(a:out "	.lcomm	" (a:name v) "," s)))

;-----------------------------------------------------------------------
; Everything else
;-----------------------------------------------------------------------
; A real generator would continue from here with a:text, a:data, a:label,
; a:entry (the .word save mask), expression evaluation into registers, and
; the statement forms. None of it is reconstructible; see above.

(def a:gen (lambda (sem)
	(c:error "asm.l: code generation is not implemented -- see framework/asm.l")
	nil))
