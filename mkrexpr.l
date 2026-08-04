; Make Recursive Descent Expression Parser
;
; Makes a series of functions (expr) (expr1) ... (exprn) that parses an
; infix expression string in the form of a concatenation of tokens.
; (term) is the basic term parser called by the routines.
;
; Written for CSHons Compiler Techniques 1987 Assignment 1
; Name: Chris Tham
; SID: 8444828

; Prototype Left Recursive expression parser
; ME is the name of the current function (left recursive)
; NEXT is the name of the function the ME calls
; OPLIST is a list of tokens recognized by ME as operations
(setq proto-rleft
	'(def ME (lambda nil
		(prog (x c)
			(setq x (NEXT))
			loop
			(cond
				((memq (c:get c) (quote OPLIST))
					(setq x (list c x (NEXT)))
					(go loop))
				(t (c:unget c) (return x)))))))

; Prototype Right Recursive expression parser
; ME is the name of the current function (right recursive)
; NEXT is the name of the function the ME calls
; OPLIST is a list of tokens recognized by ME as operations
(setq proto-rright
	'(def ME (lambda nil
		(prog (x c)
			(setq x (NEXT))
			(cond
				((memq (c:get c) (quote OPLIST))
					(setq x (list c x (ME))))
				(t (c:unget c)))
			(return x)))))

; Makes a series of lambda def's grouped in a progn given opcode list of
; the form '((R |,|) ... (L |==| ... |!=|) ...)
; Usage: (mkrexpr oplist)
; where	oplist is of the form mentioned above
; RETURNS: '(progn (def expr (lambda (...) ...)) ... (def exprn ...))
(def mkrexpr (lambda (oplist)
	(prog (lev maxl retlist typ syms)
		(setq
			lev 0
			maxl (add1 (length oplist))
			retlist (mapcar
				'(lambda (l)
					(setq typ (car l))
					(setq syms (cdr l))
					(setq lev (add1 lev))
					(cond
						((eq typ 'L) (cpproto proto-rleft))
						((eq typ 'R) (cpproto proto-rright))))
				oplist))
		(return (cons 'progn retlist))
)))

; Make customised function from prototype functions
; Tokens ME, NEXT and OPLIST within the prototype function definition are
; replaced by expr(n), expr(n+1) and current operator list respectively
; Usage:
;	(cpproto proto)
; where	proto is the prototype function definition stored as a list
; uses	lev as the number of the current level for generating names
;	syms as the list of symbols to be recognized as operators
; RETURNS: customised exprn function as a list
(def cpproto (lambda (proto)
	(cond
		((dtpr proto) (mapcar 'cpproto proto))
		((eq proto 'ME) (mkexprnam lev))
		((eq proto 'NEXT) (mkexprnam (add1 lev)))
		((eq proto 'OPLIST) syms)
		(t proto))
))

; Make expr function name from 'count'
; For example, if count equals 5 this function returns expr4
; count = 1 => expr
; count = max => term
;Usage: (mkexprnam count)
;RETURNS: see above examples
(def mkexprnam (lambda (count)
	(cond
		((eq count 1) 'expr)
		((lessp count maxl) (concat 'expr (sub1 count)))
		(t 'term))
))
