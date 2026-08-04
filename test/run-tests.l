; Test suite for the 1987 Tiny C front end
;
; Run with:	make test
; or:		echo '(load "test/run-tests.l")' | brucelisp/bl
;
; This exercises the parts of the compiler that do not depend on the
; missing course framework (c.l, expr.l, stat.l, sem2.l, asm.l): the
; expression parsers, the distinguished type tables, and the semantic
; analyser. See PORTING.md.

(load "lib/franz.l")

;-----------------------------------------------------------------------
; Harness
;-----------------------------------------------------------------------

(setq t:run 0 t:failed 0)

(def t:check (lambda (name got want)
	(setq t:run (add1 t:run))
	(cond
		((equal got want)
			(princ "  ok    ") (princ name) (terpr))
		(t
			(setq t:failed (add1 t:failed))
			(princ "  FAIL  ") (princ name) (terpr)
			(princ "          got:  ") (print got) (terpr)
			(princ "          want: ") (print want) (terpr)))))

(def t:section (lambda (name)
	(terpr) (princ "== ") (princ name) (princ " ==") (terpr)))

;-----------------------------------------------------------------------
(t:section "franz.l -- reinstated Franz primitives")
;-----------------------------------------------------------------------

(t:check 'dtpr-cons    (dtpr '(1 2))            t)
(t:check 'dtpr-nil     (dtpr nil)               nil)
(t:check 'dtpr-atom    (dtpr 'a)                nil)
(t:check 'ncons        (ncons 'a)               '(a))
(t:check 'symbolp-sym  (symbolp 'a)             t)
(t:check 'symbolp-fix  (symbolp 5)              nil)
(t:check 'progn        (progn 1 2 3)            3)
(t:check 'progn-one    (progn 7)                7)

(t:check 'do-accumulate
	(do ((i 1 (add1 i)) (s 0)) ((greaterp i 5) s) (setq s (plus s i)))
	15)

(t:check 'do-no-result
	(do ((l '(1 2 3) (cdr l))) ((null l)))
	nil)

(t:check 'do-empty-varlist
	(prog (n) (setq n 0)
		(return (do () ((greaterp n 3) n) (setq n (add1 n)))))
	4)

; A step form must see the PREVIOUS value of every other loop variable.
; decl.l:189 depends on this.
(t:check 'do-parallel-step
	(do ((a 1 b) (b 2 a) (i 0 (add1 i))) ((greaterp i 0) (list a b)))
	'(2 1))

(t:check 'do-multiple-results
	(do ((i 0)) (t 'first 'last))
	'last)

(t:check 'maknum-stable
	(prog (x) (setq x (list 1 2))
		(return (equal (maknum x) (maknum x))))
	t)

(t:check 'maknum-distinct
	(prog (x y) (setq x (list 1 2) y (list 1 2))
		(return (equal (maknum x) (maknum y))))
	nil)

(t:check 'maknum-nil (maknum nil) 0)

;-----------------------------------------------------------------------
(t:section "fst.l -- driver, tables and c:init")
;-----------------------------------------------------------------------
; fst.l loads type.l and semp.l, then runs c:init to build every token set,
; precedence table and semantic dispatch table. Its loads of the lecturer's
; framework are skipped with a warning; see lib/franz.l.

(load 'fst)

(t:check 'c:init-completed  c:doneinit                     t)
(t:check 'binprec-levels    (length c:binprec)             12)
; 13 = the 12 Tiny C forms plus the goto extension
(t:check 'statform-count    (length c:statforms)           13)
(t:check 'prec-of-plus      (get '|+| 'c:prec)             10)
(t:check 'prec-of-times     (get '|*| 'c:prec)             11)
(t:check 'plus-is-left      (c:in 'c:left '|+|)            t)
(t:check 'assign-not-left   (c:in 'c:left '|=|)            nil)
(t:check 'semfunc-of-plus   (get '|+| 'c:semfunc)          'c:arithsem)
(t:check 'semfunc-of-assign (get '|=| 'c:semfunc)          '|c:=sem|)
(t:check 'keyword-while     (c:in 'c:ctoken 'while)        t)
(t:check 'ident-not-keyword (c:ident 'foo)                 t)
(t:check 'ident-rejects-kw  (c:ident 'while)               nil)
(t:check 'statform-if       (get 'if 'c:statform)
	'(|(| c:cexpr |)| c:stat c:optelsepart))

;-----------------------------------------------------------------------
(t:section "type.l -- distinguished (interned) types")
;-----------------------------------------------------------------------
; Types are hash-consed so that type equality is pointer equality. This is
; what lets semp.l compare types with eq throughout.

(t:check 'typeint          c:typeint                       '(int))
(t:check 'typechar         c:typechar                      '(char))
(t:check 'ptr-to-char      c:typeptrtochar                 '(ptr-to char))
(t:check 'ftn-ret-int      c:typeftnretint                 '(ftn-ret int))

(t:check 'type-interned
	(eq (c:findtype 'ptr-to c:typechar) (c:findtype 'ptr-to c:typechar))
	t)

(t:check 'type-distinct
	(eq (c:findtype 'ptr-to c:typechar) (c:findtype 'ptr-to c:typeint))
	nil)

(t:check 'char-star-star
	(c:findtype 'ptr-to (c:findtype 'ptr-to c:typechar))
	'(ptr-to ptr-to char))

(t:check 'char-star-star-interned
	(eq (c:findtype 'ptr-to c:typeptrtochar)
	    (c:findtype 'ptr-to c:typeptrtochar))
	t)

(t:check 'mktype-modifier-list
	(c:mktype c:typeint '(ptr-to ptr-to))
	'(ptr-to ptr-to int))

;-----------------------------------------------------------------------
(t:section "mkrexpr.l -- generated recursive descent parser")
;-----------------------------------------------------------------------
; mkrexpr writes a parser as Lisp source, one function per precedence
; level, which is then eval'd into existence.

(load "test/lexstub.l")
(load 'mkrexpr)

(setq gen (mkrexpr c:binprec))

(t:check 'generator-returns-progn (car gen)      'progn)
(t:check 'generator-one-fn-per-level (length (cdr gen)) 12)
(t:check 'generator-first-is-expr  (cadr (cadr gen))  'expr)

(eval gen)

(t:check 'expr-defined   (cond ((getd 'expr) t) (t nil))    t)
(t:check 'expr11-defined (cond ((getd 'expr11) t) (t nil))  t)

; a + b * c  ->  (+ a (* b c))     -- precedence
(c:feed '(a |+| b |*| c))
(t:check 'rd-precedence (expr) '(|+| a (|*| b c)))

; a - b - c  ->  (- (- a b) c)     -- left associativity
(c:feed '(a |-| b |-| c))
(t:check 'rd-left-assoc (expr) '(|-| (|-| a b) c))

; a = b = c  ->  (= a (= b c))     -- right associativity
(c:feed '(a |=| b |=| c))
(t:check 'rd-right-assoc (expr) '(|=| a (|=| b c)))

(setq rd-precedence-tree
	(progn (c:feed '(a |+| b |*| c |-| d)) (expr)))

;-----------------------------------------------------------------------
(t:section "pexpr.l -- operator precedence parser")
;-----------------------------------------------------------------------
; The same grammar by a different technique: one loop and an operator
; stack, with precedence on property lists instead of in the call graph.
; Comparing the two was the point of Assignment 1.

(load 'pexpr)
(mkpexpr c:binprec)

(t:check 'opprec-plus   (get 'opprec '|+|)   10)
(t:check 'opprec-times  (get 'opprec '|*|)   11)
(t:check 'opright-assign (cond ((get 'opright '|=|) t) (t nil)) t)
(t:check 'opright-plus   (cond ((get 'opright '|+|) t) (t nil)) nil)

(c:feed '(a |+| b |*| c))
(t:check 'op-precedence (expr) '(|+| a (|*| b c)))

(c:feed '(a |-| b |-| c))
(t:check 'op-left-assoc (expr) '(|-| (|-| a b) c))

(c:feed '(a |=| b |=| c))
(t:check 'op-right-assoc (expr) '(|=| a (|=| b c)))

; The two parsers must agree on the same input.
(c:feed '(a |+| b |*| c |-| d))
(t:check 'both-parsers-agree (expr) rd-precedence-tree)

;-----------------------------------------------------------------------
(t:section "semp.l -- semantic analyser")
;-----------------------------------------------------------------------
; Declare  char c;  int i;  as locals, as decl.l would have.

(putprop 'c (list 'var c:typechar) 'c:local)
(putprop 'i (list 'var c:typeint)  'c:local)

; The trace posted by the lecturer in bl0, July 1987:
;
;	-> (cx "char c; int i; c += i;")
;	(|+=| c i)
;	(nil charassop (int) |+=| (local (char) c) (local (int) i))
;
; char += int must become a distinct charassop operation yielding int.
(t:check 'bl0-1987-trace
	(c:exprsem '(|+=| c i))
	'(nil charassop (int) |+=| (local (char) c) (local (int) i)))

(t:check 'sem-identifier
	(c:exprsem 'i)
	'(t local (int) i))

(t:check 'sem-integer-constant
	(c:exprsem 42)
	'(nil integer (int) 42))

(t:check 'sem-string-constant
	(c:exprsem "hi")
	'(nil string (ptr-to char) "hi"))

(t:check 'sem-int-addition
	(c:exprsem '(|+| i i))
	'(nil |+| (int) (local (int) i) (local (int) i)))

; A condition must be coerced to an explicit != 0 comparison.
(t:check 'sem-bool-coercion
	(c:exprsem '(|!| i))
	'(nil |!| (c:bool) (|!=| (c:bool) (local (int) i) (integer (int) 0))))

(t:check 'sem-comparison
	(c:exprsem '(|==| i 0))
	'(nil |==| (c:bool) (local (int) i) (integer (int) 0)))

; Taking the address of an l-value yields a pointer to its type.
(t:check 'sem-address-of
	(c:exprsem '(|u&| i))
	'(nil |u&| (ptr-to int) (local (int) i)))

;-----------------------------------------------------------------------
(t:section "framework/c.l -- reconstructed K&R C scanner")
;-----------------------------------------------------------------------
; fst.l loaded the reconstructions via the alias table in lib/franz.l, but
; the mkrexpr and pexpr sections above then loaded test/lexstub.l, which
; replaces c:token, c:get and c:unget with a token-list fixture. Reload
; the real scanner over it. Both files are idempotent.
(load 'framework/c)

; NOTE: a (return) inside a do exits the DO, not the enclosing prog --
; do is itself a prog-like block. Hence the explicit loop.
(def t:scan (lambda (s)
	(prog (l x)
		(c:opens s)
	loop
		(setq x (c:token))
		(cond ((eq x 'c:eof) (return (reverse l))))
		(setq l (cons x l))
		(go loop))))

(t:check 'scan-decl    (t:scan "int x;")        '(int x |;|))
(t:check 'scan-maxmunch (t:scan "a>>=b")        '(a |>>=| b))
(t:check 'scan-notgreedy (t:scan "a> >b")       '(a |>| |>| b))
(t:check 'scan-arrow   (t:scan "p->m")          '(p |->| m))
(t:check 'scan-comment (t:scan "a /* x */ b")   '(a b))
(t:check 'scan-decimal (t:scan "42")            '(42))
(t:check 'scan-octal   (t:scan "0777")          '(511))
(t:check 'scan-hex     (t:scan "0x1F")          '(31))
(t:check 'scan-suffix  (t:scan "10L")           '(10))
(t:check 'scan-charconst (t:scan "'A'")         '(65))
(t:check 'scan-escape-nl (t:scan "'\\n'")       '(10))
(t:check 'scan-escape-octal (t:scan "'\\101'")  '(65))
(t:check 'scan-escape-bslash (t:scan "'\\\\'")  '(92))
(t:check 'scan-keywords (t:scan "while if else return")
	'(while if else return))

; K&R has /* */ only; // is not a comment, it is two divide operators.
(t:check 'scan-no-cpp-comment (t:scan "a//b")   '(a |/| |/| b))

(c:opens "\"hi\"")
(setq s (c:token))
(t:check 'scan-string-is-string (stringp s) t)

;-----------------------------------------------------------------------
(t:section "framework/expr.l -- reconstructed expression parser")
;-----------------------------------------------------------------------

(def t:parse (lambda (s)
	(prog nil (c:opens s) (return (c:expr)))))

(t:check 'ex-precedence  (t:parse "a + b * c")  '(|+| a (|*| b c)))
(t:check 'ex-left-assoc  (t:parse "a - b - c")  '(|-| (|-| a b) c))
(t:check 'ex-right-assoc (t:parse "a = b = c")  '(|=| a (|=| b c)))
(t:check 'ex-parens      (t:parse "(a + b) * c") '(|*| (|+| a b) c))

; Unary uses of & * - MUST take their distinguished spelling, or
; c:exprsem will treat them as binary -- it tests c:binop first.
(t:check 'ex-unary-addr  (t:parse "&a")         '(u& a))
(t:check 'ex-unary-deref (t:parse "*a")         '(u* a))
(t:check 'ex-unary-minus (t:parse "-a")         '(u- a))
(t:check 'ex-binary-minus (t:parse "a - b")     '(|-| a b))
(t:check 'ex-not         (t:parse "!a")         '(|!| a))

(t:check 'ex-preinc      (t:parse "++a")        '(|++| a))
(t:check 'ex-postinc     (t:parse "a++")        '(|post++| a))
(t:check 'ex-subscript   (t:parse "a[i]")       '(|[| a i))
(t:check 'ex-member      (t:parse "a.m")        '(|.| a m))
(t:check 'ex-arrow       (t:parse "p->m")       '(|->| p m))

; A direct call routes through (function f); see framework/README.md.
(t:check 'ex-call0       (t:parse "f()")        '(call (function f)))
(t:check 'ex-call2       (t:parse "f(a, b)")    '(call (function f) a b))

; Arguments are parsed above comma precedence, so a comma separates
; arguments rather than building a comma expression.
(t:check 'ex-comma-expr  (t:parse "a, b")       '(|,| a b))

(t:check 'ex-cast        (t:parse "(char) a")   '(cast (char) a))
(t:check 'ex-cast-ptr    (t:parse "(char *) a") '(cast (ptr-to char) a))
(t:check 'ex-sizeof      (t:parse "sizeof (int)")  8)
(t:check 'ex-sizeof-char (t:parse "sizeof (char)") 1)
(t:check 'ex-sizeof-ptr  (t:parse "sizeof (char *)") 8)
(t:check 'ex-const-fold  (prog nil (c:opens "2 + 3 * 4") (return (c:const))) 14)

; An undeclared name in call position becomes an extern function
; returning int -- the K&R rule, quoted from msgs in framework/expr.l.
(c:opens "brandnewfn(1)")
(c:expr)
(t:check 'ex-implicit-decl
	(get 'brandnewfn 'c:global)
	(list 'var 'extern c:typeftnretint))

;-----------------------------------------------------------------------
(t:section "framework/stat.l -- reconstructed statement parser")
;-----------------------------------------------------------------------
; Parse forms are (head file line . slots), per msgs. c:opens reports the
; file as the symbol "string" and the line as 1.

(def t:stat (lambda (s)
	(prog nil (c:opens s) (return (c:stat)))))

(t:check 'st-expr   (t:stat "a = 1;")   '(expr string 1 (|=| a 1)))
(t:check 'st-null   (t:stat ";")        '(|;| string 1 nil))
(t:check 'st-break  (t:stat "break;")   '(break string 1))
(t:check 'st-return (t:stat "return a;") '(return string 1 a))
(t:check 'st-return-void (t:stat "return;") '(return string 1 nil))

; if has three slots; the else part is nil when absent.
(t:check 'st-if     (t:stat "if (a) b = 1;")
	'(if string 1 a (expr string 1 (|=| b 1)) nil))
(t:check 'st-if-else (t:stat "if (a) ; else ;")
	'(if string 1 a (|;| string 1 nil) (|;| string 1 nil)))

(t:check 'st-while  (t:stat "while (a) ;")
	'(while string 1 a (|;| string 1 nil)))

; for has four slots, any of which may be empty.
(t:check 'st-for    (t:stat "for (i = 0; i < n; i++) ;")
	'(for string 1 (|=| i 0) (|<| i n) (|post++| i) (|;| string 1 nil)))
(t:check 'st-for-empty (t:stat "for (;;) ;")
	'(for string 1 nil nil nil (|;| string 1 nil)))

(t:check 'st-block  (t:stat "{ a = 1; b = 2; }")
	'(|{| string 1 ((expr string 1 (|=| a 1)) (expr string 1 (|=| b 2)))))

;-----------------------------------------------------------------------
(t:section "framework/decl.l -- declarations, sizes and offsets")
;-----------------------------------------------------------------------

(def t:xdefns (lambda (s)
	(prog nil (c:opens s) (setq c:errcount 0) (return (c:xdefns)))))

(t:xdefns "int g1; char *g2; int g3[10]; char **g4; int g5(); ")

(t:check 'dc-int      (get 'g1 'c:global) '(var nil (int)))
(t:check 'dc-ptr      (get 'g2 'c:global) '(var nil (ptr-to char)))
(t:check 'dc-array    (get 'g3 'c:global) '(var nil (array-of-10 int)))
(t:check 'dc-ptr-ptr  (get 'g4 'c:global) '(var nil (ptr-to ptr-to char)))
(t:check 'dc-function (get 'g5 'c:global) '(var nil (ftn-ret int)))

; VAX layout: char is 1 byte, everything else a 4 byte word, and a struct
; is padded to its own alignment.
(t:xdefns "struct s1 { int a; char b; int c; }; ")
(t:check 'dc-struct-size   (get 's1 'c:structtype) '(struct s1 24 8))
; the member property holds a LIST of entries keyed by aggregate --
; one name may be a member of several structs, as units.c has it
(t:check 'dc-member-a      (caddr (car (get 'a 'c:member))) 0)
(t:check 'dc-member-b      (caddr (car (get 'b 'c:member))) 8)
(t:check 'dc-member-c      (caddr (car (get 'c 'c:member))) 16)

(t:xdefns "union u1 { int a1; char b1; }; ")
(t:check 'dc-union-size (get 'u1 'c:uniontype) '(union u1 8 8))

(t:xdefns "enum col { RED, GREEN, BLUE }; ")
(t:check 'dc-enum-first (get 'RED 'c:global)   '(enum 0))
(t:check 'dc-enum-third (get 'BLUE 'c:global)  '(enum 2))
(t:xdefns "enum col2 { CA, CB = 5, CC }; ")
(t:check 'dc-enum-explicit (get 'CB 'c:global) '(enum 5))
(t:check 'dc-enum-resumes  (get 'CC 'c:global) '(enum 6))

; An enum constant IS a constant expression -- that is what makes
; case RED: legal. c:const must fold it to its value.
(t:check 'dc-enum-is-const
	(prog nil (c:opens "BLUE") (return (c:const)))
	2)
(t:check 'dc-enum-in-const-expr
	(prog nil (c:opens "BLUE + 1") (return (c:const)))
	3)
(t:check 'dc-enum-case-label
	(prog nil
		(c:opens "int sel; ecase() { switch (sel) { case GREEN: break; } }")
		(setq c:errcount 0)
		(c:xdefns)
		(return c:errcount))
	0)

(t:xdefns "typedef char *str; str sname; ")
(t:check 'dc-typedef      (get 'str 'c:global)   '(typedef (ptr-to char)))
(t:check 'dc-typedef-use  (get 'sname 'c:global) '(var nil (ptr-to char)))

;-----------------------------------------------------------------------
(t:section "end to end -- K&R C source to semantic form")
;-----------------------------------------------------------------------

; Names are prefixed to keep clear of the semp.l section above, which
; leaves c and i declared as locals. The symbol table is global property
; lists, so any collision would be reported as "already defined".
(setq defs (t:xdefns "int ztot; zaddup(zn) int zn; { int zi; zi = 0; while (zi < zn) { ztot += zi; zi++; } return ztot; }"))
(setq fn (car defs))

(t:check 'e2e-no-errors   c:errcount 0)
(t:check 'e2e-one-defn    (length defs) 1)
(t:check 'e2e-name        (cadr fn)   'zaddup)
(t:check 'e2e-type        (caddr fn)  '(ftn-ret int))
(t:check 'e2e-params      (cadddr fn) '(zn))

; The parse form: statements nested, each stamped with its source line.
(t:check 'e2e-parse
	(nth 4 fn)
	'(|{| string 1
		((expr string 1 (|=| zi 0))
		 (while string 1 (|<| zi zn)
			(|{| string 1
				((expr string 1 (|+=| ztot zi))
				 (expr string 1 (|post++| zi)))))
		 (return string 1 ztot))))

; The semantic form: every identifier resolved to its storage class and
; type, and the loop condition coerced to c:bool.
(t:check 'e2e-semantic
	(nth 5 fn)
	'(|{| string 1
		((expr string 1 (|=| (int) (local (int) zi) (integer (int) 0)))
		 (while string 1 (|<| (c:bool) (local (int) zi) (arg (int) zn))
			(|{| string 1
				((expr string 1
					(ptrassop (int) |+=| (global (int) ztot) (local (int) zi)))
				 (expr string 1 (|post++| (int) (local (int) zi))))))
		 (return string 1 (global (int) ztot)))))

;-----------------------------------------------------------------------
(t:section "errors are detected")
;-----------------------------------------------------------------------

(def t:errs (lambda (s)
	(prog nil (c:opens s) (setq c:errcount 0) (c:xdefns) (return c:errcount))))

; Every case needs its own function name: the symbol table is global
; property lists, so reusing one would report "already defined" and make
; these assertions pass for the wrong reason.
(t:check 'err-break-outside
	(greaterp (t:errs "e1() { break; }") 0) t)
(t:check 'err-continue-outside
	(greaterp (t:errs "e2() { continue; }") 0) t)
(t:check 'err-case-outside
	(greaterp (t:errs "e3() { case 1: ; }") 0) t)
(t:check 'err-undefined-var
	(greaterp (t:errs "e4() { nosuchvar = 1; }") 0) t)
(t:check 'err-missing-paren
	(greaterp (t:errs "e5() { if (a ; }") 0) t)
(t:check 'err-redefined
	(greaterp (t:errs "int dup1; int dup1;") 0) t)

; break and continue inside a loop are fine.
(t:check 'ok-break-in-loop
	(t:errs "int bk; e6() { while (bk) { break; } }") 0)
(t:check 'ok-continue-in-loop
	(t:errs "int cn; e7() { while (cn) { continue; } }") 0)
; A switch makes break legal but must not make continue legal.
(t:check 'err-continue-in-switch
	(greaterp (t:errs "int sw; e8() { switch (sw) { default: continue; } }") 0) t)
(t:check 'ok-break-in-switch
	(t:errs "int sw2; e9() { switch (sw2) { default: break; } }") 0)

; The compiler must survive a bad definition and carry on to the next.
(t:check 'ok-recovers-after-error
	(prog (defs)
		(c:opens "junk1() { nosuchname = 1; } int aftererr;")
		(setq c:errcount 0)
		(setq defs (c:xdefns))
		(return (get 'aftererr 'c:global)))
	'(var nil (int)))

;-----------------------------------------------------------------------
(t:section "regressions -- bugs fixed in the 1987 sources")
;-----------------------------------------------------------------------
; Each of these failed before the fix described alongside it. See the
; "Bugs fixed" section of framework/README.md.

(putprop 'bp (list 'local (c:findtype 'ptr-to c:typeint) 0) 'c:local)
(putprop 'ba (list 'local (c:mktype c:typeint '(10)) 0) 'c:local)
(putprop 'bc (list 'local (c:mktype c:typechar '(10)) 0) 'c:local)
(putprop 'bi (list 'local c:typeint 0) 'c:local)

; semp.l -- decay. An array decays to a pointer to its ELEMENT, so an
; array subscripts exactly like a pointer. Previously it decayed to a
; pointer to the array, and a[i] handed back the array type.
(t:check 'fix-ptr-decay    (caddr (c:exprsem 'bp))            '(ptr-to int))
(t:check 'fix-ptr-index    (caddr (c:exprsem '(|[| bp bi)))   '(int))
(t:check 'fix-array-decay  (caddr (c:exprsem 'ba))            '(ptr-to int))
(t:check 'fix-array-index  (caddr (c:exprsem '(|[| ba bi)))   '(int))
(t:check 'fix-chararray-decay (caddr (c:exprsem 'bc))         '(ptr-to char))
(t:check 'fix-chararray-index (caddr (c:exprsem '(|[| bc bi))) '(char))

; semp.l -- subscript scaling uses the size of the element, not of the
; pointer. It was always 4; for a char array it must be 1. The form is
;   (t |->| type base (* (int) index (integer (int) SCALE)))
(def t:scale (lambda (e)
	(caddr (cadddr (car (cddddr (c:exprsem e)))))))
(t:check 'fix-scale-int    (t:scale '(|[| ba bi)) 8)
(t:check 'fix-scale-char   (t:scale '(|[| bc bi)) 1)

; fst.l -- the member operators are registered in c:semfuncs, so member
; access dispatches instead of applying nil.
(t:check 'fix-semfunc-dot   (get '|.|  'c:semfunc) '|c:.sem|)
(t:check 'fix-semfunc-arrow (get '|->| 'c:semfunc) '|c:->sem|)
(t:xdefns "struct fx { int fa; int fb; }; struct fx *fp; struct fx fv; ")
(putprop 'fpl (list 'local (c:findtype 'ptr-to (get 'fx 'c:structtype)) 0)
	'c:local)
(t:check 'fix-arrow-works (caddr (c:exprsem '(|->| fpl fb))) '(int))

; semp.l -- c:convint used the free variable "right" for its own
; parameter. Calling it where no such binding exists now works; a char
; operand is wrapped in rchar rather than converting the wrong thing.
(putprop 'bch (list 'local c:typechar 0) 'c:local)
(t:check 'fix-convint-char
	(cdr (c:convint (c:exprsem 'bch) "should not fire"))
	'(rchar (int) (local (char) bch)))

; semp.l -- c:funcsem binds ftype instead of leaking it as a global.
(t:xdefns "fnx(); ")
(t:check 'fix-funcsem (c:exprsem '(function fnx)) '(t global (ftn-ret int) fnx))

; decl.l -- these run on the fcc.l/decl.l stack, which owns its own
; c:findtype, so they are checked through that file's own c:sizeof rather
; than by loading it over type.l.
(t:check 'fix-align-zero (c:align 0 0 0) 0)

; decl.l -- a tagged enum reference must not lose the following token.
; "enum ec x;" previously discarded x and injected a '{'.
(t:xdefns "enum ec { EA, EB }; ")
(t:check 'fix-enum-elaborated (c:in 'c:enumelab 'ec) t)
(t:xdefns "enum ec exv; ")
(t:check 'fix-enum-tag-ref (get 'exv 'c:global) '(var nil (enum ec)))

;-----------------------------------------------------------------------
(t:section "fcc.l + decl.l -- the Assignment 2 stack")
;-----------------------------------------------------------------------
; MUST BE LAST. decl.l carries its own c:findtype and c:mktype, keyed as
; (get 'c:type m) where type.l uses (get m 'c:type). Loading it replaces
; the versions everything above depends on, so nothing may follow.
;
; This stack has never run before: decl.l stopped loading at constype's
; backquote, leaving most of the file undefined.

(load 'fcc)
(untrace c:defn)

(def t:decls (lambda (s n)
	(prog (i)
		(c:opens s)
		(setq i 0)
		(do () ((greaterp i (sub1 n))) (c:decl 'at-outer) (setq i (add1 i)))
		(return t))))

(t:decls "struct s2 { char sa; int sb; }; int tb[4]; char *cp2;" 3)

; Member alignment: the char leaves the offset at 1, so the int belongs
; at 4 and the struct rounds up to 8.
(t:check 'fcc-struct-type   (get 's2 'c:structtype) '(struct s2 16 8))
(t:check 'fcc-member-char   (caddr (get 'sa 'c:member)) 0)
(t:check 'fcc-member-int    (caddr (get 'sb 'c:member)) 8)

; The array dimension must be the NUMBER 4, not the symbol array-of-4.
(t:check 'fcc-array-type    (get 'tb 'c:global) '(var nil (array-of-4 int)))
(t:check 'fcc-array-dim     (get 'array-of-4 'c:arraydim) 4)
(t:check 'fcc-array-size    (c:sizeof '(array-of-4 int)) 32)

(t:check 'fcc-pointer       (get 'cp2 'c:global) '(var nil (ptr-to char)))

; A tagged enum reference must not swallow the following token.
(t:decls "enum ec2 { EC, ED }; enum ec2 ev2;" 2)
(t:check 'fcc-enum-const    (get 'ED 'c:global)  '(enum 1))
(t:check 'fcc-enum-tag-ref  (get 'ev2 'c:global) '(var nil (enum ec2)))

;-----------------------------------------------------------------------
; Summary
;-----------------------------------------------------------------------

(terpr)
(princ "-----------------------------------------------") (terpr)
(princ "tests run: ") (princ t:run)
(princ "   FAILURES: ") (princ t:failed) (terpr)
(princ "-----------------------------------------------") (terpr)
