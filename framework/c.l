; c.l -- scanner and core utilities for the Tiny C compiler
;
; RECONSTRUCTION. The original c.l was supplied by the course and is not in
; this repository; it lived at /user1/staff/john/ct/c and wrapped clex.o, a
; lex-generated C scanner loaded with (cfasl). This file reimplements that
; interface in Lisp. See framework/README.md for what is evidence and what
; is invention.
;
; The interface is fixed by the call sites in decl.l, semp.l, mkrexpr.l,
; pexpr.l, rexpr.l and frexpr.l:
;
;	(c:open f)	begin reading file f
;	(c:close)	finish
;	(c:token)	next token, or the symbol c:eof
;	(c:get v)	next token, ASSIGNED TO THE VARIABLE v, which is
;			not evaluated. An fexpr in the original.
;	(c:unget x)	push token x back
;	(c:error ...)	report an error; variadic
;	c:filename	symbol, current file
;	c:lineno	fixnum, current line
;
; Token representation, fixed by how the parsers test tokens:
;
;	identifier	symbol		(c:ident c) in decl.l:53
;	keyword		symbol		(c:in 'c:ctoken c)
;	operator	symbol		|+=| etc, compared with eq
;	int constant	fixnum		(fixp (c:get c)) in decl.l:90
;	char constant	fixnum		its value; char is an integer type
;	string		Lisp string	(stringp exprtree) in semp.l:38
;	end of file	c:eof

;-----------------------------------------------------------------------
; Sets as property lists
;-----------------------------------------------------------------------
; Membership is a property on the element, so testing is one plist probe.
; fst.l and fcc.l each carry an identical copy of these three; whichever
; loads last wins, and they agree.

(def c:in (lambda (x y)
	(and (symbolp y) (get y x))))

(def c:add (lambda (x y)
	(putprop y t x)))

(def c:set (lambda (x y)
	(do ((l y (cdr l)))
		((null l))
		(c:add x (car l)))))

;-----------------------------------------------------------------------
; Diagnostics
;-----------------------------------------------------------------------

(setq c:errcount 0)

(def c:error (lexpr (n)
	(prog (i)
		(setq c:errcount (add1 c:errcount) i 1)
		(princ c:filename) (princ ":") (princ c:lineno) (princ ": ")
		(do () ((greaterp i n))
			(princ (arg i))
			(and (lessp i n) (princ " "))
			(setq i (add1 i)))
		(terpr)
		(return nil))))

;-----------------------------------------------------------------------
; Character classification
;-----------------------------------------------------------------------
; (readc port eof) yields a one-character SYMBOL, so classification is
; done by putting properties on those symbols. The tables are built with
; (ascii n) rather than written as literals, because a character symbol
; such as the atom named "0" is not the fixnum 0 and cannot be written as
; a literal without ambiguity.

(setq c:eofchar (gensym))

(def c:classify (lambda nil
	(prog (i)
		; letters and underscore begin an identifier
		(do ((i 97 (add1 i))) ((greaterp i 122)) (c:add 'c:alpha (ascii i)))
		(do ((i 65 (add1 i))) ((greaterp i 90))  (c:add 'c:alpha (ascii i)))
		(c:add 'c:alpha (ascii 95))
		; decimal digits, with their values
		(do ((i 48 (add1 i))) ((greaterp i 57))
			(putprop (ascii i) (diff i 48) 'c:digval)
			(putprop (ascii i) (diff i 48) 'c:hexval)
			(c:add 'c:alnum (ascii i)))
		; identifier continuation
		(do ((i 97 (add1 i))) ((greaterp i 122)) (c:add 'c:alnum (ascii i)))
		(do ((i 65 (add1 i))) ((greaterp i 90))  (c:add 'c:alnum (ascii i)))
		(c:add 'c:alnum (ascii 95))
		; hex digits a-f and A-F
		(do ((i 97 (add1 i))) ((greaterp i 102))
			(putprop (ascii i) (diff i 87) 'c:hexval))
		(do ((i 65 (add1 i))) ((greaterp i 70))
			(putprop (ascii i) (diff i 55) 'c:hexval))
		; octal digits
		(do ((i 48 (add1 i))) ((greaterp i 55)) (c:add 'c:octal (ascii i)))
		; character -> code. PC-LISP has (ascii n) but no inverse, and a
		; character constant in C is its integer value, so build the map.
		(do ((i 1 (add1 i))) ((greaterp i 255))
			(putprop (ascii i) i 'c:code))
		; whitespace: space, tab, newline, return, formfeed, vertical tab
		(c:set 'c:white (list (ascii 32) (ascii 9) (ascii 10)
			(ascii 13) (ascii 12) (ascii 11)))
		(setq
			c:nl	(ascii 10)
			c:quote	(ascii 34)		; "
			c:tick	(ascii 39)		; '
			c:bslash (ascii 92)		; \
			c:hash	(ascii 35)		; #
			c:slash	(ascii 47)		; /
			c:star	(ascii 42))		; *
		(return nil))))

;-----------------------------------------------------------------------
; Operators
;-----------------------------------------------------------------------
; The same 46 punctuators as c:chartoks in fst.l:28, listed here because
; the scanner is loaded before those tables exist -- fcc.l:1 loads c.l as
; its very first form. Longest match wins, so >>= beats >> beats >.

(setq c:punctuators '(
	|!| |!=| |%| |%=| |&| |&&| |&=| |(| |)|
	|*| |*=| |+| |++| |+=| |,| |-| |--| |-=| |->| |.|
	|/| |/=| |:| |;| |<| |<<| |<<=| |<=| |=| |==| |>|
	|>=| |>>| |>>=| |[| |]| |^| |^=| |{| |\||
	|\|=| |\|\|| |}| |~| |?|))

;-----------------------------------------------------------------------
; Character stream
;-----------------------------------------------------------------------

(setq c:port nil c:pushback nil c:toklist nil
      c:filename 'stdin c:lineno 0)

(def c:getc (lambda nil
	(prog (ch)
		(cond
			(c:pushback
				(setq ch (car c:pushback) c:pushback (cdr c:pushback)))
			; c:opens scans a string: there is no port, and the pushback
			; is the whole input. Once it is empty we are at end of file.
			((null c:port) (return c:eofchar))
			(t (setq ch (readc c:port c:eofchar))))
		(and (eq ch c:nl) (setq c:lineno (add1 c:lineno)))
		(return ch))))

(def c:ungetc (lambda (ch)
	(and (eq ch c:nl) (setq c:lineno (sub1 c:lineno)))
	(setq c:pushback (cons ch c:pushback))
	nil))

(def c:eofp (lambda (ch) (eq ch c:eofchar)))

(def c:peekc (lambda nil
	(prog (ch)
		(setq ch (c:getc))
		(or (c:eofp ch) (c:ungetc ch))
		(return ch))))

; The integer value of a character, built by c:classify above.
(def c:charcode (lambda (ch)
	(or (get ch 'c:code) 0)))

;-----------------------------------------------------------------------
; Whitespace and comments
;-----------------------------------------------------------------------
; K&R C has /* */ only. // is C99 and is NOT accepted, deliberately.
;
; A # in column one is a cpp line marker. fst.l:2 runs the source through
; /lib/cpp first, and cpp emits "# 42 file.c" to keep diagnostics pointing
; at the original source -- which is why c:filename and c:lineno exist as
; scanner state at all.

(def c:skipspace (lambda nil
	(prog (ch nx bol)
		(setq bol t)
	loop
		(setq ch (c:getc))
		(cond
			((c:eofp ch) (return ch))
			((c:in 'c:white ch)
				(setq bol (eq ch c:nl))
				(go loop))
			((and bol (eq ch c:hash))
				(c:cppline)
				(setq bol t)
				(go loop))
			((eq ch c:slash)
				(setq nx (c:getc))
				(cond
					((eq nx c:star) (c:comment) (setq bol nil) (go loop))
					(t (c:ungetc nx) (return ch))))
			(t (return ch))))))

(def c:comment (lambda nil
	(prog (ch nx)
	loop
		(setq ch (c:getc))
		(cond
			((c:eofp ch) (c:error "unterminated comment") (return nil))
			((eq ch c:star)
				(setq nx (c:getc))
				(cond
					((eq nx c:slash) (return nil))
					(t (c:ungetc nx) (go loop))))
			(t (go loop))))))

; # 42 "foo.c"   or   #line 42 "foo.c"   or a plain #directive to ignore
(def c:cppline (lambda nil
	(prog (ch n name)
		; skip to the first digit or end of line
	skip
		(setq ch (c:getc))
		(cond
			((c:eofp ch) (return nil))
			((eq ch c:nl) (return nil))
			((get ch 'c:digval) (c:ungetc ch))
			(t (go skip)))
		(setq n (c:number))
		(and (fixp n) (setq c:lineno n))
		; optional "filename"
	rest
		(setq ch (c:getc))
		(cond
			((c:eofp ch) (return nil))
			((eq ch c:nl) (return nil))
			((eq ch c:quote)
				(setq name (c:string))
				(setq c:filename (implode (explode name)))
				(go rest))
			(t (go rest))))))

;-----------------------------------------------------------------------
; Token classes
;-----------------------------------------------------------------------

; identifier or keyword -- both are plain symbols; the parsers separate
; them with (c:ident x), which is "symbol and not in c:ctoken".
(def c:name (lambda (ch)
	(prog (l)
		(setq l (ncons ch))
	loop
		(setq ch (c:getc))
		(cond
			((and (not (c:eofp ch)) (c:in 'c:alnum ch))
				(nconc l (ncons ch))
				(go loop))
			(t (or (c:eofp ch) (c:ungetc ch))
			   (return (implode l)))))))

; A float constant is carried as TEXT -- (fconst . "1.5e3") -- from here
; to the assembler, which parses it in the .double directive.  The
; compiler never does floating arithmetic itself, so the Lisp hosts need
; no flonums.  K&R has no float suffixes, so none are read.
(def c:floatrest (lambda (chars)
	(prog (ch)
	frac
		(setq ch (c:getc))
		(cond
			((and (not (c:eofp ch)) (get ch 'c:digval))
				(setq chars (nconc chars (ncons ch)))
				(go frac)))
		; not a digit: either the exponent marker or the end
		(cond
			((or (c:eofp ch)
			     (not (or (eq ch (ascii 101)) (eq ch (ascii 69)))))
				(or (c:eofp ch) (c:ungetc ch))
				(return (cons 'fconst (c:mkstring chars)))))
		(setq chars (nconc chars (ncons (ascii 101))))
		(setq ch (c:getc))
		(cond
			((and (not (c:eofp ch))
			      (or (eq ch (ascii 43)) (eq ch (ascii 45))))
				(setq chars (nconc chars (ncons ch)))
				(setq ch (c:getc))))
	expo
		(cond
			((and (not (c:eofp ch)) (get ch 'c:digval))
				(setq chars (nconc chars (ncons ch)))
				(setq ch (c:getc))
				(go expo)))
		(or (c:eofp ch) (c:ungetc ch))
		(return (cons 'fconst (c:mkstring chars))))))

; Integer constant: decimal, 0-prefixed octal, 0x hex. Any U/L suffix is
; accepted and discarded -- Tiny C has only int and char.
(def c:number (lambda nil
	(prog (ch v d chars c2)
		(setq v 0)
		(setq ch (c:getc))
		(cond
			; 0x... or 0X...
			((and (eq ch (ascii 48)) (c:hexprefix))
				(do ((c (c:getc) (c:getc)))
					((or (c:eofp c) (null (setq d (get c 'c:hexval))))
						(or (c:eofp c) (c:ungetc c)))
					(setq v (sum (times v 16) d)))
				(c:intsuffix)
				(return v))
			; 0... octal -- unless a . or exponent turns up, in which case
			; the whole spelling was a decimal float all along: 0.5, 0e3,
			; even 017.5 (EXTENSION: K&R floats)
			((eq ch (ascii 48))
				(setq chars (ncons (ascii 48)))
				(do ((c (c:getc) (c:getc)))
					((or (c:eofp c) (not (c:in 'c:octal c)))
						(or (c:eofp c) (setq c2 c)))
					(setq chars (nconc chars (ncons c)))
					(setq v (sum (times v 8) (get c 'c:digval))))
				(cond
					((and c2 (eq c2 (ascii 46)))
						(return (c:floatrest
							(nconc chars (ncons (ascii 46))))))
					((and c2 (or (eq c2 (ascii 101)) (eq c2 (ascii 69))))
						(c:ungetc c2)
						(return (c:floatrest chars)))
					(c2 (c:ungetc c2)))
				(c:intsuffix)
				(return v))
			; decimal -- or, if a . or exponent follows, a float constant,
			; collected as text (EXTENSION: K&R floats).  NOTE: the branch
			; runs in THIS prog so its returns leave c:number itself.
			(t (c:ungetc ch)
				(do ((c (c:getc) (c:getc)))
					((or (c:eofp c) (null (setq d (get c 'c:digval))))
						(or (c:eofp c) (setq c2 c)))
					(setq chars (nconc chars (ncons c)))
					(setq v (sum (times v 10) d)))
				(cond
					((and c2 (eq c2 (ascii 46)))
						(return (c:floatrest
							(nconc chars (ncons (ascii 46))))))
					((and c2 (or (eq c2 (ascii 101)) (eq c2 (ascii 69))))
						(c:ungetc c2)
						(return (c:floatrest chars)))
					(c2 (c:ungetc c2)))
				(c:intsuffix)
				(return v))))))

(def c:hexprefix (lambda nil
	(prog (ch)
		(setq ch (c:getc))
		(cond
			((or (eq ch (ascii 120)) (eq ch (ascii 88))) (return t))
			(t (or (c:eofp ch) (c:ungetc ch)) (return nil))))))

(def c:intsuffix (lambda nil
	(prog (ch)
	loop
		(setq ch (c:getc))
		(cond
			((c:eofp ch) (return nil))
			((memq ch (list (ascii 117) (ascii 85) (ascii 108) (ascii 76)))
				(go loop))
			(t (c:ungetc ch) (return nil))))))

; Backslash escape, shared by character and string constants.
; K&R: \n \t \b \r \f \\ \' \" \0 and \ddd octal.
(def c:escape (lambda nil
	(prog (ch v n)
		(setq ch (c:getc))
		(cond
			((c:eofp ch) (c:error "end of file in escape") (return 0))
			((eq ch (ascii 110)) (return 10))	; \n
			((eq ch (ascii 116)) (return 9))	; \t
			((eq ch (ascii 98))  (return 8))	; \b
			((eq ch (ascii 114)) (return 13))	; \r
			((eq ch (ascii 102)) (return 12))	; \f
			((eq ch (ascii 118)) (return 11))	; \v
			((eq ch (ascii 97))  (return 7))	; \a
			((c:in 'c:octal ch)
				(setq v (get ch 'c:digval) n 1)
				(do ()
					((greaterp n 2))
					(setq ch (c:getc))
					(cond
						((and (not (c:eofp ch)) (c:in 'c:octal ch))
							(setq v (sum (times v 8) (get ch 'c:digval))
							      n (add1 n)))
						(t (or (c:eofp ch) (c:ungetc ch))
						   (setq n 3))))
				(return v))
			(t (return (c:charcode ch)))))))

; 'a' -- a character constant is an integer in C.
(def c:charconst (lambda nil
	(prog (ch v)
		(setq ch (c:getc))
		(cond
			((c:eofp ch) (c:error "end of file in character constant") (return 0))
			((eq ch c:bslash) (setq v (c:escape)))
			(t (setq v (c:charcode ch))))
		(setq ch (c:getc))
		(or (eq ch c:tick)
			(prog nil
				(c:error "unterminated character constant")
				(or (c:eofp ch) (c:ungetc ch))))
		(return v))))

; "..." -- returns a Lisp string, which is what semp.l:38 tests for.
(def c:string (lambda nil
	(prog (ch l)
		(setq l nil)
	loop
		(setq ch (c:getc))
		(cond
			((c:eofp ch)
				(c:error "unterminated string")
				(return (c:mkstring (reverse l))))
			((eq ch c:quote) (return (c:mkstring (reverse l))))
			((eq ch c:bslash)
				(setq l (cons (ascii (c:escape)) l))
				(go loop))
			(t (setq l (cons ch l)) (go loop))))))

; PC-LISP has no constructor that takes characters to a string, so build a
; symbol with implode and take its print name. (implode nil) is nil rather
; than the empty symbol, so "" is special-cased.
(def c:mkstring (lambda (chars)
	(cond
		((null chars) (substring "x" 1 0))
		(t (get_pname (implode chars))))))

; Longest-match punctuator. Tries three characters, then two, then one.
(def c:punct (lambda (ch)
	(prog (c2 c3 s)
		(setq c2 (c:getc))
		(cond
			((c:eofp c2)
				(return (c:punct1 ch))))
		(setq c3 (c:getc))
		(cond
			((not (c:eofp c3))
				(setq s (implode (list ch c2 c3)))
				(and (c:in 'c:punctuator s) (return s))
				(c:ungetc c3))
			(t nil))
		(setq s (implode (list ch c2)))
		(and (c:in 'c:punctuator s) (return s))
		(c:ungetc c2)
		(return (c:punct1 ch)))))

(def c:punct1 (lambda (ch)
	(cond
		((c:in 'c:punctuator ch) ch)
		(t (c:error "unknown character" ch) (c:token)))))

;-----------------------------------------------------------------------
; The scanner proper
;-----------------------------------------------------------------------

; Fold a run of type words into one base type: "unsigned long int" is
; unsigned, "long int" is int, "short int" is short.
(def c:foldsyn (lambda (tk)
	(prog (nx best)
		(and (null (memq tk '(long signed unsigned short)))
			(return tk))
		(setq best (cond
			((eq tk 'unsigned) 'unsigned)
			((eq tk 'short) 'short)
			(t 'int)))
	loop
		(setq nx (c:scan1))
		(cond
			((eq nx 'unsigned) (setq best 'unsigned) (go loop))
			; EXTENSION: unsigned short is the synthetic base ushort;
			; dropping the short here made od's words 8 bytes wide
			((and (eq nx 'short) (eq best 'unsigned))
				(setq best 'ushort)
				(go loop))
			((eq nx 'short) (setq best 'short) (go loop))
			((memq nx '(long signed int)) (go loop))
			(t (c:unget nx) (return best))))))

(def c:scan (lambda nil
	(prog (ch)
		(setq ch (c:skipspace))
		(return (cond
			((c:eofp ch) 'c:eof)
			((c:in 'c:alpha ch) (c:name ch))
			((get ch 'c:digval) (c:ungetc ch) (c:number))
			; .5 is a float constant; . followed by anything else is the
			; member operator (EXTENSION: K&R floats)
			((and (eq ch (ascii 46)) (get (c:peekc) 'c:digval))
				(c:floatrest (ncons (ascii 46))))
			((eq ch c:quote) (c:string))
			((eq ch c:tick) (c:charconst))
			(t (c:punct ch)))))))

; A pushback stack rather than a single slot: parseenum in decl.l:211
; ungets a token it never read, and the expression parsers unget on every
; failed lookahead.
(def c:token (lambda nil
	(prog (x)
		(cond
			(c:toklist
				(setq x (car c:toklist) c:toklist (cdr c:toklist))
				(return x))
			(t (return (c:foldsyn (c:scan1))))))))

; c:scan1 is the raw scanner; c:token folds type synonyms over it.
(def c:scan1 (lambda nil (c:scan)))

(def c:unget (lambda (x)
	(setq c:toklist (cons x c:toklist))
	nil))

(def c:peek (lambda nil
	(prog (x)
		(setq x (c:token))
		(c:unget x)
		(return x))))

; (c:get v) assigns the next token to the variable v, which is NOT
; evaluated, and returns it. The original was an fexpr; a macro is the
; same thing here. Every parser in this repository is written against
; this convention -- see decl.l:14, mkrexpr.l:21, pexpr.l:16.
(def c:get (macro (l)
	(list 'setq (cadr l) '(c:token))))

;-----------------------------------------------------------------------
; Files
;-----------------------------------------------------------------------

(def c:open (lambda (f)
	(prog (n)
		(setq n (concat f))
		(or (filestat n)
			(return (c:error "cannot open" n)))
		(setq
			c:port (fileopen n "r")
			c:filename f
			c:lineno 1
			c:pushback nil
			c:toklist nil
			c:errcount 0)
		(return t))))

(def c:close (lambda nil
	(and c:port (close c:port))
	(setq c:port nil c:pushback nil c:toklist nil)
	nil))

; Scan a string instead of a file. Not part of the original interface,
; but the lecturer's (cx "char c; int i;") in bl0 implies something like
; it existed, and it makes the compiler testable without temp files.
(def c:opens (lambda (s)
	(prog (chars)
		(setq
			c:port nil
			c:filename 'string
			c:lineno 1
			c:toklist nil
			c:errcount 0
			c:pushback (append (explode s) (ncons c:eofchar)))
		(return t))))

;-----------------------------------------------------------------------
; Identifiers
;-----------------------------------------------------------------------
; An identifier is a symbol that is not a reserved token. fst.l and fcc.l
; both redefine this identically after loading c.l.

(def c:ident (lambda (x)
	(and
		(symbolp x)
		(not (c:in 'c:ctoken x)))))

;-----------------------------------------------------------------------
; Tables and c:init
;-----------------------------------------------------------------------
; msgs places these here:
;
;	Introducing c:typebool, c:typeftnretint, c:typeptrtochar
;	which are distinguished types (see c:init in c.l).
;
; so c.l owned the token tables and the initialiser. fst.l and fcc.l each
; carry their own copy and redefine c:init after loading this file, which
; is why the README calls it duplicated three ways. The copy here follows
; fst.l, the later and fuller of the two.
;
; The BruceLisp drivers -- cc.l, st.l -- depend on this: unlike fst.l and
; fcc.l they define no tables of their own, they just (load 'c) and then
; call (c:init).

; float and double added as EXTENSIONS: K&R has them, Tiny C did not.
; c:init builds c:typefloat and c:typedouble from this list unchanged.
; ushort is not a keyword: the scanner never produces it.  It is the
; fold of the two-token base "unsigned short" (od.c stores its words
; that way), synthesised by c:basepair in the declaration parsers.
(setq c:base-types '(char int void float double unsigned short ushort))
(setq c:storage-classes '(extern static register typedef))
(setq c:keywords '(char int void float double extern static register typedef
	struct union enum sizeof if else while do for switch
	case default return break continue long unsigned short signed))

; long and signed fold to int -- on this target int IS the machine word,
; so K&R's long >= int holds with equality.  unsigned and short are REAL
; types now: unsigned selects udiv/lsr/unsigned-compare, short is a
; 16-bit storage width.  Runs like "unsigned long int" collapse to the
; strongest word present.
(setq c:typesynonyms '(long signed))
(setq c:chartoks c:punctuators)

(setq c:binprec '(
	(R |,|)
	(R |=| |&=| |\|=| |+=| |-=| |*=| |/=| |%=| |>>=| |<<=| |^=|)
	(L |\|\||)
	(L |&&|)
	(L |\||)
	(L |^|)
	(L |&|)
	(L |==| |!=|)
	(L |>| |<| |>=| |<=|)
	(L |>>| |<<|)
	(L |+| |-|)
	(L |%| |/| |*|)))

(setq c:semfuncs '(
	(|c:[sem| |[|)
	(|c:,sem| |,|)
	(|c:=sem| |=|)
	(c:assopsem |&=| |\|=| |+=| |-=| |*=| |/=| |%=| |>>=| |<<=| |^=|)
	(c:boolsem |\|\|| |&&|)
	(c:arithsem |\|| |^| |&| |>>| |<<| |+| |-| |%| |/| |*|)
	(c:eqsem |==| |!=|)
	(c:compsem |>| |<| |>=| |<=|)
	(|c:.sem| |.|)
	(|c:->sem| |->|)))

(setq c:binops '(|[| ptrdiff ptradd ptrsub lchar))

(setq c:unops '(|++| |--| |post++| |post--|
	|&| |*| |-| |!| |~| |u&| |u*| |u-|
	sxtchar rchar))

(setq c:statforms '(
	(|{| c:statlist)
	(if |(| c:cexpr |)| c:stat c:optelsepart)
	(while |(| c:cexpr |)| c:stat)
	(do c:stat while |(| c:cexpr |)| |;|)
	(switch |(| c:cexpr |)| c:stat)
	(case c:const |:| c:stat)
	(default |:| c:stat)
	(for |(| c:optexpr |;| c:optexpr |;| c:optexpr |)| c:stat)
	(return c:optexpr |;|)
	(break |;|)
	(continue |;|)
	; EXTENSION, not 1987: goto.  K&R has it; Tiny C left it out.
	(goto c:gotolabel |;|)
	(|;| c:nullstat)))

(setq c:statdefault '(c:cexpr |;|))

(setq c:statsems '(
	(|{| c:semmap c:chkslist)
	(if c:semmap c:chkbool c:chks c:chkopts)
	(while c:loopsem c:chkbool c:chks)
	(do c:loopsem c:chks c:chkbool)
	(switch c:switchsem c:chkint c:chks)
	(case c:casesem c:chknil c:chks)
	(default c:defaultsem c:chks)
	(for c:loopsem c:chkoptexpr c:chkoptbool c:chkoptexpr c:chks)
	(return c:semmap c:chkretexpr)
	(break c:breaksem)
	(continue c:continuesem)
	(goto c:semmap c:chknil)
	(label c:semmap c:chknil c:chks)
	(|;| c:semmap)
	(expr c:semmap c:chkexpr)))

(setq c:doneinit nil)

(def c:init (lambda nil
	(do ((l c:base-types (cdr l)) (b))
		((null l))
		(setq b (car l))
		(set (concat 'c:type b)
			(putprop (car l) (ncons (car l)) 'c:basetype)))
	(setq c:typebool '(c:bool))
	(setq c:typeptrtochar (c:findtype 'ptr-to c:typechar))
	(setq c:typeftnretint (c:findtype 'ftn-ret c:typeint))
	(do ((i 0 (1+ i)) (l c:binprec (cdr l)) (p))
		((null l))
		(setq p (eq (caar l) 'L))
		(do ((m (cdar l) (cdr m)) (o))
			((null m))
			(setq o (car m))
			(c:add 'c:binop o)
			(putprop o i 'c:prec)
			(and p (c:add 'c:left o))))
	(do ((l c:semfuncs (cdr l)) (f))
		((null l))
		(setq f (caar l))
		(do ((m (cdar l) (cdr m)))
			((null m))
			(putprop (car m) f 'c:semfunc)))
	(do ((l c:statforms (cdr l)))
		((null l))
		(putprop (caar l) (cdar l) 'c:statform))
	(do ((l c:statsems (cdr l)))
		((null l))
		(putprop (caar l) (cdar l) 'c:statsem))
	(c:set 'c:base-types c:base-types)
	(c:set 'c:storage-classes c:storage-classes)
	(c:set 'c:aggs '(struct union))
	(c:set 'c:binop c:binops)
	(c:set 'c:unop c:unops)
	(c:set 'c:casttype c:base-types)
	(c:add 'c:casttype 'ptr-to)
	(c:set 'c:local-decl-head-tokens c:base-types)
	(c:set 'c:local-decl-head-tokens c:storage-classes)
	(c:set 'c:local-decl-head-tokens '(enum struct union))
	(c:set 'c:ctoken c:chartoks)
	(c:set 'c:ctoken c:keywords)
	(c:add 'c:ctoken 'c:eof)
	(setq c:doneinit t)))

;-----------------------------------------------------------------------
; Initialisation
;-----------------------------------------------------------------------

(c:classify)
(c:set 'c:punctuator c:punctuators)
