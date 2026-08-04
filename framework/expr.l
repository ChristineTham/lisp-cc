; expr.l -- Tiny C expression parser
;
; RECONSTRUCTION. The original lived at /user1/other/brucee/lib/lisp/expr
; and is not in this repository. See framework/README.md.
;
; The output format is not guesswork: every branch of c:exprsem in semp.l
; pins one node shape, and between them they determine the whole tree.
;
;	binary		(op left right)		semp.l:15
;	unary		(op operand)		semp.l:20
;	cast		(cast type expr)	semp.l:22, c:castsem
;	call		(call fn arg ...)	semp.l:24, c:callsem
;	function	(function name)		semp.l:26
;	subscript	(|[| base index)	semp.l:28
;	member		(|.| base name)		semp.l:32 -- name NOT recursed
;			(|-> base name)
;	identifier	the symbol		semp.l:36
;	int constant	the fixnum		semp.l:37
;	string		the Lisp string		semp.l:38
;
; Two consequences worth spelling out, because getting them wrong fails
; silently rather than loudly:
;
; 1. c:exprsem tests c:binop BEFORE c:unop, and |&| |*| |-| are in both
;    sets. Unary uses MUST be emitted as |u&| |u*| |u-| -- the names that
;    exist in c:unops (fst.l:64) for exactly this reason -- or they will be
;    analysed as binary operators.
;
; 2. A direct call must be (call (function f) ...), not (call f ...).
;    c:callsem (semp.l:219) requires the callee's type to be (ftn-ret ...),
;    but c:identsem (semp.l:60) decays a bare function identifier to
;    (ptr-to ftn-ret ...). Only c:funcsem returns an undecayed ftn-ret.
;
; Precedence comes from the c:prec and c:left properties that c:init
; installs (fst.l:111). That those two properties exist at all, and are
; used by nothing else in the surviving sources, is the evidence that the
; original expr.l was a precedence-climbing parser.

;-----------------------------------------------------------------------
; Helpers
;-----------------------------------------------------------------------

(def c:expect (lambda (tok)
	(prog (c)
		(c:get c)
		(cond
			((eq c tok) (return t))
			(t (c:unget c)
			   (return (c:error "expected" tok "got" c)))))))

; Does this token begin a type name?
(def c:typestart (lambda (c)
	(or
		(c:in 'c:base-types c)
		(memq c '(struct union enum))
		(and (c:ident c) (c:in 'c:typedefed c)))))

;-----------------------------------------------------------------------
; Entry points
;-----------------------------------------------------------------------
; c:cexpr, c:optexpr and c:const are named by the c:statform templates in
; fst.l:68 and so must exist with these names.

; A full expression, comma included. Comma has precedence 0.
(def c:expr (lambda nil
	(c:binexpr 0)))

; The expression inside if / while / switch / for. C allows a comma
; expression there, so this is just c:expr.
(def c:cexpr (lambda nil
	(c:expr)))

; An expression that may be absent: for(;;) and bare return.
; Returns nil when the next token cannot begin an expression.
(def c:optexpr (lambda nil
	(prog (c)
		(c:get c)
		(c:unget c)
		(cond
			((memq c '(|;| |)| c:eof)) (return nil))
			(t (return (c:expr)))))))

; A constant expression, for case labels and array bounds. Folded to a
; fixnum here because c:sizeof and the case tables need a number, not a
; tree.
(def c:const (lambda nil
	(c:foldconst (c:binexpr 1))))

;-----------------------------------------------------------------------
; Precedence climbing
;-----------------------------------------------------------------------
; minprec is the lowest precedence this call will accept. For a left
; associative operator the right operand is parsed one level tighter, so
; a-b-c groups as (a-b)-c; for a right associative one it is parsed at the
; same level, so a=b=c groups as a=(b=c).

(def c:binexpr (lambda (minprec)
	(prog (left op p right mid)
		(setq left (c:unary))
	loop
		(c:get op)
		; EXTENSION: the conditional operator.  K&R has it and Tiny C did
		; not -- |?| is absent from c:chartoks.  It sits between assignment
		; (precedence 1) and || (precedence 2), groups to the right, and
		; the middle operand is parsed at assignment level, so
		; a ? b : c ? d : e is a ? b : (c ? d : e).
		(cond
			((and (eq op '|?|) (greaterp 3 minprec))
				(setq mid (c:binexpr 1))
				(c:get op)
				(or (eq op '|:|)
					(prog nil (c:unget op) (c:error "expected : in ?:")))
				(setq left (list 'cond-expr left mid (c:binexpr 2)))
				(go loop)))
		(setq p (and (symbolp op) (get op 'c:prec)))
		(cond
			((or (null p) (lessp p minprec))
				(c:unget op)
				(return left)))
		(setq right (c:binexpr
			(cond ((c:in 'c:left op) (add1 p)) (t p))))
		(setq left (list op left right))
		(go loop))))

;-----------------------------------------------------------------------
; Unary operators, casts and sizeof
;-----------------------------------------------------------------------

(def c:unary (lambda nil
	(prog (c nx)
		(c:get c)
		(return (cond
			; prefix increment and decrement keep their own names
			((eq c '|++|) (list '|++| (c:unary)))
			((eq c '|--|) (list '|--| (c:unary)))
			; these three are ambiguous with the binary operators of the
			; same name, so they take their distinguished unary spelling
			((eq c '|&|)  (list 'u& (c:unary)))
			((eq c '|*|)  (list 'u* (c:unary)))
			((eq c '|-|)  (list 'u- (c:unary)))
			; unambiguous prefix operators
			((eq c '|!|)  (list '|!| (c:unary)))
			((eq c '|~|)  (list '|~| (c:unary)))
			; unary plus is a no-op and was not in K&R C; accepted quietly
			((eq c '|+|)  (c:unary))
			((eq c 'sizeof) (c:sizeofexpr))
			; ( typename ) unary   is a cast
			; ( expression )       is handled by c:primary
			((eq c '|(|)
				(c:get nx)
				(c:unget nx)
				(cond
					((c:typestart nx)
						(prog (ty)
							(setq ty (c:typename))
							(c:expect '|)|)
							(return (list 'cast ty (c:unary)))))
					(t (c:unget c) (c:postfix))))
			(t (c:unget c) (c:postfix)))))))

; sizeof (typename)  or  sizeof unary-expression.
;
; Folded to an integer at parse time, because c:exprsem has no sizeof case
; -- there is nowhere downstream for a sizeof node to go.
;
; LIMITATION: sizeof applied to a general expression needs that
; expression's type, which is not known until semantic analysis. Only the
; parenthesised type form and a bare identifier are supported.
(def c:sizeofexpr (lambda nil
	(prog (c nx ty c2 c3)
		(c:get c)
		(cond
			((eq c '|(|)
				(c:get nx)
				(cond
					((c:typestart nx)
						(c:unget nx)
						(setq ty (c:typename))
						(c:expect '|)|)
						(return (c:sizeof ty)))
					; sizeof(x): the parens change nothing -- the
					; DECLARED type, whole array and all
					((and (c:ident nx) (setq ty (c:identtype nx)))
						(c:get c2)
						(cond
							((not (eq c2 '|)|))
								(c:unget c2)
								(c:unget nx)
								(c:unget c))
							(t
								(c:get c3)
								(c:unget c3)
								(cond
									((memq c3 '(|[| |.| |->| |(|))
										(c:unget c2)
										(c:unget nx)
										(c:unget c))
									(t (return (c:sizeof ty)))))))
					(t
						(c:unget nx)
						(c:unget c))))
			(t (c:unget c)))
		; sizeof <identifier> gives the DECLARED type, so an array is
		; its whole size, not the pointer it decays to -- unless postfix
		; operators follow, in which case it is a general expression.
		(c:get c)
		(cond
			((and (c:ident c) (setq ty (c:identtype c)))
				(c:get c2)
				(c:unget c2)
				(cond
					((not (memq c2 '(|[| |.| |->| |(|)))
						(return (c:sizeof ty))))
				(c:unget c))
			(t (c:unget c)))
		; EXTENSION: sizeof any unary-expression -- analyse it for its
		; type; nothing is evaluated because nothing is emitted
		(return (c:sizeof (caddr (c:exprsem (c:unary))))))))

(def c:identtype (lambda (i)
	(prog (d)
		(return (cond
			((setq d (get i 'c:local)) (cadr d))
			((setq d (get i 'c:arg)) (cadr d))
			((and (setq d (get i 'c:global)) (eq (car d) 'var)) (caddr d))
			(t nil))))))

;-----------------------------------------------------------------------
; Type names (abstract declarators), for casts and sizeof
;-----------------------------------------------------------------------
; The modifier list is innermost-first, which is what c:mktype consumes:
; int *p[10] gives (ptr-to 10), applied left to right as ptr-to int then
; array-of-10 of that -- an array of 10 pointers to int.

(def c:typename (lambda nil
	(prog (b m)
		(setq b (c:basetype))
		(setq m (c:absdecl))
		(return (c:mktype b m)))))

(def c:basetype (lambda nil
	(prog (c)
		(c:get c)
		(return (cond
			((c:in 'c:base-types c) (eval (concat 'c:type c)))
			((eq c 'enum) (c:agg-or-enum-type (c:enum)))
			((memq c '(struct union)) (c:agg-or-enum-type (c:agg c)))
			((and (c:ident c) (c:in 'c:typedefed c))
				(cadr (get c 'c:global)))
			(t (c:unget c)
			   (c:error "expected a type name, got" c)
			   c:typeint))))))

; c:enum and c:agg return (enum name) / (struct name); the distinguished
; type is held on the name under c:enumtype / c:structtype / c:uniontype.
(def c:agg-or-enum-type (lambda (x)
	(cond
		((dtpr x) (get (cadr x) (concat 'c: (car x) 'type)))
		(t x))))

(def c:absdecl (lambda nil
	(prog (c m)
		(c:get c)
		(cond
			((eq c '|*|) (setq m (cons 'ptr-to (c:absdecl))))
			((eq c '|(|)
				(setq m (c:absdecl))
				(c:expect '|)|))
			(t (c:unget c) (setq m nil)))
	loop
		(c:get c)
		(cond
			((eq c '|[|)
				(setq m (cons (c:arraybound) m))
				(c:expect '|]|)
				(go loop))
			((eq c '|(|)
				(setq m (cons 'ftn-ret m))
				(c:expect '|)|)
				(go loop))
			(t (c:unget c) (return m))))))

(def c:arraybound (lambda nil
	(prog (c)
		(c:get c)
		(cond
			((eq c '|]|) (c:unget c) (return 0))
			(t (c:unget c) (return (c:const)))))))

;-----------------------------------------------------------------------
; Postfix operators
;-----------------------------------------------------------------------

(def c:postfix (lambda nil
	(prog (x c name)
		(setq x (c:primary))
	loop
		(c:get c)
		(cond
			((eq c '|[|)
				(setq x (list '|[| x (c:expr)))
				(c:expect '|]|)
				(go loop))
			((eq c '|(|)
				(setq x (cons 'call (cons (c:callee x) (c:arglist))))
				(c:expect '|)|)
				(go loop))
			((memq c '(|.| |->|))
				(c:get name)
				(or (c:ident name)
					(c:error "expected a member name after" c "got" name))
				(setq x (list c x name))
				(go loop))
			((eq c '|++|) (setq x (list '|post++| x)) (go loop))
			((eq c '|--|) (setq x (list '|post--| x)) (go loop))
			(t (c:unget c) (return x))))))

; A call to a plain identifier goes through (function f), which is the
; only route to an undecayed ftn-ret type. Anything else -- a call through
; a pointer variable, say -- is passed along as it stands.
(def c:callee (lambda (x)
	(prog (d)
		(return (cond
			((not (and (symbolp x) (c:ident x))) x)
			; a local or parameter holding a function pointer is a
			; variable: evaluate it and call through it
			((get x 'c:local) x)
			((get x 'c:arg) x)
			((and
				(setq d (get x 'c:global))
				(eq (car d) 'var)
				(dtpr (caddr d))
				(not (eq (car (caddr d)) 'ftn-ret)))
				x)
			(t (list 'function x)))))))

; Arguments are parsed one precedence level above comma, so that a comma
; separates arguments instead of building a comma expression.
(def c:arglist (lambda nil
	(prog (c args)
		(c:get c)
		(cond ((eq c '|)|) (c:unget c) (return nil)))
		(c:unget c)
		(setq args (ncons (c:binexpr 1)))
	loop
		(c:get c)
		(cond
			((eq c '|,|)
				(nconc args (ncons (c:binexpr 1)))
				(go loop))
			(t (c:unget c) (return args))))))

;-----------------------------------------------------------------------
; Primaries
;-----------------------------------------------------------------------

(def c:primary (lambda nil
	(prog (c x)
		(c:get c)
		(return (cond
			((eq c '|(|)
				(setq x (c:expr))
				(c:expect '|)|)
				x)
			((fixp c) c)
			((stringp c) c)
			; EXTENSION: a float constant token, (fconst . "text")
			((and (dtpr c) (eq (car c) 'fconst)) c)
			((eq c 'c:eof)
				(c:unget c)
				(c:error "unexpected end of file in expression")
				0)
			((c:ident c) (c:useident c) c)
			(t (c:error "unexpected token in expression" c) 0))))))

; K&R implicit declaration. From the lecturer's posting in msgs:
;
;	expr.l has been changed to declare undefined idents which are
;	followed by a '(' as:
;		`(var extern ,c:typeftnretint)
;	on indicator c:global.
;
; So an undeclared name used in call position becomes an extern function
; returning int, and an undeclared name used any other way is left alone
; for c:identsem to complain about.
(def c:useident (lambda (i)
	(prog (c)
		(and (get i 'c:local) (return nil))
		(and (get i 'c:arg) (return nil))
		(and (get i 'c:global) (return nil))
		(c:get c)
		(c:unget c)
		(and (eq c '|(|)
			(putprop i (list 'var 'extern c:typeftnretint) 'c:global))
		(return nil))))

;-----------------------------------------------------------------------
; Constant folding
;-----------------------------------------------------------------------
; Enough to evaluate case labels and array bounds. Anything that does not
; reduce to an integer is an error, which is the C rule anyway.

(def c:foldconst (lambda (x)
	(prog (op a b d)
		(and (fixp x) (return x))
		; An enum constant is a constant expression, which is what makes
		; case RED: legal. decl.l records them as (enum <value>) on
		; c:global (semp.l:52 reads them the same way).
		(cond
			((and (c:ident x) (setq d (get x 'c:global)) (eq (car d) 'enum))
				(return (cadr d))))
		(cond
			((not (dtpr x))
				(c:error "not a constant expression" x)
				(return 0)))
		(setq op (car x))
		(cond
			; unary
			((null (cddr x))
				(setq a (c:foldconst (cadr x)))
				(return (cond
					((eq op 'u-) (diff 0 a))
					((eq op '|~|) (boole 6 a -1))
					((eq op '|!|) (cond ((zerop a) 1) (t 0)))
					(t (c:error "not a constant expression") 0))))
			(t
				(setq a (c:foldconst (cadr x)) b (c:foldconst (caddr x)))
				(return (cond
					((eq op '|+|) (sum a b))
					((eq op '|-|) (diff a b))
					((eq op '|*|) (times a b))
					((eq op '|/|)
						(cond ((zerop b) (c:error "division by zero") 0)
						      (t (quotient a b))))
					((eq op '|%|)
						(cond ((zerop b) (c:error "division by zero") 0)
						      (t (mod a b))))
					((eq op '|<<|) (lsh a b))
					((eq op '|>>|) (lsh a (minus b)))
					((eq op '|&|) (boole 1 a b))
					((eq op '|^|) (boole 6 a b))
					((eq op '|\||) (boole 7 a b))
					(t (c:error "not a constant expression") 0))))))))

;-----------------------------------------------------------------------
; Initialisers
;-----------------------------------------------------------------------
; EXTENSION, not a reconstruction: K&R has initialised data and Tiny C did
; not. Without it every table has to be built by hand at run time, which
; is the single biggest distortion a program like an interpreter suffers
; under this language.
;
; The value tree is deliberately simple, because a file-scope initialiser
; in C must be a constant expression:
;
;	(init-int n)		42, -2, 'a'
;	(init-str "text")	a string literal
;	(init-sym name)		the address of a function or object
;	(init-list (...))	a braced list, nestable
;
; Only file-scope initialisers are accepted. A local one would have to
; become an assignment in the prologue; K&R style declares and then
; assigns, so nothing here needs it.

(def c:initialiser (lambda nil
	(prog (c)
		(c:get c)
		(cond
			((eq c '|{|) (return (c:initlist)))
			((stringp c) (return (list 'init-str c))))
		(c:unget c)
		; Anything else is a constant expression -- fold it, the way a
		; case label is folded -- or one of K&R's address constants:
		; a function or array name, &name, &name[k].  V7's own libc is
		; full of all three (data.c initialises _iob with buffer
		; addresses and _lastbuf with &_iob[_NFILE]).
		(return (c:initclassify (c:binexpr 1))))))

(def c:initclassify (lambda (e)
	(prog (d nm ty)
		(return (cond
			((fixp e) (list 'init-int e))
			((and (dtpr e) (eq (car e) 'fconst))
				(list 'init-fconst (cdr e)))
			((and (dtpr e) (eq (car e) 'u-)
			      (dtpr (cadr e)) (eq (car (cadr e)) 'fconst))
				(list 'init-fconst
					(get_pname (implode (cons '|-| (explode (cdr (cadr e))))))))
			((and (c:ident e) (setq d (get e 'c:global)) (eq (car d) 'enum))
				(list 'init-int (cadr d)))
			((c:ident e) (list 'init-sym e))
			((and (dtpr e) (eq (car e) '|u&|) (c:ident (cadr e)))
				(list 'init-sym (cadr e)))
			((and (dtpr e) (eq (car e) '|u&|)
			      (dtpr (cadr e)) (eq (car (cadr e)) '|[|)
			      (c:ident (cadr (cadr e)))
			      (get (cadr (cadr e)) 'c:global))
				(setq nm (cadr (cadr e)))
				(setq ty (caddr (get nm 'c:global)))
				(list 'init-sym-off nm
					(times (c:foldconst (caddr (cadr e)))
						(c:sizeof (cdr ty)))))
			; name+k is the same address constant spelled the other
			; way; v7 sort initialises field limits as nofold+128
			((and (dtpr e) (eq (car e) '|+|)
			      (c:ident (cadr e))
			      (get (cadr e) 'c:global))
				(setq nm (cadr e))
				(setq ty (caddr (get nm 'c:global)))
				(list 'init-sym-off nm
					(times (c:foldconst (caddr e))
						(cond
							((get (car ty) 'c:arraydim)
								(c:sizeof (cdr ty)))
							(t 1)))))
			(t (list 'init-int (c:foldconst e))))))))

; NOTE: this is a separate function because a prog label may not sit
; inside a cond clause -- it has to be at the top level of the body.
(def c:initlist (lambda nil
	(prog (c l)
	loop
		(c:get c)
		(cond
			((eq c '|}|) (return (list 'init-list l)))
			(t (c:unget c)))
		(setq l (nconc l (ncons (c:initialiser))))
		(c:get c)
		(cond
			((eq c '|,|) (go loop))
			((eq c '|}|) (return (list 'init-list l)))
			(t
				(c:unget c)
				(c:error "expected , or } in initialiser")
				(return (list 'init-list l))))
		(go loop))))
