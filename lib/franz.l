; Franz Lisp compatibility prelude
;
; The 1987 sources in this repository were written for Franz Lisp (Opus 38)
; and for BruceLisp, the lecturer's Franz-compatible dialect. This file
; supplies the handful of primitives the compiler relies on that a host
; may lack, and the load-path aliases; brucelisp keeps only what must be
; in C in C, so several of these stay live.  (It was first written for
; PC-LISP, a vendored second host retired once brucelisp was proven end
; to end; the PC-LISP-shaped comments below record why things are the
; way they are.  Git history has the whole interpreter.)
;
; Everything here is a genuine Franz Lisp primitive being reinstated -- none
; of it is new invention. Semantics follow The Franz Lisp Manual (1983), a
; copy of which is in doc/Franz_Lisp_July_1983.pdf.
;
; Load this before any of the compiler sources.
;
; See PORTING.md for how the gaps were identified.

;-----------------------------------------------------------------------
; Predicates and constructors
;-----------------------------------------------------------------------

; (dtpr x) -- "dotted pair". True of any cons, including improper lists.
; Distinct from PC-LISP's (listp x), which is also true of nil.
(def dtpr (lambda (x)
	(and (not (null x)) (listp x))))

; (ncons x) -- cons x onto nil. Franz spells (cons x nil) this way.
(def ncons (lambda (x)
	(cons x nil)))

; (minus x) -- negation. Franz has it; PC-LISP does not and brucelisp
; does, so anything using it works on one host and dies on the other.
; Defined here so both agree.
(def minus (lambda (x)
	(diff 0 x)))

; (symbolp x) -- true of symbols only. PC-LISP has (type x) but no symbolp.
; nil is a symbol in Franz, and the compiler depends on that: c:ident is
; applied to tokens that may be nil.
(def symbolp (lambda (x)
	(eq (type x) 'symbol)))

;-----------------------------------------------------------------------
; Output
;-----------------------------------------------------------------------

; (terpr) -- terminate print, i.e. emit a newline. Franz's spelling;
; Common Lisp later renamed it terpri. Neither exists in PC-LISP.
(def terpr (lambda nil
	(princ "
")))

(def terpri (lambda nil
	(terpr)))

;-----------------------------------------------------------------------
; Property lists
;-----------------------------------------------------------------------

; (defprop sym val ind) -- like putprop but does not evaluate its
; arguments. Provided for completeness; putprop is what the compiler uses.
(def defprop (nlambda (l)
	(putprop (car l) (cadr l) (caddr l))))

;-----------------------------------------------------------------------
; progn
;-----------------------------------------------------------------------
; PC-LISP has prog but not progn. mkrexpr.l returns (progn (def expr ...) ...)
; for eval, so this is load-bearing, not a convenience.
;
; Expands to an immediate lambda application rather than to prog, because a
; prog body returns nil unless an explicit (return) is executed, whereas a
; lambda body yields its last form -- which is progn's contract.
;
; CAVEAT: go and return cannot cross a lambda boundary in PC-LISP, so a
; (return) lexically inside a progn will not exit an enclosing prog. The
; compiler never does this.

(def progn (macro (l)
	(cond
		((null (cdr l)) nil)
		((null (cddr l)) (cadr l))
		(t (ncons (cons 'lambda (cons nil (cdr l))))))))

;-----------------------------------------------------------------------
; do
;-----------------------------------------------------------------------
; The Franz/MacLisp iteration form, used 28 times across these sources and
; absent from PC-LISP.
;
;	(do ((var init step) (var init) (var) ...)
;	    (endtest result ...)
;	    body ...)
;
; Variables are bound in PARALLEL to their inits, then on each iteration
; endtest is evaluated; if true the do returns the last result form (nil if
; there are none). Otherwise the body runs and every step form is evaluated
; and assigned in PARALLEL. A variable with no step form keeps its value
; unless the body assigns it. (do (...) nil body...) loops forever.
;
; Parallel binding is obtained by making the whole loop an immediate lambda
; application -- arguments are evaluated before any of them is bound, which
; is exactly the required semantics. Parallel stepping uses a second lambda
; over gensym temporaries, so that a step form referring to another loop
; variable sees that variable's PREVIOUS value. decl.l:189 depends on this:
;
;	(do ((x b (c:findtype z x)) (y m) (z (car m) (car y))) ...)
;
; where x's step reads z and z's step reads y.

; Build ((setq v1 t1) (setq v2 t2) ...) from parallel lists of variables
; and gensym temporaries. Used only by the do macro below.
(def c:pair-setqs (lambda (vs ts)
	(cond
		((null vs) nil)
		(t (cons
			(list 'setq (car vs) (car ts))
			(c:pair-setqs (cdr vs) (cdr ts)))))))

(def do (macro (form)
	(prog (specs endf body vars inits svars steps tmps tag stepform)
		; MACLISP SUBSET: the old-style spelling
		;	(do var init step endtest body...)
		; rewrites into the new-style form and falls through.
		(cond
			((and (cdr form) (symbolp (cadr form)) (cadr form))
				(setq form
					(cons 'do
						(cons (ncons (list (cadr form)
								(caddr form) (cadddr form)))
							(cons (ncons (car (cddddr form)))
								(cdr (cddddr form))))))))
		(setq
			specs (cadr form)
			endf  (caddr form)
			body  (cdddr form)
			tag   (gensym))

		; Split the spec list into parallel var / init / step lists.
		(mapcar '(lambda (s)
			(cond
				((dtpr s)
					(setq
						vars  (cons (car s) vars)
						inits (cons (cadr s) inits))
					(and (cddr s)
						(setq
							svars (cons (car s) svars)
							steps (cons (caddr s) steps)
							tmps  (cons (gensym) tmps))))
				(t (setq
					vars  (cons s vars)
					inits (cons nil inits)))))
			specs)

		(setq
			vars  (reverse vars)  inits (reverse inits)
			svars (reverse svars) steps (reverse steps)
			tmps  (reverse tmps))

		; ((lambda (t1 t2 ...) (setq v1 t1) (setq v2 t2) ...) step1 step2 ...)
		(setq stepform
			(cond
				((null steps) nil)
				(t (ncons
					(cons
						(cons 'lambda
							(cons tmps (c:pair-setqs svars tmps)))
						steps)))))

		(return
			(cons
				(cons 'lambda
					(cons vars
						(ncons
							(cons 'prog
								(cons nil
									(cons tag
										(append
											(cond
												((null endf) nil)
												(t (ncons
													(list 'cond
														(list (car endf)
															(list 'return
																(cons 'progn (cdr endf))))))))
											body
											stepform
											(ncons (list 'go tag)))))))))
				inits)))))

;-----------------------------------------------------------------------
; load
;-----------------------------------------------------------------------
; PC-LISP's built-in load already retries a ".l" suffix, so (load 'decl)
; would find decl.l unaided. It is replaced here for one reason: a load of
; a file that does not exist raises an error, which ABORTS THE REST OF THE
; ENCLOSING FILE.
;
; That matters because every original driver opens with a load of the
; lecturer's framework at an absolute path on a 1987 university machine:
;
;	(load '/user1/staff/john/ct/c)		fst.l:159, fcc.l:1, frexpr.l:15
;
; Those files are not in this repository. With the built-in load, fst.l
; stops at line 159 and none of the token tables, precedence tables or
; c:init ever get defined. With this version a missing file is reported
; and skipped, so the rest of the driver still runs and everything that
; IS present -- type.l, semp.l, the tables, c:init -- comes up.
;
; This is Franz's load written out longhand: read forms from the file and
; eval each one. Note that it cannot be built by wrapping the built-in,
; because (getd 'load) on a PC-LISP builtin returns the marker 'binary
; rather than anything callable.

; The 1987 drivers load the course framework from absolute paths on a
; university machine that no longer exists. Reconstructions of those files
; live in framework/; this table redirects the old paths to them, so the
; original sources still run unedited. See framework/README.md.

; The BruceLisp drivers -- cc.l, st.l, rexpr.l -- load the same framework
; by plain name, because that dialect had a search path. Those names are
; aliased too. NOT decl: cc.l and st.l are the student's own drivers and
; (load 'decl) would have found the decl.l beside them, which is the one
; in this repository. debug and trace were BruceLisp's own and are gone;
; they resolve to nothing and are skipped with a warning.

(setq c:load-aliases '(
	(/user1/staff/john/ct/c            . framework/c.l)
	(/user1/other/brucee/lib/lisp/decl . framework/decl.l)
	(/user1/other/brucee/lib/lisp/expr . framework/expr.l)
	(/user1/other/brucee/lib/lisp/stat . framework/stat.l)
	(/user1/other/brucee/lib/lisp/sem2 . framework/sem2.l)
	(/user1/other/brucee/lib/lisp/asm  . framework/asm.l)
	(c    . framework/c.l)
	(expr . framework/expr.l)
	(stat . framework/stat.l)
	(sem2 . framework/sem2.l)
	(asm  . framework/asm.l)))

(def load (lambda (f)
	(prog (n port form eofv a)
		(setq n (concat f))
		(and (setq a (assoc n c:load-aliases)) (setq n (cdr a)))
		(or (filestat n) (setq n (concat n '|.l|)))
		(cond
			((null (filestat n))
				(princ "load: skipping missing file ")
				(princ (concat f))
				(terpr)
				(return nil)))
		(setq port (fileopen n "r") eofv (gensym))
		(do ()
			((eq (setq form (read port eofv)) eofv)
				(close port)
				t)
			(eval form)))))

;-----------------------------------------------------------------------
; Unavailable Franz facilities
;-----------------------------------------------------------------------
; These exist in Franz Lisp but cannot be supported by PC-LISP. They are
; defined so that loading a file which mentions them does not fail; calling
; one reports why rather than dying with "unbound atom".
;
; cfasl loaded a compiled C object file into the running Lisp. fst.l:176
; used it to pull in clex.o, the lex-generated Tiny C scanner -- a VAX .o
; file that no longer exists in this repository. There is no equivalent.

(def cfasl (lambda (file entry fname disc lib)
	(princ "cfasl: unsupported -- no foreign object loading on this host")
	(terpr)
	nil))

(def fork (lambda nil
	(princ "fork: unsupported") (terpr) nil))

(def wait (lambda nil
	(princ "wait: unsupported") (terpr) nil))
