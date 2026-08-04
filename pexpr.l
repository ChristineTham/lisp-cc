; Operator precedence parsing routines
; written for CSHons Compiler Techniques 1987 Assignment 1.2
; Name: Chris Tham
; SID: 8444828

; Operator precedence parser
; Uses precedence values and associativity rules embedded as property lists
; within 'opprec and 'opright
; Usage: (expr)
; RETURNS: parse tree for expression, in the form of
;	'(+ a (* b c)) for a + b * c
(def expr (lambda nil
	(prog (ex op opstack)
		loop
		(setq ex (term))
		(c:get op)
		(do
			()
			((or (null opstack) (precless (car opstack) op)))
			(setq
				ex (list (car opstack) (cadr opstack) ex)
				opstack (cddr opstack)))
		(cond
			((get 'opprec op)
				(setq opstack (cons op (cons ex opstack))))
			(t (c:unget op) (return ex)))
		(go loop)
)))

; Returns t if the precedence of a is less than the precedence of b
; or if the precedences of a and b are equal but a, b are right associative
; Usage (precless a b)
; where	a, b are operators
; uses 'opprec and 'opright to find out precedence values and associativities
; for a and b
; RETURNS: t or nil
(def precless (lambda (a b)
	(prog (pa pb)
		(setq pa (get 'opprec a) pb (or (get 'opprec b) -1))
		(return (cond
			((lessp pa pb) t)
			((and (eq pa pb) (get 'opright a)) t)
			(t nil)))
)))

; Initializes 'opprec and 'opright property lists given list of list of
; operators sorted in order of increasing precedence
; i.e. '((L + -) (L * / %) (R ^))
; implies + - are left associative, * / % are left associative with
; higher precedence, and ^ is right associative with highest precedence
; Usage: (mkpexpr oplist)
; RETURNS: garbage
; 'opprec is property list of precedences:
;	i.e. '((+ 0) (- 0) (* 1) ... (^ 2)) for above example
; 'opright is property list of logical values depending on whether
; operator is right associative or not
;	i.e. '((+ nil) (- nil) (* nil) ... (^ t)) for above example
(def mkpexpr (lambda (oplist)
	(prog (prec r)
		(setq prec 0)
		(mapcar '(lambda (syms)
				(setq r (eq (car syms) 'R))
				(mapcar '(lambda (sym)
						(putprop 'opprec prec sym)
						(and r (putprop 'opright r sym)))
					(cdr syms))
				(setq prec (add1 prec)))
			oplist)
)))
