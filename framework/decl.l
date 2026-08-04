; decl.l -- Tiny C declaration parser (course framework version)
;
; RECONSTRUCTION. The original lived at /user1/other/brucee/lib/lisp/decl.
; See framework/README.md.
;
; This is deliberately close to the student's own decl.l in the repository
; root, because that file WAS a reimplementation of this one -- writing the
; declaration parser was the assignment. The differences are forced:
;
;  * No c:findtype, c:mktype or constype here. fst.l:160 loads type.l
;    before this file, and type.l owns those. The root decl.l carries its
;    own copies using an incompatible storage convention -- it keys the
;    type tree as (get 'c:type m) where type.l uses (get m 'c:type) -- which
;    is why the two files can never be loaded together.
;
;  * at-local and at-arg storage classes, which the root decl.l does not
;    handle. It only ever ran at outer level; function bodies were the
;    next assignment (its c:function is an empty stub at decl.l:132).
;
; Symbol table layout, fixed by how semp.l reads it:
;
;	c:global  (var <storage> <type>)     caddr is the type, semp.l:53
;	c:global  (typedef <type>)
;	c:global  (enum <value>)             semp.l:52
;	c:local   (local <type> <offset>)    cadr is the type, semp.l:45
;	c:arg     (arg <type> <offset>)      cadr is the type, semp.l:47
;	c:member  (<aggtype> <type> <off>)   semp.l:100-102

(setq c:left-paren '|(| c:right-paren '|)|)

;-----------------------------------------------------------------------
; Declarations
;-----------------------------------------------------------------------
; c:where is read as a free variable by c:declare below -- it is bound
; here and nowhere else. This only works in a dynamically scoped Lisp,
; and the same pattern appears at decl.l:116 in the student's version.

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
			((memq c '(struct union)) (c:agg c))
			((and (c:ident c) (c:in 'c:typedefed c)) c)
			(t (c:unget c) nil)))
		; A declaration with no base type and no storage class is not a
		; declaration at all; let the caller try something else.
		(cond
			((and (null s) (null b)) (return 'not-a-decl)))
		(c:get c)
		(cond
			((eq c '|;|) (return t))
			(t (c:unget c)))
	loop
		(setq c:args nil c:name nil)
		(setq i (c:item))
		; EXTENSION: a bitfield -- name : width, or : width for padding
		; -- inside an aggregate only
		(c:get c)
		(cond
			((and (eq c '|:|) (eq c:where 'in-agg))
				(c:declarefield s b i c:name (c:const))
				(go donedecl))
			(t (c:unget c)))
		(c:declare s b i c:name)
	donedecl
		; EXTENSION, not 1987: int x = f(y);  A local initialiser is
		; sugar for an assignment at the head of the block, so that is
		; literally what it becomes -- c:statlist picks c:linits up and
		; prepends them as expression statements.
		(c:get c)
		(cond
			; EXTENSION: an initialised block static -- col and deroff
			; keep state this way -- fills its hidden file-scope object
			; once, at load time, through the same constant-expression
			; machinery file scope uses.  Not an assignment per call.
			((and (eq c '|=|) (eq c:where 'at-local) (eq s 'static))
				(prog (g e)
					(setq g (caddr (get c:name 'c:local)))
					(setq e (assq g c:globals))
					(rplaca (cdddr e) (c:initialiser)))
				(c:get c))
			((and (eq c '|=|) (eq c:where 'at-local))
				(setq c:linits
					(nconc c:linits
						(ncons (list 'expr c:filename c:lineno
							(list '|=| c:name (c:binexpr 1))))))
				(c:get c)))
		(cond
			((eq c '|;|) (return t))
			((eq c '|,|) (go loop))
			(t (c:unget c) (return t)))
		(go loop))))

; The declarator. Returns the modifier list innermost-first, and leaves
; the declared name in c:name. Array bounds and argument lists accumulate
; in the order c:mktype wants to apply them.
(def c:item (lambda nil
	(prog (c m)
		(c:get c)
		(cond
			((eq c '|*|) (setq m (cons 'ptr-to (c:item))))
			((eq c c:left-paren)
				(setq m (c:item))
				(insist c:right-paren))
			((c:ident c) (setq c:name c))
			(t (c:unget c)))
	loop
		(c:get c)
		(cond
			((eq c '|[|)
				(setq m (cons (c:arraybound) m))
				(insist '|]|)
				(go loop))
			((eq c c:left-paren)
				(setq m (cons (c:opt-args) m))
				(insist c:right-paren)
				(go loop))
			(t (c:unget c) (return m))))))

; K&R parameter lists are just names -- the types come afterwards, in
; declarations between the ')' and the '{'. Returns ftn-ret for an empty
; list, otherwise the list of names, which c:mktype turns into ftn-ret
; while stashing the names in c:args.
(def c:opt-args (lambda nil
	(prog (arglist c)
		(c:get c)
		(cond
			((c:ident c) (setq arglist (ncons c)))
			(t (c:unget c) (return 'ftn-ret)))
	loop
		(c:get c)
		(cond
			((eq c '|,|)
				(c:get c)
				(cond
					((c:ident c) (nconc arglist (ncons c)) (go loop))
					(t (c:unget c)
					   (c:error "expected a parameter name")
					   (return arglist))))
			(t (c:unget c) (return arglist))))))

(def c:arraybound (lambda nil
	(prog (c)
		(c:get c)
		(cond
			((eq c '|]|) (c:unget c) (return 0))
			(t (c:unget c) (return (c:const)))))))

(def insist (lambda (ch)
	(prog (c)
		(c:get c)
		(cond
			((eq c ch) (return nil))
			(t (c:unget c) (return (c:error "expected" ch "got" c)))))))

;-----------------------------------------------------------------------
; Recording a declaration
;-----------------------------------------------------------------------

(def c:declare (lambda (s b i n)
	(prog (c:curtype c:alignval)
		(and (null n) (return nil))
		(setq
			c:curtype (cond
				((c:in 'c:base-types b) (eval (concat 'c:type b)))
				((c:in 'c:typedefed b) (cadr (get b 'c:global)))
				((dtpr b) (get (cadr b) (concat 'c: (car b) 'type)))
				((null b) c:typeint)		; K&R implicit int
				(t (c:error "INTERNAL: no such base type" b) c:typeint))
			c:curtype (c:mktype c:curtype i))
		(return (cond
			((eq s 'typedef)
				(or (eq c:where 'at-outer)
					(c:error "typedef must be at outer level"))
				(c:defn n 'c:global (list 'typedef c:curtype))
				(c:add 'c:typedefed n))
			((eq c:where 'at-outer)
				(and (eq s 'register)
					(c:error "register declaration at outer level"))
				; EXTENSION: char x[] = "s" and T x[] = {...} take their
				; dimension from the initialiser, per K&R.
				(and c:initval
					(setq c:curtype (c:initsize c:curtype c:initval)))
				(c:defn n 'c:global (list 'var s c:curtype))
				; Remember it for the code generator, which has to emit
				; storage for every file-scope object that is defined
				; here rather than merely declared extern.
				(or (eq s 'extern)
					(setq c:globals
						(nconc c:globals
							(ncons (list n s c:curtype c:initval)))))
				t)
			; EXTENSION: a block-scope static is a file-scope object with
			; a hidden name -- storage under fn.name, reached through
			; this scope's c:local entry.  v7's _filbuf smallbuf and the
			; interpreter's cell pool both live on this.  The entry goes
			; on c:locals too, so c:popscope forgets it with the rest.
			((and (eq c:where 'at-local) (eq s 'static))
				(prog (g)
					(setq g (concat c:curfn '|.| n))
					(c:defn n 'c:local
						(list 'staticlocal c:curtype g))
					(setq c:globals
						(nconc c:globals
							(ncons (list g 'static c:curtype nil))))
					(setq c:locals (cons n c:locals))
					(return t)))
			; EXTENSION: extern declarations and function declarations at
			; block scope refer to file-scope objects -- they get no frame
			; slot, and vanish silently if the name is already known.
			((and (eq c:where 'at-local)
			      (or (eq s 'extern) (eq (car c:curtype) 'ftn-ret)))
				(or (get n 'c:global)
					(c:defn n 'c:global (list 'var 'extern c:curtype)))
				t)
			((eq c:where 'at-local)
				; EXTENSION: local names are function-flat here.  od
				; declares unsigned short sn in two disjoint case-arm
				; blocks; the same type reuses the same slot.  A
				; redeclaration at a DIFFERENT type is still refused.
				(cond
					((and (get n 'c:local)
					      (eq (car (get n 'c:local)) 'local)
					      (eq (cadr (get n 'c:local)) c:curtype))
						(return t)))
				(c:defn n 'c:local (list 'local c:curtype c:localoff))
				(setq c:localoff
					(c:align c:localoff (c:sizeof c:curtype) c:alignval))
				(setq c:locals (cons n c:locals))
				t)
			((eq c:where 'at-arg)
				; K&R adjusts an array parameter to a pointer to its
				; element (echo declares char *argv[] and then says
				; argv++), and a function parameter to a pointer
				(and (get (car c:curtype) 'c:arraydim)
					(setq c:curtype (c:findtype 'ptr-to (cdr c:curtype))))
				; The name is already on c:args from the K&R parameter
				; list; this fills in its type.
				(c:defn n 'c:arg (list 'arg c:curtype 0))
				t)
			; A member has to be aligned BEFORE it is placed, not after:
			; in struct { int a; char b; int c; } the char leaves the
			; offset at 5, and c belongs at 8. Note that c:sizeof sets
			; c:alignval as a side effect, so it must run first.
			((eq c:where 'in-agg)
				(prog (sz)
					; an ordinary member closes any open bitfield container
					(setq c:bitpos -1)
					(setq sz (c:sizeof c:curtype))
					(cond
						((eq aggtype 'struct)
							(setq c:offset (c:align c:offset 0 c:alignval))
							(c:addmember n
								(list c:aggname c:curtype c:offset))
							; the ordered member list drives braced
							; initialisers in the code generator
							(setq c:memberlist
								(nconc c:memberlist
									(ncons (list n c:curtype c:offset))))
							(setq c:offset (sum c:offset sz)))
						(t
							; every union member starts at zero
							(c:addmember n (list c:aggname c:curtype 0))
							(setq c:memberlist
								(nconc c:memberlist
									(ncons (list n c:curtype 0))))
							(setq c:offset (max c:offset sz))))
					(setq c:structalign (max c:structalign c:alignval))
					(return t)))
			(t (c:error "INTERNAL: bad declaration context" c:where)))))))

; A definition may replace a prior EXTERN declaration -- function or
; data.  That covers a forward declaration and its definition, the
; implicit extern that expr.l creates for a name called before it is
; defined (see msgs), and the multi-file idiom where bl.h declares
; extern int bsp; and eval.c then defines int bsp;  Redefinition of a
; DEFINED object is still caught.
(def c:implicitfn (lambda (old)
	(and
		(dtpr old)
		(eq (car old) 'var)
		(or
			(eq (cadr old) 'extern)
			(and (dtpr (caddr old))
			     (eq (car (caddr old)) 'ftn-ret))))))

; EXTENSION: K&R bitfields.  Fields pack LSB-first into 8-byte int
; containers; a field that will not fit, or a :0, closes the container.
; A named field's member entry is (aggname (c:bitfield width bitoff)
; containeroffset) -- the (c:bitfield ...) sitting in type position is
; the flag |c:->sem| dispatches on.  Address-of a field is impossible
; because fieldref never becomes an addressable object.
(def c:declarefield (lambda (s b i n w)
	(prog nil
		(and i (c:error "a bitfield cannot have type modifiers"))
		(or (memq b '(int unsigned))
			(c:error "bitfields must be int or unsigned"))
		(and (eq aggtype 'union)
			(c:error "bitfields in a union are not supported"))
		(cond
			((zerop w)
				(setq c:bitpos -1)
				(return t))
			((or (lessp w 0) (greaterp w 64))
				(c:error "bad bitfield width" w)
				(return t)))
		(cond
			((or (lessp c:bitpos 0) (greaterp (sum c:bitpos w) 64))
				(setq c:offset (c:align c:offset 0 8))
				(setq c:bitbase c:offset)
				(setq c:offset (sum c:offset 8))
				(setq c:bitpos 0)
				(setq c:structalign (max c:structalign 8))))
		(cond
			(n
				(c:addmember n
					(list c:aggname (list 'c:bitfield w c:bitpos) c:bitbase))
				(setq c:memberlist
					(nconc c:memberlist
						(ncons (list n (list 'c:bitfield w c:bitpos)
							c:bitbase))))))
		(setq c:bitpos (sum c:bitpos w))
		(return t))))

; EXTENSION: one name may be a member of any number of aggregates --
; units gives factor and dim to struct table and struct prefix alike,
; as all 1979 C does.  The property holds a list of entries keyed by
; aggregate; a second member of the SAME aggregate is still an error.
(def c:addmember (lambda (n e)
	(prog (old)
		(setq old (get n 'c:member))
		; an entry from the older single-entry writers reads as one
		(and old (fixp (caddr old)) (setq old (ncons old)))
		(cond
			((and old (assq (car e) old))
				(c:error 'member n "already defined"))
			(t (putprop n (cons e old) 'c:member)))
		(return t))))

(def c:defn (lambda (n p v)
	(cond
		((null n) nil)
		((and (get n p) (not (c:implicitfn (get n p))))
			(c:error 'identifier n "already defined"))
		((c:ident n) (putprop n v p))
		(t (c:error "expected an identifier, got" n)))))

;-----------------------------------------------------------------------
; enum
;-----------------------------------------------------------------------

(def c:enum (lambda nil
	(prog (c)
		(c:get c)
		(return (cond
			((eq c '|{|) (parseenum (mk-anon-name)))
			((c:ident c)
				(prog (nx)
					(c:get nx)
					(return (cond
						((eq nx '|{|) (parseenum c))
						(t (c:unget nx) (def-agg-enum 'enum c))))))
			(t
				(c:error "expected an identifier or { after enum")
				(c:unget c)
				(def-agg-enum 'enum (mk-anon-name))))))))

(def parseenum (lambda (name)
	(prog (c i)
		(and (c:in 'c:enumelab name)
			(c:error 'enum name "already defined"))
		(setq i 0)
	loop
		(c:get c)
		(cond
			((eq c '|}|)
				(c:add 'c:enumelab name)
				(return (def-agg-enum 'enum name))))
		(cond
			((c:ident c)
				(prog (nx)
					(c:get nx)
					(cond
						((eq nx '|=|) (setq i (c:const)))
						(t (c:unget nx))))
				(c:defn c 'c:global (list 'enum i))
				(setq i (add1 i)))
			(t (c:error "expected an enumerator, got" c)))
		(c:get c)
		(cond
			((eq c '|,|) (go loop))
			((eq c '|}|)
				(c:add 'c:enumelab name)
				(return (def-agg-enum 'enum name)))
			(t (c:error "expected , or } in enum, got" c) (go loop))))))

;-----------------------------------------------------------------------
; struct and union
;-----------------------------------------------------------------------

(def c:agg (lambda (aggtype)
	(prog (c nx)
		(c:get c)
		(return (cond
			((eq c '|{|) (parseagg (mk-anon-name)))
			((c:ident c)
				(c:get nx)
				(cond
					((eq nx '|{|) (parseagg c))
					(t (c:unget nx) (def-agg-enum aggtype c))))
			(t
				(c:error "expected an identifier or { after" aggtype)
				(c:unget c)
				(def-agg-enum aggtype (mk-anon-name))))))))

; aggtype is read as a free variable here and in c:declare above; it is
; bound by c:agg, this function's caller.
(def parseagg (lambda (aggname)
	(prog (aggelab c:aggname c:offset c:structalign c c:memberlist
	       c:bitpos c:bitbase)
		(setq c:bitpos -1)		; no bitfield container open
		(setq
			aggelab (concat 'c: aggtype 'elab)
			c:aggname (def-agg-enum aggtype aggname)
			c:offset 0
			c:structalign 1)
		(and (c:in aggelab aggname)
			(c:error aggtype aggname "already defined"))
	loop
		(c:get c)
		(cond
			((eq c '|}|)
				(c:add aggelab aggname)
				(putprop aggname c:memberlist 'c:members)
				(rplacd (cdr c:aggname)
					(list (c:align c:offset 0 c:structalign) c:structalign))
				(return c:aggname))
			((eq c 'c:eof)
				(c:error "end of file in" aggtype aggname)
				(return c:aggname))
			(t (c:unget c) (c:decl 'in-agg) (go loop))))))

(def mk-anon-name (lambda nil
	(concat c:filename '|:| c:lineno)))

(def def-agg-enum (lambda (aet n)
	(prog (l p)
		(setq p (concat 'c: aet 'type))
		(return (cond
			((setq l (get n p)) l)
			(t (putprop n (setq l (list aet n)) p) l))))))

;-----------------------------------------------------------------------
; Sizes and alignment
;-----------------------------------------------------------------------
; arm64 (LP64) sizes.  The 1987 target was a VAX, where char was 1 byte
; and everything else a 4 byte word; see git history for that version.
;
; int is 8 bytes here, not 4.  That is a retargeting decision, not an
; oversight: K&R defines int as "the natural size of the machine", and on
; arm64 that is 64 bits.  It also has a consequence that matters -- Tiny C
; has no long, so int is the ONLY integer type, and unless it is as wide
; as a pointer no program in this language can hold an address in an
; integer.  A Lisp cannot be written without that.
;
; c:alignval is set as a side effect, which is how c:declare learns the
; alignment.

(def c:sizeof (lambda (typ)
	(prog (ca x)
		(setq ca (car typ) c:alignval 1)
		(return (cond
			((eq ca 'void) 0)
			((eq ca 'char) 1)
			((eq ca 'c:bool) (setq c:alignval 8) 8)
			; EXTENSION: K&R floating types
			((eq ca 'float) (setq c:alignval 4) 4)
			((eq ca 'double) (setq c:alignval 8) 8)
			; EXTENSION: unsigned is int-sized; short is a 16-bit width
			((eq ca 'unsigned) (setq c:alignval 8) 8)
			((eq ca 'short) (setq c:alignval 2) 2)
			((eq ca 'ushort) (setq c:alignval 2) 2)
			((memq ca '(ftn-ret int ptr-to enum)) (setq c:alignval 8) 8)
			((setq x (get ca 'c:arraydim))
				(times x (c:sizeof (cdr typ))))
			((memq ca '(struct union))
				(setq x (cdr typ))
				(cond
					((c:in (concat 'c: ca 'elab) (car x))
						(setq c:alignval (caddr x))
						(cadr x))
					(t (c:error ca (car x) "is undefined") 0)))
			(t (c:error "INTERNAL: unknown type modifier" ca) 0))))))

; An array declared [] with an initialiser gets its dimension from the
; element count -- or the string length plus its NUL. Declarations
; without an initialiser keep dimension 0 (extern char x[]; is legal
; and sizeless, as in K&R).
(def c:initsize (lambda (ty v)
	(prog (d n m)
		(setq d (get (car ty) 'c:arraydim))
		(cond ((or (null d) (not (zerop d))) (return ty)))
		; braces may enclose the string: char dayw[] = { "..." }
		(and (eq (car v) 'init-list)
		     (null (cdr (cadr v)))
		     (eq (car (car (cadr v))) 'init-str)
		     (setq v (car (cadr v))))
		(setq n (cond
			((eq (car v) 'init-str)
				(add1 (length (explode (cadr v)))))
			((eq (car v) 'init-list) (length (cadr v)))
			(t 1)))
		(setq m (concat 'array-of- n))
		(putprop m n 'c:arraydim)
		(return (c:findtype m (cdr ty))))))

; Round old up to a multiple of align, then add inc.
(def c:align (lambda (old inc align)
	(prog (tmp)
		(and (zerop align) (setq align 1))
		(setq tmp (mod old align))
		(return (cond
			((zerop tmp) (sum old inc))
			(t (sum old inc (diff align tmp))))))))

(def check-no-args (lambda nil
	(and (dtpr c:args)
		(c:error 'variable c:name "cannot have an argument list"))
	t))
