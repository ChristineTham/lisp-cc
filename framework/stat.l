; stat.l -- Tiny C statement parser and outer level
;
; RECONSTRUCTION. The original lived at /user1/other/brucee/lib/lisp/stat.
; See framework/README.md.
;
; The parser is driven by the c:statform property that c:init installs
; from the c:statforms table (fst.l:68). Each template is a sequence of
; literal tokens to match and slot names to call:
;
;	(get 'if 'c:statform)  =>  (|(| c:cexpr |)| c:stat c:optelsepart)
;
; so an if is: match "(", parse an expression, match ")", parse a
; statement, parse an optional else part. Three slots, three subtrees.
;
; The node shape comes from the lecturer's posting in msgs:
;
;	The parse form for a null statement is now:
;		`(|;| ,c:filename ,c:lineno nil)
;
; giving (head filename lineno . slots) -- head, then source position,
; then one entry per slot in the template. That the slot count always
; matches the number of checkers in the corresponding c:statsem entry
; (fst.l:84) is a strong independent confirmation: if has 3 slots and
; 3 checkers, for has 4 and 4, break has none and none.
;
; msgs also explains why the null statement has a slot at all:
;
;	c:nullstat has been added to stat.l for the benefit of the
;	c:statform of |;|, which was previously nil and thus
;	indistinguishable from "no c:statform".
;
; -- so (|;| c:nullstat) exists purely to make the property non-nil, and
; c:nullstat returns nil to fill the slot.

;-----------------------------------------------------------------------
; Template slots
;-----------------------------------------------------------------------
; A template entry is either a slot to call or a token to match. Testing
; with getd would be wrong: PC-LISP has a while builtin, and while appears
; as a LITERAL in the do template, so it would be mistaken for a slot.

(c:set 'c:formfn
	'(c:statlist c:cexpr c:stat c:optelsepart c:const c:optexpr c:nullstat
	  c:gotolabel))

(def c:nullstat (lambda nil nil))

; the target of a goto
(def c:gotolabel (lambda nil
	(prog (c)
		(c:get c)
		(cond
			((c:ident c) (return c))
			(t (c:unget c)
			   (c:error "expected a label after goto")
			   (return nil))))))

;-----------------------------------------------------------------------
; Statements
;-----------------------------------------------------------------------

(def c:stat (lambda nil
	(prog (c c2 tmpl)
		(c:get c)
		; a label: an identifier directly followed by a colon.  The only
		; expression that could open this way is ?: whose next token is
		; ? not :, so the one-token lookahead settles it, as in C.
		(cond
			((c:ident c)
				(c:get c2)
				(cond
					((eq c2 '|:|)
						(return (list 'label c:filename c:lineno c (c:stat))))
					(t (c:unget c2)))))
		(setq tmpl (and (symbolp c) (get c 'c:statform)))
		(cond
			(tmpl (return (c:parseform c tmpl)))
			(t (c:unget c)
			   (return (c:parseform 'expr c:statdefault)))))))

(def c:parseform (lambda (head tmpl)
	(prog (parts file line)
		(setq file c:filename line c:lineno)
		(do ((l tmpl (cdr l)) (e))
			((null l))
			(setq e (car l))
			(cond
				((c:in 'c:formfn e) (setq parts (cons (apply e nil) parts)))
				(t (insist e))))
		(return (cons head (cons file (cons line (reverse parts))))))))

; else is optional, so this returns nil when the next token is not else.
(def c:optelsepart (lambda nil
	(prog (c)
		(c:get c)
		(cond
			((eq c 'else) (return (c:stat)))
			(t (c:unget c) (return nil))))))

; A brace-enclosed block: local declarations first, K&R style, then
; statements. Returns the list of statement parse forms.
; NOTE: the labels here must not share a name with any prog variable.
; PC-LISP binds a variable whose name is also a label to the remaining
; body rather than to nil, so (prog (stats) ... stats ... ) silently
; returns fragments of its own source. Hence getstat rather than stats.
(def c:statlist (lambda nil
	(prog (c stats c:linits)
	getdecl
		(c:get c)
		(c:unget c)
		; a typedef name opens a declaration too: FILE *f; -- the same
		; token in statement position would be an expression, and C
		; resolves exactly this ambiguity by the name's typedef-ness
		(cond
			((or (c:in 'c:local-decl-head-tokens c)
			     (and (c:ident c) (c:in 'c:typedefed c)))
				(c:decl 'at-local)
				(go getdecl)))
		; declarations done: any local initialisers become the first
		; statements of the block, in declaration order
		(setq stats c:linits)
	getstat
		(c:get c)
		(cond
			((eq c '|}|) (return stats))
			((eq c 'c:eof)
				(c:error "end of file in block")
				(return stats)))
		(c:unget c)
		(setq stats (nconc stats (ncons (c:stat))))
		(go getstat))))

;-----------------------------------------------------------------------
; Outer level
;-----------------------------------------------------------------------
; c:xdefns is named by fst.l:169 -- (c:open x) (c:xdefns) (c:close) -- so
; it is the whole compilation. "External definitions" is the K&R term for
; what appears at file scope: object declarations and function
; definitions.

; Returns the list of external definitions, so that a caller can inspect
; or generate code from them. The original presumably drove asm.l from
; here as a side effect and returned nothing in particular.
; Each definition is parsed inside an errset, so that one bad definition
; does not end the compilation. This is not belt and braces: semp.l
; assumes c:error never returns. c:identsem (semp.l:56) reports an
; undefined name and then falls straight through to (car nil) and
; (get nil 'c:arraydim), which is a hard error in the interpreter. Rather
; than change c:error's contract -- decl.l:108 clearly expects it to
; return -- the failure is contained here and the scanner resynchronised.
(setq c:globals nil)

(def c:xdefns (lambda nil
	(prog (c defs d r)
		(setq c:globals nil)
	loop
		(c:get c)
		(cond
			((eq c 'c:eof) (return defs))
			((eq c '|;|) (go loop)))
		(c:unget c)
		(setq r (errset (c:xdefn) nil))
		(cond
			(r
				(setq d (car r))
				(and (dtpr d) (setq defs (nconc defs (ncons d)))))
			(t
				(and (zerop c:errcount)
					(c:error "syntax error"))
				(c:resync)))
		(go loop))))

; Panic mode: skip forward to the ';' that ends the current declaration,
; or past the '}' that closes the current function body, whichever comes
; first, so that the next definition starts at a plausible boundary.
(def c:resync (lambda nil
	(prog (c depth)
		(setq depth 0)
	loop
		(c:get c)
		(cond
			((eq c 'c:eof) (c:unget c) (return nil))
			((eq c '|{|) (setq depth (add1 depth)) (go loop))
			((eq c '|}|)
				(setq depth (sub1 depth))
				(cond ((lessp depth 1) (return nil)))
				(go loop))
			((and (eq c '|;|) (zerop depth)) (return nil))
			(t (go loop))))))

; One external definition. K&R:
;
;	[storage] [type] declarator ( params ) paramdecls { body }
;	[storage] [type] declarator , declarator ... ;
;
; The two are told apart only after the declarator: a ';' or ',' means it
; was a declaration, anything else means a function body follows. The
; student's decl.l does the same at decl.l:33-37, where the non-';'
; non-',' case calls c:function -- which was left an empty stub at
; decl.l:132 because function bodies were the next assignment.
(def c:xdefn (lambda nil
	; c:where is read as a free variable by c:declare. c:decl binds it for
	; the nested cases; at the outer level this is the binding.
	(prog (s b c i c:args c:name c:where c:initval)
		(setq c:where 'at-outer)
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
			(t (c:unget c) nil)))		; K&R implicit int
		(c:get c)
		(cond
			((eq c '|;|) (return t))	; a bare struct or enum elaboration
			(t (c:unget c)))
	loop
		(setq c:args nil c:name nil c:initval nil)
		(setq i (c:item))
		; an initialiser, if there is one
		(c:get c)
		(cond
			((eq c '|=|) (setq c:initval (c:initialiser)))
			(t (c:unget c)))
		(c:get c)
		(cond
			((eq c '|;|)
				(c:declare s b i c:name)
				(return t))
			((eq c '|,|)
				(c:declare s b i c:name)
				(go loop))
			(t
				(c:unget c)
				(return (c:function s b i c:name c:args)))))))

; A function definition. The parameter names came from the declarator;
; their types come from the declarations between ')' and '{'. Anything
; not declared is int, per K&R.
(def c:function (lambda (s b i n args)
	(prog (c c:locals c:localoff c:rettype c:curfn c:breakable c:continuable
	       c:inswitch c:where ftype body sem frame)
		(setq
			c:where 'at-outer
			c:curfn n
			c:locals nil
			c:localoff 0
			c:breakable nil
			c:continuable nil
			c:switchdepth 0)
		; The declared type of the function itself, e.g. (ftn-ret int).
		; c:mktype stashes the K&R parameter name list in c:args as a side
		; effect of turning the declarator into a type (type.l:53), and it
		; runs inside c:declare -- so the caller's c:args was still nil
		; when it passed args in. Pick the real list up now.
		(c:declare s b i n)
		(and c:args (dtpr c:args) (setq args c:args))
		(setq ftype (caddr (get n 'c:global)))
		(setq c:rettype (cond
			((eq (car ftype) 'ftn-ret) (cdr ftype))
			(t (c:error n "is not declared as a function") c:typeint)))
		; K&R parameter declarations, before the opening brace.
	pdecls
		(c:get c)
		(c:unget c)
		; K&R parameter declarations open with a type -- including a
		; typedef name: cons(a, d) O *a, *d; is the common case in a
		; program that typedefs its one structure.
		(cond
			((or (c:in 'c:local-decl-head-tokens c)
			     (and (c:ident c) (c:in 'c:typedefed c)))
				(c:decl 'at-arg)
				(go pdecls)))
		; Any parameter with no declaration defaults to int.
		(do ((l args (cdr l)))
			((null l))
			(or (get (car l) 'c:arg)
				(c:defn (car l) 'c:arg (list 'arg c:typeint 0))))
		(insist '|{|)
		(setq body (list '|{| c:filename c:lineno (c:statlist)))
		; Analyse the body while the parameters and locals are still in
		; scope -- c:exprsem resolves identifiers through c:local and
		; c:arg, so this cannot be deferred.
		;
		; Its own errset, separate from the one around c:xdefn: by this
		; point the body has been consumed all the way to its closing
		; brace, so a failure here needs no resynchronisation. Letting it
		; reach the outer handler would make c:resync skip forward and
		; swallow the NEXT definition.
		(setq sem (car (errset (c:statsem body) nil)))
		; Record the frame -- every parameter and local with its type, in
		; declaration order -- BEFORE the scope is retracted, because the
		; code generator needs it and c:popscope is about to delete it.
		; Offsets are left to asm.l: slot assignment is a target decision.
		(setq frame (c:frameof args (reverse c:locals)))
		; Parameters and locals are scoped to this function, so retract
		; them before the next definition. Without this a name reused in
		; two functions would collide.
		(c:popscope args c:locals)
		(return (list 'function-definition n ftype args body sem frame s)))))

; ((name arg <type>) ... (name local <type>) ...)
(def c:frameof (lambda (args locals)
	(prog (f d)
		(setq f (mapcar '(lambda (a) (list a 'arg (cadr (get a 'c:arg)))) args))
		(do ((l locals (cdr l)))
			((null l))
			(setq d (get (car l) 'c:local))
			; a block-scope static lives in .bss, not the frame
			(or (eq (car d) 'staticlocal)
				(setq f (nconc f (ncons (list (car l) 'local (cadr d)))))))
		(return f))))

(def c:popscope (lambda (args locals)
	(do ((l args (cdr l))) ((null l)) (remprop (car l) 'c:arg))
	(do ((l locals (cdr l))) ((null l)) (remprop (car l) 'c:local))
	nil))
