; Semantic parser for Tiny C
; Written for CSHons Advanced Compiler Techniques 1987
; Name: Chris Tham
; SID: 8444828

(setq c:badcoerce "bad coercion in expression")
(setq c:badcomp "bad type in comparison expression")

(def c:exprsem (lambda (exprtree)
	(prog (op)
		(return (cond
			((dtpr exprtree)
				(setq op (car exprtree))
				(cond
					((c:in 'c:binop op) (apply
						(get op 'c:semfunc)
						(list op
							(c:exprsem (cadr exprtree))
							(c:exprsem (caddr exprtree)))))
					((c:in 'c:unop op) (c:unsem op
						(c:exprsem (cadr exprtree))))
					; EXTENSION: a float constant, carried as text
					((eq op 'fconst)
						(list nil 'fconst c:typedouble (cdr exprtree)))
					((eq op 'cast)
						(c:castsem (cdr exprtree)))
					; EXTENSION, not 1987: the conditional operator.
					((eq op 'cond-expr)
						(c:condsem
							(c:exprsem (cadr exprtree))
							(c:exprsem (caddr exprtree))
							(c:exprsem (cadddr exprtree))))
					((eq op 'call)
						(c:callsem (cdr exprtree)))
					((eq op 'function)
						(c:funcsem (cadr exprtree)))
					((eq op '|[|)
						(|c:[sem| op
							(c:exprsem (cadr exprtree))
							(c:exprsem (caddr exprtree))))
					((memq op '(|.| |->|)) (apply
						(get op 'c:semfunc)
						(list (c:exprsem (cadr exprtree)) (caddr exprtree))))
					(t (c:error "INTERNAL: unrecognized parse tree"))))
			((c:ident exprtree) (c:identsem exprtree))
			((fixp exprtree) (list nil 'integer c:typeint exprtree))
			((stringp exprtree) (list nil 'string c:typeptrtochar exprtree))
			(t (c:error "INTERNAL: illegal parse tree" exprtree)))))))

(def c:identsem (lambda (i)
	(prog (itype ihead ilist)
		(setq ilist (cond
			((setq itype (get i 'c:local))
				(cond
					; EXTENSION: a block-scope static is addressed by
					; its hidden file-scope name
					((eq (car itype) 'staticlocal)
						(list t 'global (cadr itype) (caddr itype)))
					(t (list t 'local (cadr itype) i))))
			((setq itype (get i 'c:arg))
				(list t 'arg (cadr itype) i))
			((setq itype (get i 'c:global))
				(setq ihead (car itype))
				(cond
					((eq ihead 'enum)
						(list nil 'integer c:typeint (cadr itype)))
					((eq ihead 'var)
						(list t 'global (caddr itype) i))
					(t (c:error "cannot use" i "as a variable"))))
			(t (c:error i "undefined"))))
		(setq itype (caddr ilist))
		(setq ihead (car itype))
		(return (cond
			; Implicit dereferencing
			; A function decays to a pointer to the function itself, but
			; an array decays to a pointer to its ELEMENT: a is &a[0], of
			; type int *, not int (*)[10].  Taking ptr-to of the array
			; type made a[i] yield the array type back, so that only
			; pointers, never arrays, could be subscripted.
			((eq ihead 'ftn-ret)
				(list nil '|u&| (c:findtype 'ptr-to itype) (cdr ilist)))
			((get ihead 'c:arraydim)
				(list nil '|u&|
					(c:findtype 'ptr-to (cdr itype)) (cdr ilist)))
			((eq ihead 'enum)
				(rplaca (cddr ilist) c:typeint)
				ilist)
			(t ilist))))))

(def |c:[sem| (lambda (op left right)
	(prog (type)
		(setq left (c:decay left))
		(setq type (caddr right))
		(setq right (c:convint right "bad index expression"))
		(setq type (caddr left))
		(or
			(eq (car type) 'ptr-to)
			(c:error "cannot index into expression of type" (caddr left)))
		; Scale the index by the size of what is pointed AT, not by the
		; size of the pointer, which was always 4.
		(return (list t '|->| (cdr type) (cdr left)
			(list '|*| c:typeint (cdr right)
				(list 'integer c:typeint (c:sizeof (cdr type)))))))))

; |c:->sem| expects a full semantic form, flag and all -- it strips the
; flag itself.  This handed it an already-stripped one, so it took the
; operand where it meant the type and rejected every s.m as "bad
; accessing of aggregate member".
(def |c:.sem| (lambda (left rident)
	(or
		(and (c:ident rident) (get rident 'c:member))
		(c:error rident "is not an aggregate member in expression"))
	(|c:->sem| (c:unsem '|u&| left) rident)))

(def |c:->sem| (lambda (left rident)
	(prog (rmem ltype)
		(or 
			(and
				(c:ident rident)
				(setq rmem (get rident 'c:member)))
			(c:error rident "is not an aggregate member in expression"))
		(setq left (cdr left))
		(setq ltype (cadr left))
		; the property may hold one entry (the 1987 writers) or a
		; list keyed by aggregate (a name that is a member of several
		; structs, as units' factor and dim are); pick this one's
		(or (fixp (caddr rmem))
			(setq rmem (assq (cdr ltype) rmem)))
		(or
			(and
				rmem
				(eq (car ltype) 'ptr-to)
				(eq (cdr ltype) (car rmem)))
			(c:error "bad accessing of aggregate member"))
		; EXTENSION: a bitfield member becomes a fieldref -- base,
		; container offset, bit offset, width -- read with sbfx and
		; written with bfi, never addressed.
		(cond
			((and (dtpr (cadr rmem)) (eq (car (cadr rmem)) 'c:bitfield))
				(return (list t 'fieldref c:typeint left (caddr rmem)
					(caddr (cadr rmem)) (cadr (cadr rmem))))))
		(return (list t '|->| (cadr rmem) left (caddr rmem))))))

(def c:boolsem (lambda (op left right)
	(list nil op c:typebool (c:makebool (cdr left)) (c:makebool (cdr right)))))

; EXTENSION, not 1987: pointers of one type compare with < <= > >= as
; well as == != -- K&R has it, and p >= s is how every string walk ends.
; The generated compare is signed, which is sound here because user
; space addresses on both targets keep bit 63 clear.
(def c:compsem (lambda (op left right)
	(prog (ltype rtype)
		(setq left (c:decay left) right (c:decay right))
		(setq ltype (caddr left) rtype (caddr right))
		(cond
			((and (eq ltype rtype) (eq (car ltype) 'ptr-to))
				(return (list nil op c:typebool (cdr left) (cdr right))))
			; EXTENSION: floating comparison, both sides in double
			((or (c:floatish ltype) (c:floatish rtype))
				(return (list nil op c:typebool
					(cdr (c:convdouble left c:badcomp))
					(cdr (c:convdouble right c:badcomp))))))
		; note: after conversion the operand types survive in the node,
		; and the code generator picks b.lo/b.hi when either is unsigned
		(setq
			left (c:convint left c:badcomp)
			right (c:convint right c:badcomp))
		(return (list nil op c:typebool (cdr left) (cdr right))))))

(def c:eqsem (lambda (op left right)
	(prog (ltype rtype)
		(setq left (c:decay left) right (c:decay right))
		(setq ltype (caddr left) rtype (caddr right))
		(or
			(and
				(eq (car ltype) 'ptr-to)
				(or (eq ltype rtype) (c:null right)))
			(and (eq (car rtype) 'ptr-to) (c:null left))
			(return (c:compsem op left right)))
		(return (list nil op c:typebool (cdr left) (cdr right))))))

(def |c:,sem| (lambda (op left right)
	(list nil op (caddr right) (cdr left) (cdr right))))

(def |c:=sem| (lambda (op left right)
	(prog (ltype rtype)
		(setq right (c:decay right))
		(setq ltype (caddr left) rtype (caddr right))
		(or
			(car left)
			(c:error "bad L-value in assignment"))
		; EXTENSION: storing into a bitfield is a read-modify-write
		(cond
			((eq (cadr left) 'fieldref)
				(setq right (c:convint right "illegal bitfield store"))
				(return (nconc (list nil 'lfield c:typeint)
					(cddr (cdr left))
					(ncons (cdr right))))))
		(cond
			((or (eq ltype c:typeint) (eq ltype c:typechar))
				(setq right (c:convint right "illegal assignment"))
				(and
					(eq ltype c:typechar)
					(setq op 'lchar ltype c:typeint)))
			; EXTENSION: unsigned slots take any integral value bit for
			; bit; short slots truncate on the way in like char does.
			((eq ltype c:typeunsigned)
				(setq right (c:convint right "illegal assignment"))
				(setq ltype c:typeunsigned))
			; an enum slot stores like an int slot
			((eq (car ltype) 'enum)
				(setq right (c:convint right "illegal assignment")))
			((eq ltype c:typeshort)
				(setq right (c:convint right "illegal assignment"))
				(setq op 'lshort ltype c:typeint))
			((eq ltype c:typeushort)
				(setq right (c:convint right "illegal assignment"))
				(setq op 'lshort ltype c:typeint))
			; EXTENSION: floating stores.  A double slot takes the value
			; as computed; a float slot narrows on the way in (lfloat).
			((eq ltype c:typedouble)
				(setq right (c:convdouble right "illegal assignment")))
			((eq ltype c:typefloat)
				(setq right (c:convdouble right "illegal assignment"))
				(setq op 'lfloat ltype c:typedouble))
			; EXTENSION (V7, not K&R-1978): whole-structure assignment.
			; Both sides must be objects of the SAME aggregate type; the
			; store is a block copy sized by the type.
			((and (eq ltype rtype)
			      (memq (car ltype) '(struct union)))
				; the source may be an object OR a struct-valued call,
				; whose value is the address of the callee's return
				; buffer (V7 convention: static, non-reentrant, honest)
				(or (car right) (eq (cadr right) 'call)
					(c:error "structure assignment needs an object"))
				(return (list nil 'sassign ltype
					(cdr left) (cdr right) (c:sizeof ltype))))
			((eq ltype rtype))
			((and (eq (car ltype) 'ptr-to) (c:null right)))
			; K&R's other direction: an int -- often a value that was
			; a pointer all along, back from an implicitly-declared
			; function like tsort's findloop -- stores into a pointer
			((and (eq (car ltype) 'ptr-to)
			      (memq rtype (list c:typeint c:typechar c:typebool
					c:typeunsigned c:typeshort)))
				(setq right (c:convint right "illegal assignment")))
			; ...and pointers of different breeds assign with a nod
			((and (eq (car ltype) 'ptr-to) (eq (car rtype) 'ptr-to)))
			(t (c:error "type mismatch in assignment")))
		(return (list nil op ltype (cdr left) (cdr right))))))

(def c:assopsem (lambda (op left right)
	(prog (ltype rtype)
		(setq ltype (caddr left) rtype (caddr right))
		(or
			(car left)
			(c:error "bad L-value in assop"))
		(return (cond
			; EXTENSION: compound assignment on a bitfield desugars to
			; field = field op rhs.  The base address computation is
			; evaluated twice; none of our bases have side effects.
			((eq (cadr left) 'fieldref)
				(|c:=sem| '|=| left
					(c:arithsem (c:assop2op op) left right)))
			; EXTENSION: d += x and friends, in double; a float lvalue
			; narrows on the store.  Only + - * / make sense.
			((c:floatish ltype)
				(cond
					((memq op '(|+=| |-=| |*=| |/=|))
						(list nil 'dblassop ltype op (cdr left)
							(cdr (c:convdouble right c:badcoerce))))
					(t (c:error "illegal operator on a floating lvalue")
					   (list nil 'dblassop ltype '|+=| (cdr left)
							(list 'fconst c:typedouble "0")))))
			((eq ltype c:typechar)
				(list nil 'charassop c:typeint op (cdr left)
					(cdr (c:convint right "illegal char assop"))))
			; EXTENSION: short read-modify-writes like char, two bytes
			((eq ltype c:typeshort)
				(list nil 'shortassop c:typeint op (cdr left)
					(cdr (c:convint right "illegal short assop"))))
			; EXTENSION: unsigned compound assignment -- the type rides
			; on the node so /= %= >>= pick the unsigned instructions
			((eq ltype c:typeunsigned)
				(list nil 'ptrassop ltype op (cdr left)
					(cdr (c:convint right c:badcoerce))))
			; Pointer difference
			((and
				(eq op '|-=|)
				(eq (car ltype) 'ptr-to)
				(eq ltype rtype))
				(list nil 'ptrassop ltype op (cdr left) (cdr right)))
			((or
				; Pointer addition / subtraction
				(and
					(memq op '(|+=| |-=|))
					(eq (car ltype) 'ptr-to))
				(eq ltype c:typebool)
				(eq ltype c:typeint))
				(list nil 'ptrassop ltype op (cdr left) (cdr
					(c:convint right "bad assop coercion"))))
			((eq ltype c:typeint)
				(list nil op ltype (cdr left) (cdr
					(c:convint right c:badcoerce))))
			(t (c:error "illegal assop L-value")))))))

; += -> + and so on, for the bitfield desugar
(def c:assop2op (lambda (op)
	(cond
		((eq op '|+=|) '|+|) ((eq op '|-=|) '|-|)
		((eq op '|*=|) '|*|) ((eq op '|/=|) '|/|)
		((eq op '|%=|) '|%|) ((eq op '|&=|) '|&|)
		((eq op '|\|=|) '|\||) ((eq op '|^=|) '|^|)
		((eq op '|<<=|) '|<<|) ((eq op '|>>=|) '|>>|)
		(t (c:error "bad assop" op) '|+|))))

(def c:arithsem (lambda (op left right)
	(prog (ltype rtype)
		(setq left (c:decay left) right (c:decay right))
		(setq ltype (caddr left) rtype (caddr right))
		(and (eq (car ltype) 'ptr-to) (return (cond
			; Pointer subtraction / difference
			((eq op '|-|)
				(cond
					; The difference of two pointers is an int (the
					; element count), not a pointer.  The element size
					; rides in the node because the type no longer
					; carries it.
					((eq ltype rtype)
						(list nil 'ptrdiff c:typeint (cdr left) (cdr right)
							(c:sizeof (cdr ltype))))
					; p - n emitted ptradd, so it ADDED.  ptrsub is
					; already listed in c:binops (fst.l) and was simply
					; never generated by anything.
					; the element size rides in the node: a cast
					; may lawfully retype the expression (v7 malloc
					; does), and the scale must survive that
					(t (list nil 'ptrsub ltype (cdr left)
						(cdr (c:convint right "illegal pointer subtraction"))
						(c:sizeof (cdr ltype))))))
			; Pointer addition
			((eq op '|+|) (list nil 'ptradd ltype (cdr left)
				(cdr (c:convint right "illegal pointer addition"))
				(c:sizeof (cdr ltype)))))))
		; EXTENSION: if either side is floating, both become double and
		; the result is double.  % stays integral, as K&R requires.
		(cond
			((and (or (c:floatish ltype) (c:floatish rtype))
			      (not (eq op '|%|)))
				(return (list nil op c:typedouble
					(cdr (c:convdouble left c:badcoerce))
					(cdr (c:convdouble right c:badcoerce))))))
		; EXTENSION: if either side is unsigned the result is unsigned
		; and division, remainder and right shift go the unsigned way --
		; the K&R conversion rule.  The bits of + - * & | ^ << do not
		; care.
		(setq left (c:convint left c:badcoerce)
		      right (c:convint right c:badcoerce))
		(cond
			((or (c:unsp (caddr left)) (c:unsp (caddr right)))
				(return (list nil op c:typeunsigned
					(cdr left) (cdr right)))))
		(return (list nil op c:typeint
			(cdr left) (cdr right))))))

; EXTENSION, not 1987: semantics of c ? a : b.  The condition becomes a
; boolean; the arms must agree the way assignment does -- same type, or
; both integerish (int, char coerced, bool), or pointer against the
; constant 0.  The result carries the common type and is never an lvalue.
(def c:condsem (lambda (c b1 b2)
	(prog (t1 t2 ty)
		(setq b1 (c:decay b1) b2 (c:decay b2))
		(setq t1 (caddr b1) t2 (caddr b2))
		(setq ty (cond
			((eq t1 t2) t1)
			((and (eq (car t1) 'ptr-to) (c:null b2)) t1)
			((and (eq (car t2) 'ptr-to) (c:null b1)) t2)
			; EXTENSION: floating arms ride in double
			((or (c:floatish t1) (c:floatish t2))
				(setq b1 (c:convdouble b1 "bad type in conditional"))
				(setq b2 (c:convdouble b2 "bad type in conditional"))
				c:typedouble)
			(t
				(setq b1 (c:convint b1 "bad type in conditional"))
				(setq b2 (c:convint b2 "bad type in conditional"))
				c:typeint)))
		(return (list nil 'cond-expr ty
			(c:makebool (cdr c)) (cdr b1) (cdr b2))))))

(def c:unsem (lambda (op expr)
	(prog (type)
		(setq type (caddr expr))
		(return (cond
			((and (eq op '|u&|) (car expr))
				(list nil op (c:findtype 'ptr-to type) (cdr expr)))
			; EXTENSION (V7): f().x -- the address of a struct-valued
			; call is the value the call already produced
			((and (eq op '|u&|) (c:aggp type) (eq (cadr expr) 'call))
				(list nil op (c:findtype 'ptr-to type) (cdr expr)))
			((and (eq op '|u*|)
			      (dtpr type)
			      (get (car type) 'c:arraydim))
				; *arr: the array decays first, K&R
				(c:unsem op (c:decay expr)))
			((and (eq op '|u*|) (eq (car type) 'ptr-to))
				(list t '|->| (cdr type) (cdr expr) 0))
			; EXTENSION: unary minus in double when the operand floats
			((and (eq op 'u-) (c:floatish type))
				(list nil op c:typedouble
					(cdr (c:convdouble expr c:badcoerce))))
			((memq op '(u- |~|))
				(list nil op c:typeint (cdr (c:convint expr c:badcoerce))))
			((eq op '|!|)
				(list nil op c:typebool (c:makebool (cdr expr))))
			; EXTENSION: ++/-- on a bitfield desugars like the assops;
			; the result is the new value (pre semantics; the parser
			; routes post forms here too, with post-value semantics
			; sacrificed for fields -- noted in PORTING.md)
			((eq (cadr expr) 'fieldref)
				(|c:=sem| '|=| expr
					(c:arithsem
						(cond ((memq op '(|++| |post++|)) '|+|) (t '|-|))
						expr
						(list nil 'integer c:typeint 1))))
			((and (car expr) (or
				(eq type c:typeint)
				(eq type c:typechar)
				(eq type c:typeshort)
				(eq type c:typeunsigned)
				(c:floatish type)
				(eq (car type) 'ptr-to)))
				; increment/decrement operators
				(list t op type (cdr expr)))
			(t (c:error "illegal unary operation")))))))

(def c:callsem (lambda (call)
	(prog (func type)
		(setq
			func (cdr (c:exprsem (car call)))
			type (cadr func))
		; EXTENSION, not a 1987 fix: allow a call through a pointer to a
		; function, so that a dispatch table can hold function addresses.
		(and
			(eq (car type) 'ptr-to)
			(dtpr (cdr type))
			(eq (car (cdr type)) 'ftn-ret)
			(setq type (cdr type)))
		(or (eq (car type) 'ftn-ret) (c:error "illegal function call"))
		(setq type (cdr type))
		(and (eq (car type) 'enum) (setq type c:typeint))
		; EXTENSION: float arguments are promoted to double -- the K&R
		; rule, and the only calling convention there is here.
		(return (nconc (list nil 'call type func)
			(mapcar '(lambda (arg)
					(prog (s2)
						(setq s2 (c:decay (c:exprsem arg)))
						(return (cond
							((c:floatish (caddr s2))
								(cdr (c:convdouble s2 "bad argument")))
							(t (cdr s2))))))
				(cdr call)))))))

(def c:funcsem (lambda (funcname)
	(and
		(or
			(get funcname 'c:local)
			(get funcname 'c:arg))
		(c:error "function name hidden by local or argument declaration"))
	; ftype was assigned without being bound here, leaking a global.
	(prog (fdecl ftype)
		(or
			(setq fdecl (get funcname 'c:global))
			(c:error "function undefined in expression"))
		(and
			(eq (car fdecl) 'var)
			(eq (car (setq ftype (caddr fdecl))) 'ftn-ret)
			(return (list t 'global ftype funcname)))
		(c:error funcname "is not a function"))))

; EXTENSION on top of the 1987 shape: casts between arithmetic types
; now CONVERT rather than merely retype.  (int)d truncates toward zero,
; (double)i widens, (float)d rounds through float precision and comes
; back as a double value, per K&R.  Pointer and integer casts keep the
; old retyping behaviour.
(def c:castsem (lambda (cexpr)
	(prog (sem expr type target)
		(setq target (car cexpr))
		(c:castable target)
		(setq sem (c:exprsem (cadr cexpr)))
		(setq expr (cdr sem))
		(setq type (cadr expr))
		(c:castable type)
		(return (cond
			((eq target c:typedouble)
				(cons nil (cdr (c:convdouble sem "bad cast"))))
			((eq target c:typefloat)
				(list nil 'fnarrow c:typedouble
					(cdr (c:convdouble sem "bad cast"))))
			((and (c:floatish type) (eq target c:typeint))
				(cons nil (cdr (c:convint sem "bad cast"))))
			((and (c:floatish type) (eq target c:typechar))
				(list nil 'sxtchar c:typeint
					(cdr (c:convint sem "bad cast"))))
			((eq type c:typechar)
				(rplaca (cdr expr) c:typeint)
				(list nil 'sxtchar c:typeint expr))
			(t
				(rplaca (cdr expr) target)
				(cons nil expr)))))))

(def c:castable (lambda (type)
	(cond
		((c:in 'c:casttype (car type)) t)
		(t (c:error "cannot cast type" type)))))

; EXTENSION, not 1987: floating point, K&R style.  All floating
; arithmetic happens in double; float is a storage width.  The compiler
; itself never computes with floats -- constants travel as text inside
; (fconst (double) "1.5e3") nodes and the assembler parses the spelling
; -- so the Lisp hosts need no flonums.
(def c:floatish (lambda (ty)
	(or (eq ty c:typedouble) (eq ty c:typefloat))))

; EXTENSION (V7): aggregates pass and return by value
(def c:aggp (lambda (ty)
	(and (dtpr ty) (memq (car ty) '(struct union)))))

; Produce a double-typed form: doubles pass, float objects are read and
; widened (rfloat), integers are converted (itod).
(def c:convdouble (lambda (expr errmsg)
	(prog (type)
		(setq type (caddr expr))
		(return (cond
			((eq type c:typedouble) expr)
			((eq type c:typefloat)
				(list (car expr) 'rfloat c:typedouble (cdr expr)))
			; EXTENSION: unsigned widens with ucvtf, not scvtf
			((eq type c:typeunsigned)
				(list nil 'utod c:typedouble (cdr expr)))
			(t (list nil 'itod c:typedouble
				(cdr (c:convint expr errmsg)))))))))

; EXTENSION: array-to-pointer decay in every rvalue context, the K&R
; rule.  The 1987 code decayed identifiers only, in c:identsem; member
; and subscripted arrays kept their array type and could not be passed
; or subscripted further.
(def c:decay (lambda (sem)
	(prog (ty)
		(setq ty (caddr sem))
		(return (cond
			((and (dtpr ty) (get (car ty) 'c:arraydim))
				(list nil '|u&| (c:findtype 'ptr-to (cdr ty)) (cdr sem)))
			(t sem))))))

(def c:convint (lambda (expr errmsg)
	(prog (type)
		(setq type (caddr expr))
		; These two read the free variable "right" where they meant the
		; parameter "expr".  It happened to work only when the caller had
		; a binding of that name in scope, as c:compsem does; anywhere
		; else it converted the wrong operand or failed outright.
		(return (cond
			((eq type c:typeint) expr)
			; K&R lets a pointer stand where an int is wanted -- the
			; word is the same width -- and 1979 code leans on it:
			; tsort compares list pointers with NULL through compsem,
			; sort files pointers in int cells.  The bits carry over.
			((eq (car type) 'ptr-to) expr)
			; an enum value is an int wearing a name tag (tsort keeps
			; the liveness of a node in an anonymous member enum)
			((eq (car type) 'enum) expr)
			((eq type c:typechar) (c:rchar expr))
			((eq type c:typebool) (c:btoi expr))
			; EXTENSION: unsigned passes through with its type intact --
			; the bits are the same; only operator selection differs and
			; the code generator keys that off the type.  short reads
			; promote to int like char.
			((eq type c:typeunsigned) expr)
			((eq type c:typeshort) (c:rshort expr))
			; EXTENSION: unsigned short reads zero-extend
			((eq type c:typeushort) (c:rushort expr))
			; EXTENSION: double narrows by truncation toward zero, the
			; K&R rule; a float object is read, widened, then truncated
			((eq type c:typedouble)
				(list nil 'dtoi c:typeint (cdr expr)))
			((eq type c:typefloat)
				(list nil 'dtoi c:typeint
					(cdr (c:convdouble expr errmsg))))
			(t (c:error errmsg)))))))

(def c:makebool (lambda (expr)
	(prog (type)
		(setq type (cadr expr))
		(return (cond
			((eq type c:typebool) expr)
			((or (eq type c:typeint) (eq (car type) 'ptr-to))
				(list '|!=| c:typebool expr
					(list 'integer c:typeint 0)))
			; c:rchar does (cdr expr) to drop the l-value flag, so it
			; wants a flagged form; c:convint hands it one.  c:makebool
			; is handed a FLAGLESS form, so the flag has to be put back.
			; Without this the cdr strips the OPERATOR instead, and the
			; operand comes out as ((char) base offset) -- not an lvalue,
			; and the address computation for while (*s) vanishes.
			((eq type c:typechar)
				(list '|!=| c:typebool (cdr (c:rchar (cons nil expr)))
					(list 'integer c:typeint 0)))
			; EXTENSION: unsigned and short conditions are integral
			((eq type c:typeunsigned)
				(list '|!=| c:typebool expr
					(list 'integer c:typeint 0)))
			((eq type c:typeshort)
				(list '|!=| c:typebool (cdr (c:rshort (cons nil expr)))
					(list 'integer c:typeint 0)))
			; EXTENSION: a floating condition compares against 0.0
			((c:floatish type)
				(list '|!=| c:typebool
					(cdr (c:convdouble (cons nil expr) "bad test"))
					(list 'fconst c:typedouble "0")))
			(t (c:error "illegal test expression")))))))

(def c:rchar (lambda (expr)
	(list nil 'rchar c:typeint (cdr expr))))

; EXTENSION: short reads promote to int, exactly as char does
(def c:rshort (lambda (expr)
	(list nil 'rshort c:typeint (cdr expr))))

(def c:rushort (lambda (expr)
	(list nil 'rushort c:typeint (cdr expr))))

; is this an integer-family type once promoted?
(def c:unsp (lambda (ty) (eq ty c:typeunsigned)))

(def c:btoi (lambda (expr)
	(rplaca (cddr expr) c:typeint)
	expr))

(def c:null (lambda (expr)
	(and
		(eq (cadr expr) 'integer)
		(zerop (cadddr expr)))))

