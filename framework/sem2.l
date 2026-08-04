; sem2.l -- semantic analysis of statements
;
; RECONSTRUCTION. The original lived at /user1/other/brucee/lib/lisp/sem2.
; See framework/README.md. This file is the least constrained of the four
; and has the most invention in it -- read the caveat at the bottom.
;
; It is driven by the c:statsem property that c:init installs from the
; c:statsems table (fst.l:84). Each entry is a head action followed by one
; checker per slot of the corresponding c:statform:
;
;	(if     c:semmap    c:chkbool c:chks c:chkopts)
;	(while  c:loopsem   c:chkbool c:chks)
;	(for    c:loopsem   c:chkoptexpr c:chkoptbool c:chkoptexpr c:chks)
;	(break  c:breaksem)
;
; So the analyser walks the parse form applying checkers positionally,
; while the head action supplies whatever context that statement
; establishes -- a loop makes break and continue legal, a switch makes
; case and default legal.
;
; fst.l's table is the later and better one. fcc.l's has c:ifsem,
; c:whilesem, c:dosem and c:forsem where fst.l has the generic c:semmap
; and a single c:loopsem, a stray literal "while" in the do entry, and a
; bare nil where fst.l has c:chknil. The names here follow fst.l.

;-----------------------------------------------------------------------
; Driver
;-----------------------------------------------------------------------

; Every statement parse form carries its source position in cadr/caddr.
; Rebinding the scanner's c:filename and c:lineno from it means errors
; found here point at the statement rather than at wherever the scanner
; happened to stop. That the position is stamped into every node at all
; is the reason to think the original did this too.
(def c:statsem (lambda (form)
	(prog (sem c:filename c:lineno)
		(and (null form) (return nil))
		(setq c:filename (cadr form) c:lineno (caddr form))
		(setq sem (get (car form) 'c:statsem))
		(cond
			((null sem)
				(c:error "INTERNAL: no statement semantics for" (car form))
				(return nil)))
		(return (apply (car sem) (list form (cdr sem)))))))

; Apply each checker to the slot in the same position, keeping the head
; and the file/line stamp. Slots with no corresponding checker -- only the
; null statement has one -- pass through untouched.
(def c:semmap (lambda (form checkers)
	(cons (car form)
		(cons (cadr form)
			(cons (caddr form)
				(c:mapchk (cdddr form) checkers))))))

(def c:mapchk (lambda (parts checkers)
	(cond
		((null parts) nil)
		((null checkers) parts)
		(t (cons
			(apply (car checkers) (ncons (car parts)))
			(c:mapchk (cdr parts) (cdr checkers)))))))

;-----------------------------------------------------------------------
; Head actions
;-----------------------------------------------------------------------
; These rebind c:breakable, c:continuable and c:inswitch with prog, so the
; context is restored on the way out without any explicit stack. That is
; dynamic scoping doing the work -- the same technique c:decl uses for
; c:where and c:agg for aggtype.

(def c:loopsem (lambda (form checkers)
	(prog (c:breakable c:continuable)
		(setq c:breakable t c:continuable t)
		(return (c:semmap form checkers)))))

; A switch makes break legal but does not affect continue: a continue
; inside a switch inside a loop belongs to the loop.
(def c:switchsem (lambda (form checkers)
	(prog (c:breakable c:inswitch)
		(setq c:breakable t c:inswitch t)
		(return (c:semmap form checkers)))))

(def c:casesem (lambda (form checkers)
	(or c:inswitch (c:error "case label outside a switch"))
	(c:semmap form checkers)))

(def c:defaultsem (lambda (form checkers)
	(or c:inswitch (c:error "default label outside a switch"))
	(c:semmap form checkers)))

(def c:breaksem (lambda (form checkers)
	(or c:breakable (c:error "break outside a loop or switch"))
	(c:semmap form checkers)))

(def c:continuesem (lambda (form checkers)
	(or c:continuable (c:error "continue outside a loop"))
	(c:semmap form checkers)))

;-----------------------------------------------------------------------
; Checkers
;-----------------------------------------------------------------------
; Expression checkers hand the parse tree to c:exprsem and drop the
; leading l-value flag with cdr, which is what semp.l does at every point
; where it embeds one semantic form inside another.

(def c:chkexpr (lambda (e)
	(and e (cdr (c:exprsem e)))))

(def c:chkoptexpr (lambda (e)
	(and e (cdr (c:exprsem e)))))

; A condition is coerced to an explicit != 0 comparison by c:makebool
; (semp.l:269), which takes the flagless form.
(def c:chkbool (lambda (e)
	(and e (c:makebool (cdr (c:exprsem e))))))

(def c:chkoptbool (lambda (e)
	(cond
		(e (c:makebool (cdr (c:exprsem e))))
		(t nil))))			; for(;;) -- an absent condition is true

; The controlling expression of a switch must be an integer.
;
; NOTE: c:convint (semp.l:260) has a bug -- it reads the free variable
; "right" where it means its own parameter "expr". It works when called
; from c:compsem, which happens to have a binding of that name in scope.
; Binding "right" here reproduces that accident deliberately, so the
; 1987 code behaves as it did in 1987. Fixing c:convint instead would
; mean editing the historical source.
(def c:chkint (lambda (e)
	(prog (s right)
		(and (null e) (return nil))
		(setq s (c:exprsem e) right s)
		(return (cdr (c:convint s "switch expression must be an integer"))))))

(def c:chks (lambda (s)
	(and s (c:statsem s))))

(def c:chkopts (lambda (s)
	(and s (c:statsem s))))

(def c:chkslist (lambda (l)
	(mapcar 'c:statsem l)))

; The case label constant, already folded to a fixnum by c:const. There
; is nothing to check, which is why fcc.l simply had nil here.
(def c:chknil (lambda (x) x))

; A return must agree with the function's declared return type. c:rettype
; is bound by c:function in stat.l.
(def c:chkretexpr (lambda (e)
	(prog (s ty)
		; return; with no value is legal K&R in any function -- the
		; value is simply undefined -- and brucelisp uses it freely.
		(cond
			((null e) (return nil)))
		(and (eq (car c:rettype) 'void)
			(c:error "return with a value from a void function"))
		(setq s (c:decay (c:exprsem e)) ty (caddr s))
		; EXTENSION (V7): a struct return must match exactly
		(cond
			((and (dtpr c:rettype)
			      (memq (car c:rettype) '(struct union)))
				(or (eq ty c:rettype)
					(c:error "structure return type mismatch in" c:curfn))
				(return (cdr s))))
		; c:bool counts as an integer here: return a == b; is ordinary C.
		; K&R also lets an integer come back from a pointer function --
		; return(NULL) and return(0) are how v7 says no -- and, since
		; the extension that made floating real, widening the other
		; integral and floating types follows the assignment rules.
		(or
			(eq ty c:rettype)
			(and (memq ty (list c:typeint c:typechar c:typebool
					c:typeshort c:typeunsigned))
			     (memq c:rettype (list c:typeint c:typechar c:typebool
					c:typeshort c:typeunsigned)))
			(and (eq (car c:rettype) 'ptr-to)
			     (memq ty (list c:typeint c:typechar c:typebool)))
			(and (c:floatish c:rettype)
			     (return (cdr (c:convdouble s c:badcoerce))))
			(and (c:floatish ty)
			     (memq c:rettype (list c:typeint c:typechar))
			     (return (cdr (c:convint s c:badcoerce))))
			(c:error "return type does not match the declaration of" c:curfn))
		(return (cdr s)))))

;-----------------------------------------------------------------------
; CAVEAT
;-----------------------------------------------------------------------
; The SHAPE of a statement's semantic form -- (head file line . checked
; slots) -- is invention. Nothing in the surviving sources records it.
; What IS evidence is the dispatch mechanism, the names, and the
; positional correspondence between c:statform slots and c:statsem
; checkers, all of which are reproduced faithfully above.
;
; The original very likely emitted something closer to what asm.l wanted
; to consume -- explicit labels for loop entry, exit and continue points,
; and a collected jump table for switch. Since asm.l is gone too, there is
; nothing to match against, so this keeps the parse form's shape and lets
; a future code generator decide.
