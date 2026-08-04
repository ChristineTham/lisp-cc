; TINY C declaration parsing routines
; Written for CSHons 1987 Compiler Techniques
; Name: Chris Tham
; SID: 8444828

; Some constants
(setq c:left-paren '|(| c:right-paren '|)|)

; Basic C declaration parser
; Usage: (c:decl c:where)
; RETURNS: nil
(def c:decl (lambda (c:where)
	(prog (s b c i c:args c:name)
		(c:get c)
		(setq s (cond
			((c:in 'c:storage-classes c) c)
			(t (c:unget c) nil)))
		(c:get c)
		(setq b (cond
			((c:in 'c:base-types c) c)
			((eq c 'enum) (c:enum))
			((or (eq c 'struct) (eq c 'union)) (c:agg c))
			((and (c:ident c) (c:in 'c:typedefed c)) c)
			(t (c:unget c) nil)))
		(c:get c)
		(cond
			((eq c '|;|) (return))
			(t (c:unget c)))
		loop
		(setq i (c:item))
		(c:declare s b i c:name)
		(c:get c)
		(cond
			((and (eq c '|;|) (check-no-args)) (return))
			((and (eq c '|,|) (check-no-args)) (go loop))
			(t (c:unget c)))
		(c:function)
		(go loop)
)))

; Gets type modifier of declaration item
; item identifier is stored in c:name
; Usage: (c:item)
; RETURNS: type modifiers, in a list, possibly dotted pair
(def c:item (lambda nil
	(prog (c m)
		(c:get c)
		(cond
			((eq c '|*|) (setq m (cons 'ptr-to (c:item))))
			((eq c c:left-paren)
				(setq m (c:item))
				(insist c:right-paren))
			((c:ident c) (setq c:name c)))
		loop
		(c:get c)
		(cond
			((eq c '|[|)
				(setq m (cons (c:const-expr) m))
				(insist '|]|))
			((eq c c:left-paren)
				(setq m (cons (c:opt-args) m))
				(insist c:right-paren))
			(t (c:unget c) (return m)))
		(go loop)
)))

; Collect optional argument list of the form ident1, ident2, ...
; Usage: (c:opt-args)
; RETURNS: 'ftn-ret if no arguments or
;	   '(ident1 ident2 ...)
(def c:opt-args (lambda nil
	(prog (arglist)
		(cond
			((c:ident (c:get c)) (setq arglist (ncons c)))
			(t (c:unget c) (return 'ftn-ret)))
		loop
		(cond
			((and (eq (c:get c) '|,|) (c:ident (c:get c)))
				(nconc arglist (ncons c)))
			(t (c:unget c) (return arglist)))
		(go loop)
)))

; Get constant expression
; Currently only accepts integer constants
; Usage: (c:const-expr)
; RETURNS: Value of integer constant
(def c:const-expr (lambda nil
	(cond
		((fixp (c:get c)) c)
		(t (c:unget c) 0))
))

; Perform C declaration
; Usage: (c:declare s b i n)
; Where: s is the storage class
;	 b is the base type
;	 i is the item type modifier
;	 n is the item name (identifier)
; RETURNS: nil
(def c:declare (lambda (s b i n)
	(prog (c:curtype c:alignval)
		(setq
			c:curtype (cond
				((c:in 'c:base-types b) (eval (concat 'c:type b)))
				((c:in 'c:typedefed b) (cadr (get b 'c:global)))
				((dtpr b) (get (cadr b) (concat 'c: (car b) 'type)))
				(t (c:error "INTERNAL: nonexistent base type" b) nil))
			c:curtype (c:mktype c:curtype i))
		(cond
			((eq s 'typedef)
				(or (eq c:where 'at-outer)
					(c:error "typedef must be defined at outer level"))
				(c:defn c:name 'c:global (list 'typedef c:curtype))
				(c:add 'c:typedefed c:name))
			((eq c:where 'at-outer)
				(and (eq s 'register)
					(c:error "register declaration at outer level"))
				(c:defn c:name 'c:global (list 'var s c:curtype)))
			; A member has to be aligned BEFORE it is placed, not after.
			; In struct { int a; char b; int c; } the char left the offset
			; at 5 and c was placed there instead of at 8.  Union members
			; all start at zero, not at a running offset.  Note that
			; c:sizeof sets c:alignval as a side effect, so it has to run
			; before the offset is rounded up.
			((eq c:where 'in-agg)
				(prog (sz)
					(setq sz (c:sizeof c:curtype))
					(cond
						((eq aggtype 'struct)
							(setq c:offset (c:align c:offset 0 c:alignval))
							(c:defn c:name 'c:member
								(list c:aggname c:curtype c:offset))
							(setq c:offset (add c:offset sz)))
						(t
							(c:defn c:name 'c:member
								(list c:aggname c:curtype 0))
							(setq c:offset (max c:offset sz))))
					(setq c:structalign (max c:structalign c:alignval))))
))))

; Parse C function declaration
; Usage: (c:function)
; RETURNS: nil
(def c:function (lambda nil
))

; Insist that next token is ch
; Usage: (insist ch)
; NOTE: if next token is not ch, then complain else OK and return nil
(def insist (lambda (ch)
	(cond
		((eq (c:get c) ch) nil)
		(t (c:unget c) (c:error 'expected ch 'got c)))
))

; Find occurence of distinguished type where type = modifier + subtype
; If new type does not exist make occurence of distringuished type
; Usage: (c:findtype m s)
; where: m is type modifer
;	 s is distinguished subtype to be modified
; RETURNS: distinguished type
(def c:findtype (lambda (m s)
	(prog (l x snum)
		(cond ((null (setq l (get 'c:type m)))
			(putprop 'c:type (setq l (constype m s)) m)
			(return (cddr l))))
		(setq snum (maknum s))
		loop
		(and (eq s (setq x (cdddr l))) (return (cddr l)))
		(and (lessp (maknum x) snum) (setq l (cdr l)))
		(cond ((null (car l))
			(setq x (constype m s))
			(rplaca l x)
			(return (cddr x))))
		(setq l (car l))
		(go loop)
)))

; Contruct new type node
; Usage (constype m s)
; where m is an atom
;	s is a list
; RETURNS: `(nil nil ,m ,@s) or
;	   `(nil nil ,m) if s is nil
; PORTABILITY, not a bug fix: this read `(nil nil ,m).  PC-LISP has no
; backquote reader macro, so the form failed to read and decl.l stopped
; loading here -- leaving c:mktype, c:enum, c:agg and everything else
; below undefined.  (list nil nil m) is exactly equivalent given the
; rplacd on the next line.  This is the only backquote in the repository;
; if more appear, install a reader macro with setsyntax instead.
(def constype (lambda (m s)
	(prog (l)
		(setq l (list nil nil m))
		(rplacd (cddr l) s)
		(return l)
)))

; Return distinguished type from modifier list and base type
; function arguments are stored in c:args
; Usage: (c:mktype b m)
; where: b is base type (distinguished)
;	 m is list of modifiers
; RETURNS: distinguished type
(def c:mktype (lambda (b m)
	(cond ((dtpr (car m)) (setq c:args (car m)) (rplaca m 'ftn-ret)))
	(do
		((x b (c:findtype z x)) (y m) (z (car m) (car y)))
		((null y) x)
		(cond
			((dtpr z)
				(c:error "multiple function argument list")
				(setq z 'ftn-ret))
			; The setq ran first, so the DIMENSION recorded was the
			; symbol array-of-10 rather than the number 10, and c:sizeof
			; then multiplied by a symbol.
			((fixp z)
				(putprop (concat "array-of-" z) z 'c:arraydim)
				(setq z (concat "array-of-" z))))
		(setq y (cdr y))
)))

; Parse enum declaration
; if error occurs, dummy enum is declared
; if enum has not been previously elaborated, dummy elaboration is done
; Usage: (c:enum)
; Returns: nil
; The lookahead token has to be kept so it can be pushed back.  This read
; it with (c:token), discarded it, and then unget a literal '{' -- so a
; tagged enum reference such as "enum col x;" lost the token after the tag
; and injected a '{' that was never in the source.  c:agg below already
; did it correctly, with newc.  c:ungetc does not exist either; every
; other call site spells it c:unget.
(def c:enum (lambda nil
	(prog (newc)
		(return (cond
			((eq (c:get c) '{) (parseenum (mk-anon-name)))
			((c:ident c)
				(cond
					((eq (c:get newc) '{) (parseenum c))
					(t (c:unget newc) (def-agg-enum 'enum c))))
			(t
				(c:error "expected identifier or '{' after enum")
				(c:unget c)
				(def-agg-enum 'enum (mk-anon-name))))))))

; Parse enum elaboration
; enum elaborations are current accepted at all levels in the source file
; but declared globally
; Usage: (parseenum name)
; where: name is the name of the enum (possibly anon)
; RETURNS: '(enum name)
(def parseenum (lambda (name)
	; Both of these named the wrong thing: the diagnostic reported the
	; free variable c instead of the enum's name, and the elaboration was
	; recorded against c -- which at that point is the closing '}'.
	(and (c:in 'c:enumelab name)
		(c:error 'enum name "has already been defined"))
	(do ((c (c:token)) (i 0 (add1 i)))
		((eq c '}) (c:add 'c:enumelab name) (def-agg-enum 'enum name))
		(c:defn c 'c:global (list 'enum i))
		(cond
			((eq (c:get c) '}) nil)
			((eq c '|,|) (c:get c))
			(t (c:error "inserted ',' before" c)))
)))

; Define identifier and associated type in property list
; Usage: (c:defn n p v)
; where: n name
;	 p property list
;	 v value
; RETURNS: nil
(def c:defn (lambda (n p v)
	(cond
		((get n p) (c:error 'identifier n "defined elsewhere"))
		((c:ident n) (putprop n v p))
		(t (c:error "expected identifier, got" n)))
))

; Parse aggregate (struct or union) declaration
; if error occurs, dummy aggregate is declared
; Usage: (c:aggregate aggtype)
; where: aggtype is the type of the aggregate (struct or union)
; Returns: nil
(def c:agg (lambda (aggtype)
	(prog (newc)
		(cond
			((eq (c:get c) '{) (return (parseagg (mk-anon-name))))
			((c:ident c)
				(cond
					((eq (c:get newc) '{) (return (parseagg c)))
					(t
						(c:unget newc)
						(return (def-agg-enum aggtype c)))))
			(t
				(c:error "expected identifier or '{' after" aggtype)
				(c:unget c)
				(return (def-agg-enum aggtype (mk-anon-name)))))
)))

; Parse aggregate (struct or union) elaboration
; Usage: (parseagg aggname)
; where: name is the name of the aggregate (possibly anon)
; RETURNS: '(aggtype aggname)
; where: aggtype is a local lambda binding in c:agg -- the caller of this
; function
(def parseagg (lambda (aggname)
	(prog (aggelab c:aggname c:offset c:structalign)
		(setq
			aggelab (concat 'c: aggtype 'elab)
			c:aggname (def-agg-enum aggtype aggname)
			c:offset 0
			c:structalign 0)
		(and (c:in aggelab aggname)
				(c:error aggtype aggname "has already been defined"))
		(do ((c (c:token) (c:token)))
			((eq c '}) (c:add aggelab aggname))
			(c:unget c)
			(c:decl 'in-agg))
		(rplacd
			(cdr c:aggname)
			(list (c:align c:offset 0 c:structalign) c:structalign))
		(return c:aggname)
)))

; Make anonymous struct/enum/union name of the form file:line i.e.
; main.c:27
; Usage: (mk-anon-name)
; RETURNS: symbol created
(def mk-anon-name (lambda nil
	(concat c:filename ': c:lineno)
))

; Check identifier has no associated arguments
; If c:args if not an empty list then print error message
; Usage: (check-no-args)
; RETURNS: nil
(def check-no-args (lambda nil
	(and (dtpr c:args)
		(c:error 'variable c:name "cannot have argument list"))
	t
))

; Define aggregate or enum and put in property list (distinguished type)
; Usage: (def-agg-enum aet n)
; where	aet is the type of aggregate of enum
;	n is the name of identifier
;RETURNS: (list aet n)
(def def-agg-enum (lambda (aet n)
	(prog (l p)
		(setq p (concat 'c: aet 'type))
		(cond
			((setq l (get n p)) (return l))
			(t (putprop n (setq l (list aet n)) p) (return l)))
)))

; Get size of type list
; Usage: (c:sizeof typ)
; where	typ is the type list e.g. '(ptr-to ftn-ret int)
; RETURNS: sizeof(typ)
(def c:sizeof (lambda (typ)
	(prog (ca x)
		(setq ca (car typ) c:alignval 1)
		(return (cond
			((eq ca 'void) 0)
			((eq ca 'char) 1)
			; arm64: int is the machine word, 8 bytes.  Was 4 on the
			; VAX this was written for.
			((eq ca 'float) (setq c:alignval 4) 4)
			((eq ca 'double) (setq c:alignval 8) 8)
			((eq ca 'unsigned) (setq c:alignval 8) 8)
			((eq ca 'short) (setq c:alignval 2) 2)
			((memq ca '(ftn-ret int ptr-to enum))
				(setq c:alignval 8))
			((setq x (get ca 'c:arraydim))
				(product x (c:sizeof (cdr typ))))
			((or (eq ca 'struct) (eq ca 'union))
				(setq x (cdr typ))
				(cond
					((c:in (concat 'c: ca 'elab) (car x))
						(cadr x))
					(t (c:error ca (car x) 'undefined) 0)))
			(t (c:error "INTERNAL: unknown type or type modifier" ca))))
)))

; Align offset value
; Usage: (c:align old inc align)
; where	old is the old offset value
;	inc is the value to increment offset by
;	align is the alignment size of the new increment
; RETURNS: new offset, which is the old offset plus inc plus padding
;	so that inc is aligned at the proper align boundary
(def c:align (lambda (old inc align)
	(prog (tmp)
		; An aggregate with no members leaves c:structalign at 0, and mod
		; by 0 is a hard error.
		(and (zerop align) (setq align 1))
		(return (cond
			((zerop (setq tmp (mod old align))) (add old inc))
			(t (add old inc (diff align tmp)))))
)))
