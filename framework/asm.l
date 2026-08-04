; asm.l -- arm64 code generator for Tiny C
;
; The 1987 original targeted a VAX and is gone; only three stub names
; survived (fst.l:178, under "simulate asm primitives"). Those names and
; their meaning are kept -- a:globl, a:comm, a:lcomm -- but everything
; else here is new work for a new target, not a reconstruction. See
; framework/README.md.
;
; Output is Apple/Mach-O arm64 assembly, assembled and linked by clang:
;
;	(a:gen defs "out.s")
;	cc out.s -o prog
;
; STRATEGY. A single accumulator, x0, with a push-down stack for the left
; operand of a binary operator. Nothing is kept in registers across a
; statement. That is slow and it is also the easiest thing to get right,
; which matters more here: the compiler has no optimiser to hide behind
; and every value has exactly one home.
;
; INPUT. The semantic forms that sem2.l and semp.l produce. An identifier
; form -- (local T n), (arg T n), (global T n) -- and (-> T base off)
; designate an OBJECT, not a value; whether that means its address or its
; contents depends on context, which is why there are two generators:
;
;	a:addr	leaves the object's address in x0
;	a:val	leaves the object's contents in x0
;
; FRAME. x29 is the frame pointer. Parameters and locals are laid out by
; a:frame at negative offsets from it, and the incoming argument
; registers are spilled to their slots on entry.
;
;	stp x29, x30, [sp, #-16]!
;	mov x29, sp
;	sub sp, sp, #framesize
;
; The push-down stack uses 16-byte units so that sp stays 16-aligned at
; every call, as the ABI requires.

;-----------------------------------------------------------------------
; Output
;-----------------------------------------------------------------------

; TARGET.  'macos (Mach-O) or 'linux (ELF), both arm64.  The ABI is
; AAPCS64 either way; what differs is spelling -- the underscore on
; symbol names, section directives, page-relative addressing syntax,
; and whether .comm alignment is a power of two (Mach-O) or bytes
; (ELF).  bin/cc sets this from uname via (a:settarget 'linux).
(setq a:target 'macos)

(def a:settarget (lambda (x) (setq a:target x)))

(setq a:port nil)			; nil means standard output
(setq a:strings nil)			; (label . text) for string literals
(setq a:floats nil)			; (label . text) for float constants
(setq a:labno 0)
(setq a:frametab nil)			; name -> (kind type offset)
(setq a:framesize 0)
(setq a:retlab nil)
(setq a:brklab nil)
(setq a:contlab nil)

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
	(cond
		((eq a:target 'macos) (concat '_ v))
		(t v))))

(def a:newlab (lambda nil
	(setq a:labno (add1 a:labno))
	(concat 'L a:labno)))

(def a:label (lambda (l) (a:out l ":")))

;-----------------------------------------------------------------------
; Storage declaration directives
;-----------------------------------------------------------------------
; The three names kept from fst.l:178, now emitting rather than
; discarding. .comm takes an alignment as a power of two.

(def a:globl (lambda (v) (a:out "	.globl	" (a:name v))))
; Mach-O .comm alignment is a power of two; ELF takes bytes.
(def a:commalign (lambda (sz)
	(cond
		((eq a:target 'macos) (a:log2 sz))
		((greaterp sz 7) 8)
		(t sz))))

(def a:comm  (lambda (v s) (a:out "	.comm	" (a:name v) "," s "," (a:commalign s))))
; ELF's .lcomm takes no alignment operand; spell it .local + .comm,
; which is what gas produces for a static object anyway.
(def a:lcomm (lambda (v s)
	(cond
		((eq a:target 'macos)
			(a:out "	.lcomm	" (a:name v) "," s "," (a:commalign s)))
		(t
			(a:out "	.local	" (a:name v))
			(a:out "	.comm	" (a:name v) "," s "," (a:commalign s))))))

(def a:log2 (lambda (n)
	(cond
		((greaterp n 7) 3)
		((greaterp n 3) 2)
		((greaterp n 1) 1)
		(t 0))))

;-----------------------------------------------------------------------
; Immediates
;-----------------------------------------------------------------------
; mov only takes 16 bits, so anything wider is built with movk. Negative
; values are handled by masking the two's complement representation --
; the chunks come out right whatever the sign.

(def a:imm (lambda (r n)
	(prog (c0 c1 c2 c3)
		(setq
			c0 (boole 1 n 65535)
			c1 (boole 1 (lsh n -16) 65535)
			c2 (boole 1 (lsh n -32) 65535)
			c3 (boole 1 (lsh n -48) 65535))
		(a:out "	movz	" r ", #" c0)
		(and (greaterp c1 0) (a:out "	movk	" r ", #" c1 ", lsl #16"))
		(and (greaterp c2 0) (a:out "	movk	" r ", #" c2 ", lsl #32"))
		(and (greaterp c3 0) (a:out "	movk	" r ", #" c3 ", lsl #48"))
		(return nil))))

; arm64 add/sub immediates stop at 4095; anything larger is built in
; x16, the platform scratch register.  Frames get big fast here -- one
; JBLEN buffer is a kilobyte.

(def a:addsub (lambda (ins dst src n)
	(cond
		((greaterp n 4095)
			(a:imm "x16" n)
			(a:out "	" ins "	" dst ", " src ", x16"))
		(t (a:out "	" ins "	" dst ", " src ", #" n)))))

(def a:push (lambda nil (a:out "	str	x0, [sp, #-16]!")))
(def a:pop  (lambda (r) (a:out "	ldr	" r ", [sp], #16")))

; FLOATING POINT.  All floating values live in d0, the second
; accumulator; the same 16-byte push-down stack carries spills.  The
; semantic layer guarantees every floating operand reaches here as a
; double -- floats exist only in storage.
(def a:dblp (lambda (ty) (eq ty c:typedouble)))
(def a:shortp (lambda (ty)
	(or (eq ty c:typeshort) (eq ty c:typeushort))))
(def a:ushortp (lambda (ty) (eq ty c:typeushort)))
(def a:aggp (lambda (ty)
	(and (dtpr ty) (memq (car ty) '(struct union)))))

; copy sz bytes from [src] to [dst], unrolled; x10 is scratch
(def a:blockcopy (lambda (dst src sz)
	(prog (off)
		(setq off 0)
		(do () ((greaterp (sum off 8) sz))
			(a:out "	ldr	x10, [" src ", #" off "]")
			(a:out "	str	x10, [" dst ", #" off "]")
			(setq off (sum off 8)))
		(do () ((greaterp (add1 off) sz))
			(a:out "	ldrb	w10, [" src ", #" off "]")
			(a:out "	strb	w10, [" dst ", #" off "]")
			(setq off (add1 off)))
		(return nil))))
(def a:unsp (lambda (ty) (eq ty c:typeunsigned)))
(def a:pushd (lambda nil (a:out "	str	d0, [sp, #-16]!")))
(def a:popd  (lambda (r) (a:out "	ldr	" r ", [sp], #16")))

;-----------------------------------------------------------------------
; Types
;-----------------------------------------------------------------------

(def a:size (lambda (ty) (c:sizeof ty)))

(def a:align (lambda (ty)
	(prog (c:alignval)
		(c:sizeof ty)
		(return c:alignval))))

(def a:charp (lambda (ty) (eq (car ty) 'char)))

; the size of what a pointer points at, for scaling pointer arithmetic
(def a:elemsize (lambda (ty)
	(cond
		((eq (car ty) 'ptr-to) (c:sizeof (cdr ty)))
		(t 1))))

;-----------------------------------------------------------------------
; Frame layout
;-----------------------------------------------------------------------
; frame is ((name kind type) ...) in declaration order, from stat.l.
; Each entry gets a slot; the object lives at [x29, #-offset].

(def a:frame (lambda (frame)
	(prog (off e sz al)
		(setq off 0 a:frametab nil)
		(do ((l frame (cdr l)))
			((null l))
			(setq e (car l))
			(setq sz (c:sizeof (caddr e)))
			(setq al (a:align (caddr e)))
			(setq off (c:align off sz al))
			(setq a:frametab
				(cons (list (car e) (cadr e) (caddr e) off) a:frametab)))
		(setq a:framesize (c:align off 0 16))
		(return a:framesize))))

; extern data: declared extern here, defined in another image
(def a:externdata (lambda (n)
	(prog (d)
		(setq d (get n 'c:global))
		(return (and
			(dtpr d)
			(eq (car d) 'var)
			(eq (cadr d) 'extern)
			(not (eq (car (caddr d)) 'ftn-ret)))))))

; page-relative address of a symbol into x0, per target syntax
(def a:pageaddr (lambda (n)
	(cond
		((eq a:target 'macos)
			(a:out "	adrp	x0, " n "@PAGE")
			(a:out "	add	x0, x0, " n "@PAGEOFF"))
		(t
			(a:out "	adrp	x0, " n)
			(a:out "	add	x0, x0, :lo12:" n)))))

(def a:gotaddr (lambda (n)
	(cond
		((eq a:target 'macos)
			(a:out "	adrp	x0, " n "@GOTPAGE")
			(a:out "	ldr	x0, [x0, " n "@GOTPAGEOFF]"))
		(t
			(a:out "	adrp	x0, :got:" n)
			(a:out "	ldr	x0, [x0, :got_lo12:" n "]")))))

(def a:slot (lambda (n)
	(prog (l)
		(do ((x a:frametab (cdr x)))
			((null x))
			(and (eq (caar x) n) (return (setq l (car x)))))
		(return l))))

;-----------------------------------------------------------------------
; Addresses
;-----------------------------------------------------------------------
; a:addr leaves the address of an object in x0.

(def a:addr (lambda (e)
	(prog (op s)
		(setq op (car e))
		(return (cond
			((memq op '(local arg))
				(setq s (a:slot (caddr e)))
				(cond
					((null s) (c:error "asm: no frame slot for" (caddr e)))
					(t (a:addsub "sub" "x0" "x29" (cadddr s)))))
			; data DEFINED in this file is addressed directly; data that
			; only an extern declaration vouches for lives in some dylib
			; and must come through the GOT -- __stderrp is the canonical
			; case.  The linker rejects direct fixups against it.
			((eq op 'global)
				(cond
					((a:externdata (caddr e)) (a:gotaddr (a:name (caddr e))))
					(t (a:pageaddr (a:name (caddr e))))))
			; (-> type base offset): the object at base + offset
			((eq op '|->|)
				(a:val (caddr e))
				(cond
					((and (fixp (cadddr e)) (zerop (cadddr e))) nil)
					((fixp (cadddr e))
						(a:addsub "add" "x0" "x0" (cadddr e)))
					(t
						(a:push)
						(a:val (cadddr e))
						(a:pop "x1")
						(a:out "	add	x0, x1, x0"))))
			; a struct-valued call: its value already is an address
			; (the callee's static return buffer, V7 style)
			((and (eq op 'call) (a:aggp (cadr e))) (a:val e))
			; the operand of rchar is itself an object
			((eq op 'rchar) (a:addr (caddr e)))
			((eq op 'u&) (a:addr (caddr e)))
			(t (c:error "asm: not an lvalue" op)))))))

;-----------------------------------------------------------------------
; Values
;-----------------------------------------------------------------------

(def a:load (lambda (ty)
	(cond
		((a:charp ty) (a:out "	ldrsb	x0, [x0]"))
		((a:ushortp ty) (a:out "	ldrh	w0, [x0]"))
		((a:shortp ty) (a:out "	ldrsh	x0, [x0]"))
		((a:dblp ty) (a:out "	ldr	d0, [x0]"))
		(t (a:out "	ldr	x0, [x0]")))))

(def a:store (lambda (ty reg)
	(cond
		((a:charp ty) (a:out "	strb	" reg ", [x0]"))
		(t (a:out "	str	" reg ", [x0]")))))

(def a:val (lambda (e)
	(prog (op ty)
		(setq op (car e) ty (cadr e))
		(return (cond
			((eq op 'integer) (a:imm "x0" (caddr e)))
			((eq op 'string) (a:strlit (caddr e)))
			; an aggregate's value is its address: struct arguments pass
			; the pointer, and the callee copies (EXTENSION: V7)
			((and (memq op '(local arg global |->|)) (a:aggp ty))
				(a:addr e))
			((memq op '(local arg global))
				(a:addr e)
				(a:load ty))
			; an object of function type has no contents to load: its
			; value IS its address.  (*p->fn)(x) reaches here as a ->
			; node of ftn-ret type, and loading 8 bytes from the entry
			; point would hand blr an instruction word.
			((and (eq op '|->|) (eq (car ty) 'ftn-ret))
				(a:addr e))
			((eq op '|->|)
				(a:addr e)
				(a:load ty))
			((eq op 'u&) (a:addr (caddr e)))
			; ---- floating point (EXTENSION) ----
			; a constant is a labelled .double in the pool, by spelling
			((eq op 'fconst) (a:fconst (caddr e)))
			; int value -> double value
			((eq op 'itod)
				(a:val (caddr e))
				(a:out "	scvtf	d0, x0"))
			; double value -> int value, truncating toward zero
			((eq op 'dtoi)
				(a:val (caddr e))
				(a:out "	fcvtzs	x0, d0"))
			; read a float object, widening to double
			((eq op 'rfloat)
				(a:addr (caddr e))
				(a:out "	ldr	s0, [x0]")
				(a:out "	fcvt	d0, s0"))
			; squeeze a double through float precision, back as double
			((eq op 'fnarrow)
				(a:val (caddr e))
				(a:out "	fcvt	s0, d0")
				(a:out "	fcvt	d0, s0"))
			((eq op 'dblassop) (a:dblassop e))
			; short in an int context: same story as char, two bytes
			((eq op 'rshort)
				(cond
					((memq (car (caddr e)) '(local arg global |->|))
						(a:addr (caddr e))
						(a:out "	ldrsh	x0, [x0]"))
					(t
						(a:val (caddr e))
						(a:out "	sxth	x0, w0"))))
			; and its unsigned face: zero-extend
			((eq op 'rushort)
				(cond
					((memq (car (caddr e)) '(local arg global |->|))
						(a:addr (caddr e))
						(a:out "	ldrh	w0, [x0]"))
					(t
						(a:val (caddr e))
						(a:out "	uxth	w0, w0"))))
			; unsigned value -> double value
			((eq op 'utod)
				(a:val (caddr e))
				(a:out "	ucvtf	d0, x0"))
			((eq op 'shortassop) (a:assop e))
			; bitfields: read with sign-extract, write by insert
			; (nil fieldref T base coff boff w)
			((eq op 'fieldref)
				(a:val (caddr e))
				(a:addsub "add" "x0" "x0" (cadddr e))
				(a:out "	ldr	x0, [x0]")
				(a:out "	sbfx	x0, x0, #" (car (cddddr e))
					", #" (cadr (cddddr e))))
			; (nil lfield T base coff boff w rhs)
			((eq op 'lfield)
				(a:val (caddr (cddddr e)))	; rhs value
				(a:push)
				(a:val (caddr e))		; base pointer
				(a:addsub "add" "x3" "x0" (cadddr e))
				(a:out "	ldr	x1, [x3]")
				(a:pop "x0")
				(a:out "	bfi	x1, x0, #" (car (cddddr e))
					", #" (cadr (cddddr e)))
				(a:out "	str	x1, [x3]")
				(a:out "	sbfx	x0, x1, #" (car (cddddr e))
					", #" (cadr (cddddr e))))
			; char in an int context.  When the operand is an object,
			; fetch its byte; when it is already a value -- a call result
			; squeezed through a (char) cast, say -- the byte is the low
			; end of x0 and only the sign extension is owed.
			((eq op 'rchar)
				(cond
					((memq (car (caddr e)) '(local arg global |->|))
						(a:addr (caddr e))
						(a:out "	ldrsb	x0, [x0]"))
					(t
						(a:val (caddr e))
						(a:out "	sxtb	x0, w0"))))
			((eq op 'sxtchar) (a:val (caddr e)))
			; (nil sassign T laddr raddr size): whole-struct copy.
			; Unrolled 8-byte strides with a byte tail; sizes are known
			; at compile time and small.
			((eq op 'sassign)
				(prog (sz off)
					(setq sz (car (cddddr e)))
					(a:addr (cadddr e))		; source
					(a:push)
					(a:addr (caddr e))		; destination
					(a:pop "x1")
					(setq off 0)
					(do () ((greaterp (sum off 8) sz))
						(a:out "	ldr	x9, [x1, #" off "]")
						(a:out "	str	x9, [x0, #" off "]")
						(setq off (sum off 8)))
					(do () ((greaterp (add1 off) sz))
						(a:out "	ldrb	w9, [x1, #" off "]")
						(a:out "	strb	w9, [x0, #" off "]")
						(setq off (add1 off)))
					(return nil)))
			((eq op '|=|) (a:assign e))
			((eq op 'lchar) (a:assign e))
			((eq op 'lshort) (a:assign e))
			((eq op 'lfloat) (a:assign e))
			((memq op '(ptrassop charassop)) (a:assop e))
			((and (a:dblp ty)
			      (memq op '(|+| |-| |*| |/|)))
				(a:farith op (caddr e) (cadddr e)))
			((memq op '(|+| |-| |*| |/| |%| |&| |\|| |^| |<<| |>>|))
				(a:arith ty op (caddr e) (cadddr e)))
			((eq op 'ptradd)
				(a:ptradd (car (cddddr e)) (caddr e) (cadddr e)
					"	add	x0, x1, x0"))
			((eq op 'ptrsub)
				(a:ptradd (car (cddddr e)) (caddr e) (cadddr e)
					"	sub	x0, x1, x0"))
			((eq op 'ptrdiff)
				(a:ptrdiff (car (cddddr e)) (caddr e) (cadddr e)))
			((and (eq op 'u-) (a:dblp ty))
				(a:val (caddr e))
				(a:out "	fneg	d0, d0"))
			((eq op 'u-) (a:val (caddr e)) (a:out "	neg	x0, x0"))
			((eq op '|~|) (a:val (caddr e)) (a:out "	mvn	x0, x0"))
			((memq op '(|==| |!=| |<| |>| |<=| |>=| |&&| |\|\|| |!|))
				(a:boolval e))
			((eq op 'call) (a:call e))
			((eq op 'cond-expr) (a:condexpr e))
			((memq op '(|++| |--| |post++| |post--|)) (a:incdec e))
			((eq op '|,|) (a:val (caddr e)) (a:val (cadddr e)))
			(t (c:error "asm: cannot generate" op)))))))

;-----------------------------------------------------------------------
; Float constants
;-----------------------------------------------------------------------
; Each distinct spelling gets a labelled .double in a literal pool; the
; ASSEMBLER parses the text.  The compiler never computes with floats.

(def a:fconst (lambda (txt)
	(prog (l e)
		(setq e (assoc txt a:floats))
		(cond
			(e (setq l (cdr e)))
			(t
				(setq l (a:newlab))
				(setq a:floats (nconc a:floats (ncons (cons txt l))))))
		(a:pageaddr l)
		(a:out "	ldr	d0, [x0]")
		(return nil))))

;-----------------------------------------------------------------------
; The conditional operator
;-----------------------------------------------------------------------
; (cond-expr T bool a b) -- a value-producing if.  Both arms end with
; the value in x0.

(def a:condexpr (lambda (e)
	(prog (lelse lend)
		(setq lelse (a:newlab) lend (a:newlab))
		(a:jmpif (caddr e) lelse nil)
		(a:val (cadddr e))
		(a:out "	b	" lend)
		(a:label lelse)
		(a:val (car (cddddr e)))
		(a:label lend)
		(return nil))))

;-----------------------------------------------------------------------
; String literals
;-----------------------------------------------------------------------

(def a:strlit (lambda (s)
	(prog (l)
		(setq l (a:newlab))
		(setq a:strings (nconc a:strings (ncons (cons l s))))
		(a:pageaddr l)
		(return nil))))

;-----------------------------------------------------------------------
; Arithmetic
;-----------------------------------------------------------------------
; x1 holds the left operand, x0 the right.

; The node's type decides signedness: division, remainder and right
; shift have unsigned forms; everything else is the same bits either
; way (EXTENSION: K&R unsigned).
(def a:arith (lambda (ty op l r)
	(prog (u)
		(setq u (a:unsp ty))
		(a:val l)
		(a:push)
		(a:val r)
		(a:pop "x1")
		(return (cond
			((eq op '|+|) (a:out "	add	x0, x1, x0"))
			((eq op '|-|) (a:out "	sub	x0, x1, x0"))
			((eq op '|*|) (a:out "	mul	x0, x1, x0"))
			((eq op '|/|)
				(a:out (cond (u "	udiv	x0, x1, x0")
				             (t "	sdiv	x0, x1, x0"))))
			((eq op '|%|)
				(a:out (cond (u "	udiv	x2, x1, x0")
				             (t "	sdiv	x2, x1, x0")))
				(a:out "	msub	x0, x2, x0, x1"))
			((eq op '|&|) (a:out "	and	x0, x1, x0"))
			((eq op '|\||) (a:out "	orr	x0, x1, x0"))
			((eq op '|^|) (a:out "	eor	x0, x1, x0"))
			((eq op '|<<|) (a:out "	lsl	x0, x1, x0"))
			((eq op '|>>|)
				(a:out (cond (u "	lsr	x0, x1, x0")
				             (t "	asr	x0, x1, x0")))))))))

; p + n scales n by the size of the element.
;
; NOTE: semp.l does NOT scale here -- c:arithsem passes the index through
; unchanged (semp.l:188) -- so the scaling is done in the code generator.
; Subscripting does not come through this path: |c:[sem| builds its own
; explicit multiply, so there is no double scaling.
(def a:ptradd (lambda (sz l r ins)
	(prog nil
		(a:val l)
		(a:push)
		(a:val r)
		(cond
			((greaterp sz 1)
				(a:imm "x2" sz)
				(a:out "	mul	x0, x0, x2")))
		(a:pop "x1")
		(a:out ins)
		(return nil))))

(def a:ptrdiff (lambda (sz l r)
	(prog nil
		(a:val l)
		(a:push)
		(a:val r)
		(a:pop "x1")
		(a:out "	sub	x0, x1, x0")
		(cond
			((greaterp sz 1)
				(a:imm "x2" sz)
				(a:out "	sdiv	x0, x0, x2")))
		(return nil))))

; d1 holds the left operand, d0 the right.
(def a:farith (lambda (op l r)
	(prog nil
		(a:val l)
		(a:pushd)
		(a:val r)
		(a:popd "d1")
		(return (cond
			((eq op '|+|) (a:out "	fadd	d0, d1, d0"))
			((eq op '|-|) (a:out "	fsub	d0, d1, d0"))
			((eq op '|*|) (a:out "	fmul	d0, d1, d0"))
			((eq op '|/|) (a:out "	fdiv	d0, d1, d0")))))))

;-----------------------------------------------------------------------
; Assignment
;-----------------------------------------------------------------------
; (= T lval rval) and (lchar T lval rval). The value of an assignment is
; the value assigned, so x0 still holds it afterwards.

(def a:assign (lambda (e)
	(prog (lv rv ty)
		(setq ty (cadr e) lv (caddr e) rv (cadddr e))
		; floating stores: value rides in d0.  lfloat narrows to a
		; 4-byte float slot on the way in; the value of the assignment
		; stays the full double, per K&R.
		(cond
			((or (a:dblp ty) (eq (car e) 'lfloat))
				(a:val rv)
				(a:pushd)
				(a:addr lv)
				(a:popd "d1")
				(cond
					((eq (car e) 'lfloat)
						(a:out "	fcvt	s2, d1")
						(a:out "	str	s2, [x0]"))
					(t (a:out "	str	d1, [x0]")))
				(a:out "	fmov	d0, d1")
				(return nil)))
		(a:val rv)
		(a:push)
		(a:addr lv)
		(a:pop "x1")
		(cond
			((eq (car e) 'lchar) (a:out "	strb	w1, [x0]"))
			((eq (car e) 'lshort) (a:out "	strh	w1, [x0]"))
			((a:charp ty) (a:out "	strb	w1, [x0]"))
			((a:shortp ty) (a:out "	strh	w1, [x0]"))
			(t (a:out "	str	x1, [x0]")))
		(a:out "	mov	x0, x1")
		(return nil))))

; (ptrassop T op lval rval) and (charassop T op lval rval) -- compound
; assignment. Load, combine, store back.
(def a:assop (lambda (e)
	(prog (ty op lv rv sz)
		(setq ty (cadr e) op (caddr e) lv (cadddr e) rv (car (cddddr e)))
		(setq sz (cond
			((eq (car e) 'ptrassop) (a:elemsize ty))
			(t 1)))
		(a:val rv)
		(cond
			((greaterp sz 1)
				(a:imm "x2" sz)
				(a:out "	mul	x0, x0, x2")))
		(a:push)
		(a:addr lv)			; x0 = address
		(a:out "	mov	x3, x0")
		(cond
			((eq (car e) 'charassop) (a:out "	ldrsb	x1, [x3]"))
			((eq (car e) 'shortassop) (a:out "	ldrsh	x1, [x3]"))
			(t (a:out "	ldr	x1, [x3]")))
		(a:pop "x0")			; x0 = rhs
		(cond
			; remainder is two instructions, not one; unsigned slots
			; divide and shift the unsigned way (EXTENSION)
			((eq op '|%=|)
				(a:out (cond ((a:unsp ty) "	udiv	x2, x1, x0")
				             (t "	sdiv	x2, x1, x0")))
				(a:out "	msub	x0, x2, x0, x1"))
			((and (a:unsp ty) (eq op '|/=|))
				(a:out "	udiv	x0, x1, x0"))
			((and (a:unsp ty) (eq op '|>>=|))
				(a:out "	lsr	x0, x1, x0"))
			(t (a:out (a:assopins op))))
		(cond
			((eq (car e) 'charassop) (a:out "	strb	w0, [x3]"))
			((eq (car e) 'shortassop) (a:out "	strh	w0, [x3]"))
			(t (a:out "	str	x0, [x3]")))
		(return nil))))

; (dblassop T op lval rval): d += x and friends.  T is double for a
; double slot, float for a narrowing one.
(def a:dblassop (lambda (e)
	(prog (ty op lv rv fl)
		(setq ty (cadr e) op (caddr e) lv (cadddr e) rv (car (cddddr e)))
		(setq fl (eq ty c:typefloat))
		(a:val rv)
		(a:pushd)
		(a:addr lv)
		(a:out "	mov	x3, x0")
		(cond
			(fl
				(a:out "	ldr	s1, [x3]")
				(a:out "	fcvt	d1, s1"))
			(t (a:out "	ldr	d1, [x3]")))
		(a:popd "d0")
		(cond
			((eq op '|+=|) (a:out "	fadd	d0, d1, d0"))
			((eq op '|-=|) (a:out "	fsub	d0, d1, d0"))
			((eq op '|*=|) (a:out "	fmul	d0, d1, d0"))
			((eq op '|/=|) (a:out "	fdiv	d0, d1, d0")))
		(cond
			(fl
				(a:out "	fcvt	s2, d0")
				(a:out "	str	s2, [x3]"))
			(t (a:out "	str	d0, [x3]")))
		(return nil))))

; x1 op= x0, result in x0
(def a:assopins (lambda (op)
	(cond
		((eq op '|+=|) "	add	x0, x1, x0")
		((eq op '|-=|) "	sub	x0, x1, x0")
		((eq op '|*=|) "	mul	x0, x1, x0")
		((eq op '|/=|) "	sdiv	x0, x1, x0")
		((eq op '|&=|) "	and	x0, x1, x0")
		((eq op '|\|=|) "	orr	x0, x1, x0")
		((eq op '|^=|) "	eor	x0, x1, x0")
		((eq op '|<<=|) "	lsl	x0, x1, x0")
		((eq op '|>>=|) "	asr	x0, x1, x0")
		(t (c:error "asm: unknown assop" op) "	mov	x0, x1"))))

;-----------------------------------------------------------------------
; Increment and decrement
;-----------------------------------------------------------------------

(def a:incdec (lambda (e)
	(prog (op ty lv sz pre up fl)
		(setq op (car e) ty (cadr e) lv (caddr e))
		; floating ++/--: add or subtract 1.0 in double, narrowing back
		; into a float slot when that is what the object is
		(cond
			((or (a:dblp ty) (eq ty c:typefloat))
				(setq fl (eq ty c:typefloat))
				(setq pre (memq op '(|++| |--|)))
				(setq up (memq op '(|++| |post++|)))
				(a:addr lv)
				(a:out "	mov	x3, x0")
				(cond
					(fl
						(a:out "	ldr	s1, [x3]")
						(a:out "	fcvt	d1, s1"))
					(t (a:out "	ldr	d1, [x3]")))
				(a:out "	fmov	d2, #1.0")
				(cond
					(up (a:out "	fadd	d0, d1, d2"))
					(t (a:out "	fsub	d0, d1, d2")))
				(cond
					(fl
						(a:out "	fcvt	s2, d0")
						(a:out "	str	s2, [x3]"))
					(t (a:out "	str	d0, [x3]")))
				(or pre (a:out "	fmov	d0, d1"))
				(return nil)))
		(setq sz (a:elemsize ty))
		(setq pre (memq op '(|++| |--|)))
		(setq up (memq op '(|++| |post++|)))
		(a:addr lv)
		(a:out "	mov	x3, x0")
		(cond
			((a:charp ty) (a:out "	ldrsb	x1, [x3]"))
			((a:shortp ty) (a:out "	ldrsh	x1, [x3]"))
			(t (a:out "	ldr	x1, [x3]")))
		(a:imm "x2" sz)
		(cond
			(up (a:out "	add	x0, x1, x2"))
			(t (a:out "	sub	x0, x1, x2")))
		(cond
			((a:charp ty) (a:out "	strb	w0, [x3]"))
			((a:shortp ty) (a:out "	strh	w0, [x3]"))
			(t (a:out "	str	x0, [x3]")))
		; post forms yield the old value
		(or pre (a:out "	mov	x0, x1"))
		(return nil))))

;-----------------------------------------------------------------------
; Conditions
;-----------------------------------------------------------------------
; a:jmpif branches to lab when the condition matches want (t or nil).
; Comparisons and && || ! are handled here so that the flags are used
; directly instead of being materialised and tested again.

; unsigned condition codes (EXTENSION: K&R unsigned)
(def a:ccu (lambda (op)
	(cond
		((eq op '|==|) "eq") ((eq op '|!=|) "ne")
		((eq op '|<|) "lo")  ((eq op '|>|) "hi")
		((eq op '|<=|) "ls") ((eq op '|>=|) "hs"))))

(def a:ccuinv (lambda (op)
	(cond
		((eq op '|==|) "ne") ((eq op '|!=|) "eq")
		((eq op '|<|) "hs")  ((eq op '|>|) "ls")
		((eq op '|<=|) "hi") ((eq op '|>=|) "lo"))))

(def a:unscmp (lambda (e)
	(or (a:unsp (cadr (caddr e))) (a:unsp (cadr (cadddr e))))))

(def a:cc (lambda (op)
	(cond
		((eq op '|==|) "eq") ((eq op '|!=|) "ne")
		((eq op '|<|) "lt")  ((eq op '|>|) "gt")
		((eq op '|<=|) "le") ((eq op '|>=|) "ge"))))

(def a:ccinv (lambda (op)
	(cond
		((eq op '|==|) "ne") ((eq op '|!=|) "eq")
		((eq op '|<|) "ge")  ((eq op '|>|) "le")
		((eq op '|<=|) "gt") ((eq op '|>=|) "lt"))))

(def a:jmpif (lambda (e lab want)
	(prog (op l2)
		(setq op (car e))
		(return (cond
			((memq op '(|==| |!=| |<| |>| |<=| |>=|))
				(cond
					((a:dblp (cadr (caddr e)))
						(a:val (caddr e))
						(a:pushd)
						(a:val (cadddr e))
						(a:popd "d1")
						(a:out "	fcmp	d1, d0"))
					(t
						(a:val (caddr e))
						(a:push)
						(a:val (cadddr e))
						(a:pop "x1")
						(a:out "	cmp	x1, x0")))
				(a:out "	b."
					(cond
						((a:unscmp e)
							(cond (want (a:ccu op)) (t (a:ccuinv op))))
						(want (a:cc op))
						(t (a:ccinv op)))
					"	" lab))
			((eq op '|!|) (a:jmpif (caddr e) lab (not want)))
			((eq op '|&&|)
				(cond
					(want
						(setq l2 (a:newlab))
						(a:jmpif (caddr e) l2 nil)
						(a:jmpif (cadddr e) lab t)
						(a:label l2))
					(t
						(a:jmpif (caddr e) lab nil)
						(a:jmpif (cadddr e) lab nil))))
			((eq op '|\|\||)
				(cond
					(want
						(a:jmpif (caddr e) lab t)
						(a:jmpif (cadddr e) lab t))
					(t
						(setq l2 (a:newlab))
						(a:jmpif (caddr e) l2 t)
						(a:jmpif (cadddr e) lab nil)
						(a:label l2))))
			(t
				(a:val e)
				(a:out (cond (want "	cbnz	x0, ") (t "	cbz	x0, ")) lab)))))))

; the same conditions as a 0 or 1 in x0, for when the value is wanted
(def a:boolval (lambda (e)
	(prog (op lt le)
		(setq op (car e))
		(return (cond
			((memq op '(|==| |!=| |<| |>| |<=| |>=|))
				(cond
					((a:dblp (cadr (caddr e)))
						(a:val (caddr e))
						(a:pushd)
						(a:val (cadddr e))
						(a:popd "d1")
						(a:out "	fcmp	d1, d0"))
					(t
						(a:val (caddr e))
						(a:push)
						(a:val (cadddr e))
						(a:pop "x1")
						(a:out "	cmp	x1, x0")))
				(a:out "	cset	x0, "
					(cond ((a:unscmp e) (a:ccu op)) (t (a:cc op)))))
			(t
				(setq lt (a:newlab) le (a:newlab))
				(a:jmpif e lt t)
				(a:out "	mov	x0, #0")
				(a:out "	b	" le)
				(a:label lt)
				(a:out "	mov	x0, #1")
				(a:label le)))))))

;-----------------------------------------------------------------------
; Calls
;-----------------------------------------------------------------------
; THE 32/64-BIT BOUNDARY.  int is 8 bytes in this dialect, but libc was
; compiled with 4-byte int, and AAPCS64 leaves the upper 32 bits of x0
; UNDEFINED when a function returns a 32-bit value.  So the result of
; getc() can arrive as 0x0000004a0000000a, and comparing it against our
; 64-bit EOF (-1) goes wrong in ways that depend on what the callee left
; in the register -- the worst kind of bug.
;
; The fix is one instruction, sxtw x0, w0, emitted after calls to
; functions known to return C int.  The list below is that knowledge.
; It is libc-specific by nature; extend it when a new 32-bit-returning
; external is used.  Functions returning pointers or long (malloc,
; fopen, strlen, strtol) must NOT be on it -- sign-extending bit 31 of
; a heap address would destroy it.
;
; setjmp is the subtle member.  It cannot be wrapped in a veneer -- a
; wrapper's frame is dead by the time longjmp fires -- but the sxtw
; sits AFTER the bl in the caller itself, so the second return from
; longjmp lands on the sxtw and the fix applies to both returns.

(c:set 'a:ext32 '(getc fgetc getchar putc putchar fputc fputs fclose
	fflush ungetc strcmp strncmp setjmp
	; the fd-level calls the v7 library sits on
	open creat close unlink isatty getpid access))

(def a:fixret (lambda (name)
	(and (c:in 'a:ext32 name)
		(a:out "	sxtw	x0, w0"))))

; AAPCS64: the first eight arguments go in x0..x7. Each is evaluated and
; pushed, then popped back in reverse, so that evaluating one argument
; cannot clobber another.

(def a:call (lambda (e)
	(prog (fn args n i direct regs ir fr m outarea)
		(setq fn (caddr e) args (cdddr e) n (length args))
		; The two classes are counted separately, the way AAPCS64 does:
		; fifteen arguments are still a register call if no more than
		; eight are integer and eight floating (printf leans on this).
		(setq ir 0 fr 0)
		(do ((l args (cdr l)))
			((null l))
			(cond
				((a:dblp (cadr (car l))) (setq fr (add1 fr)))
				(t (setq ir (add1 ir)))))
		(and (greaterp fr 8)
			(c:error "asm: floating args beyond eight"))
		; EXTENSION: more than eight integer arguments go on the stack,
		; AAPCS64 style -- 8-byte slots at sp, the area 16-aligned.  All
		; n arguments are pushed as usual (16 bytes apiece, first one
		; deepest); then an outgoing area is carved BELOW them and the
		; excess is copied down without popping, so every offset is a
		; constant.  Floating args together with a stack spill are not
		; supported.
		(cond
			((greaterp ir 8)
				(setq m (diff n 8))
				(setq outarea (times 16 (quotient (add1 m) 2)))
				(do ((l args (cdr l)))
					((null l))
					(and (a:dblp (cadr (car l)))
						(c:error "asm: floating args beyond eight"))
					(a:val (car l))
					(a:push))
				(a:addsub "sub" "sp" "sp" outarea)
				(setq i 9)
				(do () ((greaterp i n))
					(a:out "	ldr	x9, [sp, #"
						(sum outarea (times 16 (diff n i))) "]")
					(a:out "	str	x9, [sp, #" (times 8 (diff i 9)) "]")
					(setq i (add1 i)))
				(setq i 0)
				(do () ((greaterp i 7))
					(a:out "	ldr	x" i ", [sp, #"
						(sum outarea (times 16 (diff n (add1 i)))) "]")
					(setq i (add1 i)))
				(cond
					((and (eq (car fn) 'global)
					      (eq (car (cadr fn)) 'ftn-ret))
						(a:out "	bl	" (a:name (caddr fn)))
						(a:fixret (caddr fn)))
					(t (c:error "asm: indirect call with stack args")))
				(a:addsub "add" "sp" "sp" (sum outarea (times 16 n)))
				(return nil)))
		; Direct iff the callee's TYPE is ftn-ret. A global variable
		; holding a function pointer also has car 'global, but its type
		; is ptr-to ftn-ret, and branching to its address would execute
		; the variable rather than the function.
		(setq direct (and (eq (car fn) 'global) (eq (car (cadr fn)) 'ftn-ret)))
		; For an indirect call the callee is evaluated first and left
		; deepest on the stack, so that evaluating the arguments cannot
		; disturb it.
		(or direct (prog nil (a:val fn) (a:push) (return nil)))
		; AAPCS64 classes integer and floating arguments separately:
		; x0..x7 for the one, d0..d7 for the other.  Each argument is
		; pushed with its own width, then popped in reverse into the
		; register its class and position assign it.
		(setq regs nil ir 0 fr 0)
		(do ((l args (cdr l)))
			((null l))
			(cond
				((a:dblp (cadr (car l)))
					(setq regs (cons (cons 'd (concat 'd fr)) regs))
					(setq fr (add1 fr))
					(a:val (car l))
					(a:pushd))
				(t
					(setq regs (cons (cons 'x (concat 'x ir)) regs))
					(setq ir (add1 ir))
					(a:val (car l))
					(a:push))))
		(and (or (greaterp ir 8) (greaterp fr 8))
			(c:error "asm: more than eight arguments of one class"))
		(do ((l regs (cdr l)))
			((null l))
			(cond
				((eq (caar l) 'd) (a:popd (cdar l)))
				(t (a:pop (cdar l)))))
		(cond
			(direct
				(a:out "	bl	" (a:name (caddr fn)))
				(a:fixret (caddr fn)))
			(t (a:pop "x9") (a:out "	blr	x9")))
		(return nil))))

;-----------------------------------------------------------------------
; Statements
;-----------------------------------------------------------------------

(def a:stat (lambda (s)
	(prog (h)
		(and (null s) (return nil))
		(setq h (car s))
		(return (cond
			((eq h '|{|) (a:statlist (cadddr s)))
			((eq h 'expr) (and (cadddr s) (a:val (cadddr s))))
			((eq h '|;|) nil)
			((eq h 'if) (a:if s))
			((eq h 'while) (a:while s))
			((eq h 'do) (a:dowhile s))
			((eq h 'for) (a:for s))
			((eq h 'switch) (a:switch s))
			((eq h 'case)
				(a:label (a:caselab s))
				(a:stat (car (cddddr s))))
			((eq h 'default)
				(a:label (a:caselab s))
				(a:stat (cadddr s)))
			((eq h 'return) (a:return s))
			((eq h 'goto) (a:out "	b	" (a:userlab (cadddr s))))
			((eq h 'label)
				(a:label (a:userlab (cadddr s)))
				(a:stat (car (cddddr s))))
			((eq h 'break)
				(cond
					(a:brklab (a:out "	b	" a:brklab))
					(t (c:error "asm: break outside a loop or switch"))))
			((eq h 'continue)
				(cond
					(a:contlab (a:out "	b	" a:contlab))
					(t (c:error "asm: continue outside a loop"))))
			(t (c:error "asm: unknown statement" h)))))))

(def a:statlist (lambda (l)
	(do ((x l (cdr x))) ((null x)) (a:stat (car x)))))

(def a:if (lambda (s)
	(prog (c th el lelse lend)
		(setq c (cadddr s) th (car (cddddr s)) el (cadr (cddddr s)))
		(setq lelse (a:newlab) lend (a:newlab))
		(a:jmpif c lelse nil)
		(a:stat th)
		(cond
			(el
				(a:out "	b	" lend)
				(a:label lelse)
				(a:stat el)
				(a:label lend))
			(t (a:label lelse)))
		(return nil))))

(def a:while (lambda (s)
	(prog (a:brklab a:contlab ltop)
		(setq ltop (a:newlab) a:contlab ltop a:brklab (a:newlab))
		(a:label ltop)
		(a:jmpif (cadddr s) a:brklab nil)
		(a:stat (car (cddddr s)))
		(a:out "	b	" ltop)
		(a:label a:brklab)
		(return nil))))

(def a:dowhile (lambda (s)
	(prog (a:brklab a:contlab ltop)
		(setq ltop (a:newlab) a:contlab (a:newlab) a:brklab (a:newlab))
		(a:label ltop)
		(a:stat (cadddr s))
		(a:label a:contlab)
		(a:jmpif (car (cddddr s)) ltop t)
		(a:label a:brklab)
		(return nil))))

(def a:for (lambda (s)
	(prog (a:brklab a:contlab e1 c e3 body ltop)
		(setq e1 (cadddr s) c (car (cddddr s))
		      e3 (cadr (cddddr s)) body (caddr (cddddr s)))
		(setq ltop (a:newlab) a:contlab (a:newlab) a:brklab (a:newlab))
		(and e1 (a:val e1))
		(a:label ltop)
		(and c (a:jmpif c a:brklab nil))
		(a:stat body)
		(a:label a:contlab)
		(and e3 (a:val e3))
		(a:out "	b	" ltop)
		(a:label a:brklab)
		(return nil))))

; A switch is a chain of compares. Case labels are collected from the
; body first so that the dispatch can be emitted before it.
(def a:switch (lambda (s)
	(prog (a:brklab cases dflt body)
		(setq body (car (cddddr s)))
		(setq a:brklab (a:newlab))
		(setq cases (a:cases body))
		(setq dflt (a:dflt body))
		(a:val (cadddr s))
		(do ((l cases (cdr l)))
			((null l))
			(a:imm "x1" (caar l))
			(a:out "	cmp	x0, x1")
			(a:out "	b.eq	" (cdar l)))
		(a:out "	b	" (cond (dflt dflt) (t a:brklab)))
		(a:stat body)
		(a:label a:brklab)
		(return nil))))

; Walk the switch body assigning a label to every case and default.
; Labels CHAIN in C -- case FIX: case STR: return o; parses as a case
; whose body is another case -- so after recording one the walk must
; dive into its body for the next, or the inner labels silently vanish
; from the dispatch and those values fall through to default.  a:stat
; needs no such care: emitting the outer label emits the body, which
; emits the inner label, and the cascade lands on the shared statement.
(def a:cases (lambda (body)
	(prog (l r s)
		(setq l (cond ((eq (car body) '|{|) (cadddr body)) (t (ncons body))))
		(do ((x l (cdr x)))
			((null x))
			(setq s (car x))
		chain
			(cond
				((null s) nil)
				((eq (car s) 'case)
					(setq r (nconc r (ncons (cons (cadddr s) (a:caselab s)))))
					(setq s (car (cddddr s)))
					(go chain))
				; a goto label may sit in the chain -- grep says
				; defchar: default: -- and the hunt walks through it
				((eq (car s) 'label)
					(setq s (car (cddddr s)))
					(go chain))
				((eq (car s) 'default)
					(setq s (cadddr s))
					(go chain))))
		(return r))))

; NOTE: a (return) inside the do would return from the do, not from
; a:dflt -- do is itself a prog-like block -- so the label comes back in
; a variable. Getting this wrong silently sends every unmatched switch
; to the break label instead of to default.
(def a:dflt (lambda (body)
	(prog (l r s)
		(setq l (cond ((eq (car body) '|{|) (cadddr body)) (t (ncons body))))
		(do ((x l (cdr x)))
			((null x))
			(setq s (car x))
		chain
			(cond
				((null s) nil)
				((eq (car s) 'default)
					(or r (setq r (a:caselab s)))
					(setq s (cadddr s))
					(go chain))
				((eq (car s) 'label)
					(setq s (car (cddddr s)))
					(go chain))
				((eq (car s) 'case)
					(setq s (car (cddddr s)))
					(go chain))))
		(return r))))

; One label per case statement. The dispatch is emitted before the body,
; so the label has to be decided in the first walk and found again in the
; second; the statement's own identity is the key.
(setq a:caselabs nil)

(def a:caselab (lambda (s)
	(prog (e)
		(setq e (assoc (maknum s) a:caselabs))
		(cond
			(e (return (cdr e)))
			(t
				(setq e (cons (maknum s) (a:newlab)))
				(setq a:caselabs (cons e a:caselabs))
				(return (cdr e)))))))

(def a:return (lambda (s)
	(prog nil
		(cond
			; struct value: copy the object into the static return
			; buffer and hand back the buffer's address
			((and (cadddr s) (a:aggp a:rett))
				(a:val (cadddr s))
				(a:out "	mov	x11, x0")
				(a:pageaddr (a:name (concat a:curfn2 '|.rv|)))
				(a:blockcopy "x0" "x11" (c:sizeof a:rett)))
			((cadddr s) (a:val (cadddr s))))
		(a:out "	b	" a:retlab)
		(return nil))))

;-----------------------------------------------------------------------
; goto labels, per function
;-----------------------------------------------------------------------

(setq a:userlabs nil)

(def a:userlab (lambda (n)
	(prog (e)
		(setq e (assoc n a:userlabs))
		(cond (e (return (cdr e))))
		(setq e (cons n (a:newlab)))
		(setq a:userlabs (cons e a:userlabs))
		(return (cdr e)))))

;-----------------------------------------------------------------------
; Functions
;-----------------------------------------------------------------------

(def a:function (lambda (d)
	(prog (n args frame sem s i fi a:rett)
		; (function-definition name ftype args body sem frame)
		(setq n (cadr d) args (cadddr d) sem (nth 5 d) frame (nth 6 d))
		(setq a:curfn2 n)
		(setq a:retlab (a:newlab) a:brklab nil a:contlab nil)
		(setq a:userlabs nil)
		(a:frame frame)
		; static functions stay local to the file: no .globl, so the
		; name cannot collide with anything libc exports
		(or (eq (nth 7 d) 'static)
			(a:out "	.globl	" (a:name n)))
		(a:out "	.p2align	2")
		(a:label (a:name n))
		(a:out "	stp	x29, x30, [sp, #-16]!")
		(a:out "	mov	x29, sp")
		(and (greaterp a:framesize 0)
			(a:addsub "sub" "sp" "sp" a:framesize))
		; main receives argc as a C int -- 32 bits, upper half of x0
		; undefined.  Everything else in this world is 64-bit.
		(and (eq n 'main) args
			(a:out "	sxtw	x0, w0"))
		; a struct-valued function returns through a static buffer,
		; exactly as V7 did -- non-reentrant, and honestly so
		(setq a:rett (cdr (caddr d)))
		(and (a:aggp a:rett)
			(a:lcomm (concat n '|.rv|) (c:sizeof a:rett)))
		; spill the incoming argument registers into their slots.
		; Integer and floating parameters are counted separately, as
		; AAPCS64 assigns them: ints walk x0..x7, doubles walk d0..d7.
		(setq i 0)
		(setq fi 0)
		(do ((l args (cdr l)))
			((null l))
			(setq s (a:slot (car l)))
			(cond
				((null s) (c:error "asm: no slot for parameter" (car l)))
				; a struct parameter arrives as a POINTER; the callee
				; copies it into its own slot, so mutations stay local
				; (EXTENSION: V7 by-value semantics, callee-copy scheme)
				((a:aggp (caddr s))
					(a:addsub "sub" "x9" "x29" (cadddr s))
					(cond
						((greaterp (add1 i) 8)
							(a:out "	ldr	x11, [x29, #"
								(sum 16 (times 8 (diff i 8))) "]"))
						(t (a:out "	mov	x11, x" i)))
					(a:blockcopy "x9" "x11" (c:sizeof (caddr s)))
					(setq i (add1 i)))
				; a floating parameter walks d0..d7 no matter how many
				; integer parameters came before it -- the two register
				; files fill independently (printf leans on this)
				((a:dblp (caddr s))
					(a:addsub "sub" "x9" "x29" (cadddr s))
					(a:out "	str	d" fi ", [x9]")
					(setq fi (add1 fi)))
				; integer parameters beyond the eighth arrive on the
				; caller's stack, just above our saved fp pair
				((greaterp (add1 i) 8)
					(a:out "	ldr	x9, [x29, #"
						(sum 16 (times 8 (diff i 8))) "]")
					(a:addsub "sub" "x10" "x29" (cadddr s))
					(a:out "	str	x9, [x10]")
					(setq i (add1 i)))
				(t
					(a:addsub "sub" "x9" "x29" (cadddr s))
					(cond
						((a:charp (caddr s))
							(a:out "	strb	w" i ", [x9]")
							(setq i (add1 i)))
						(t
							(a:out "	str	x" i ", [x9]")
							(setq i (add1 i)))))))
		(a:stat sem)
		(a:label a:retlab)
		; v7's crt0 called exit when main returned, so stdio always
		; flushed on the way out.  The host runtime does not flush the
		; v7 library's buffers, so main gets the crt0 contract here:
		; its return value leaves through exit.
		(and (eq n 'main)
			(a:out "	bl	" (a:name 'exit)))
		(a:out "	mov	sp, x29")
		(a:out "	ldp	x29, x30, [sp], #16")
		(a:out "	ret")
		(return nil))))

;-----------------------------------------------------------------------
; A whole compilation
;-----------------------------------------------------------------------

(def a:gen (lambda (defs file)
	(prog (a:port)
		(setq a:port (cond ((null file) nil) (t (fileopen file "w"))))
		(setq a:strings nil a:floats nil a:labno 0 a:caselabs nil)
		(a:out (cond
			((eq a:target 'macos)
				"	.section	__TEXT,__text,regular,pure_instructions")
			(t "	.text")))
		(do ((l defs (cdr l)))
			((null l))
			(and (eq (caar l) 'function-definition) (a:function (car l))))
		; storage for file-scope objects, skipping functions. An object
		; with an initialiser goes in __DATA with its value; one without
		; goes to .comm and the linker zeroes it.
		(do ((l c:globals (cdr l)) (g))
			((null l))
			(setq g (car l))
			(cond
				((eq (car (caddr g)) 'ftn-ret) nil)
				((cadddr g) (a:datadef g))
				((eq (cadr g) 'static) (a:lcomm (car g) (c:sizeof (caddr g))))
				(t (a:comm (car g) (c:sizeof (caddr g))))))
		(cond
			(a:floats
				(a:out (cond
					((eq a:target 'macos) "	.section	__TEXT,__const")
					(t "	.section	.rodata")))
				(a:out "	.p2align	3")
				(do ((l a:floats (cdr l)))
					((null l))
					(a:label (cdar l))
					(a:out "	.double	" (caar l)))))
		(cond
			(a:strings
				(a:out (cond
					((eq a:target 'macos)
						"	.section	__TEXT,__cstring,cstring_literals")
					(t "	.section	.rodata")))
				(do ((l a:strings (cdr l)))
					((null l))
					(a:label (caar l))
					(a:out "	.asciz	\"" (a:escape (cdar l)) "\""))))
		(and a:port (close a:port))
		(return t))))

;-----------------------------------------------------------------------
; Initialised data
;-----------------------------------------------------------------------
; a:datadef emits one object into __DATA. a:initval walks the type and
; the value tree together, so that the right directive is chosen for each
; scalar and any tail the initialiser did not cover is zeroed.

(def a:datadef (lambda (g)
	(prog (n ty)
		(setq n (car g) ty (caddr g))
		(a:out (cond
			((eq a:target 'macos) "	.section	__DATA,__data")
			(t "	.data")))
		(a:out "	.p2align	" (a:log2 (a:align ty)))
		(or (eq (cadr g) 'static) (a:out "	.globl	" (a:name n)))
		(a:label (a:name n))
		(a:initval ty (cadddr g))
		(a:out (cond
			((eq a:target 'macos)
				"	.section	__TEXT,__text,regular,pure_instructions")
			(t "	.text")))
		(return nil))))

(def a:zero (lambda (n)
	(and (greaterp n 0) (a:out "	.space	" n))))

(def a:initval (lambda (ty v)
	(prog (dim esz l done)
		(setq dim (get (car ty) 'c:arraydim))
		(return (cond
			; char buf[] = { "text" } -- braces around the string
			((and dim (a:charp (cdr ty))
			      (eq (car v) 'init-list)
			      (null (cdr (cadr v)))
			      (eq (car (car (cadr v))) 'init-str))
				(a:initval ty (car (cadr v))))
			; char buf[] = "text"
			((and dim (a:charp (cdr ty)) (eq (car v) 'init-str))
				(a:out "	.asciz	\"" (a:escape (cadr v)) "\"")
				(a:zero (diff (c:sizeof ty) (add1 (length (explode (cadr v)))))))
			; any other array: element by element, then zero the tail
			(dim
				(setq esz (c:sizeof (cdr ty)) done 0)
				(setq l (cond
					((eq (car v) 'init-list) (cadr v))
					(t (ncons v))))
				(do ((x l (cdr x)))
					((null x))
					(a:initval (cdr ty) (car x))
					(setq done (add1 done)))
				(a:zero (diff (c:sizeof ty) (times done esz))))
			; K&R allows braces around a scalar: int x = { 1 };
			; v7's data.c initialises _lastbuf exactly that way.
			((and (eq (car v) 'init-list)
			      (not (memq (car ty) '(struct union))))
				(a:initval ty (car (cadr v))))
			; a braced list initialising a struct or union: members in
			; declaration order, each at its true type and offset, with
			; explicit padding between and a zeroed tail.  For a union,
			; K&R initialises the first member only.
			((eq (car v) 'init-list)
				(prog (ms pos m)
					(setq ms (get (cadr ty) 'c:members) pos 0)
					(cond
						((null ms)
							(c:error "asm: no member list for" (cadr ty))
							(return nil)))
					(and (eq (car ty) 'union)
						(setq ms (ncons (car ms))))
					(do ((x (cadr v) (cdr x)))
						((or (null x) (null ms)))
						(setq m (car ms) ms (cdr ms))
						(a:zero (diff (caddr m) pos))
						(a:initval (cadr m) (car x))
						(setq pos (sum (caddr m) (c:sizeof (cadr m)))))
					(a:zero (diff (c:sizeof ty) pos))
					(return nil)))
			; scalars
			((eq (car v) 'init-fconst)
				(cond
					((eq (car ty) 'float) (a:out "	.float	" (cadr v)))
					(t (a:out "	.double	" (cadr v)))))
			((eq (car v) 'init-int)
				(cond
					((a:charp ty) (a:out "	.byte	" (cadr v)))
					((a:shortp ty) (a:out "	.short	" (cadr v)))
					((eq (car ty) 'float) (a:out "	.float	" (cadr v)))
					((eq (car ty) 'double) (a:out "	.double	" (cadr v)))
					(t (a:out "	.quad	" (cadr v)))))
			((eq (car v) 'init-str) (a:out "	.quad	" (a:strdata (cadr v))))
			((eq (car v) 'init-sym) (a:out "	.quad	" (a:name (cadr v))))
			((eq (car v) 'init-sym-off)
				(a:out "	.quad	" (a:name (cadr v)) "+" (caddr v)))
			(t (c:error "asm: bad initialiser") nil))))))

; a string used as a value needs a label in __cstring to point at
(def a:strdata (lambda (s)
	(prog (l)
		(setq l (a:newlab))
		(setq a:strings (nconc a:strings (ncons (cons l s))))
		(return l))))

; C escapes for the assembler
(def a:escape (lambda (s)
	(prog (r)
		(setq r nil)
		(do ((l (explode s) (cdr l)) (c))
			((null l))
			(setq c (car l))
			; Built from character codes rather than written as
			; |\"| and friends: PC-LISP's scanner does not respect
			; vertical bars around a double quote and would start a
			; string in the middle of the symbol.  92 is backslash,
			; 110 n, 116 t, 34 quote.
			(setq r (cond
				((eq c (ascii 10)) (nconc r (list (ascii 92) (ascii 110))))
				((eq c (ascii 9)) (nconc r (list (ascii 92) (ascii 116))))
				((eq c (ascii 34)) (nconc r (list (ascii 92) (ascii 34))))
				((eq c (ascii 92)) (nconc r (list (ascii 92) (ascii 92))))
				(t (nconc r (ncons c))))))
		(return (cond ((null r) "") (t (get_pname (implode r))))))))

;-----------------------------------------------------------------------
; Driver
;-----------------------------------------------------------------------
; (c:compile "foo.c" "foo.s")

(def c:compile (lambda (src out)
	(prog (d)
		(c:open src)
		(setq d (c:xdefns))
		(c:close)
		(cond
			((greaterp c:errcount 0)
				(princ "compilation failed: ")
				(princ c:errcount)
				(princ " error(s)")
				(terpr)
				(return nil)))
		(setq c:errcount 0)
		(a:gen d out)
		(cond
			((greaterp c:errcount 0)
				(princ "code generation failed: ")
				(princ c:errcount)
				(princ " error(s)")
				(terpr)
				(return nil)))
		(return t))))
