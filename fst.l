(setq
	c:cpp "/lib/cpp -DTINY -I/user1/other/brucee/i"
	c:cflags ""
	c:doneinit nil)

;	Misc

;	Set membership.  Indicator is set name.

(def c:in (lambda (x y)
	(and (symbolp y) (get y x))))

;	Add to set.

(def c:add (lambda (x y)
	(putprop y t x)))

;	Construct a set.

(def c:set (lambda (x y)
	(do ((l y (cdr l)))
		((null l))
		(c:add x (car l)))))

; float and double added as EXTENSIONS: K&R has them, Tiny C did not.
; c:init builds c:typefloat and c:typedouble from this list unchanged.
(setq c:base-types '(char int void float double unsigned short))
(setq c:storage-classes '(extern static register typedef))

(setq c:chartoks '(|!| |!=| |%| |%=| |&| |&&| |&=| |(| |)|
	|*| |*=| |+| |++| |+=| |,| |-| |--| |-=| |->| |.|
	|/| |/=| |:| |;| |<| |<<| |<<=| |<=| |=| |==| |>|
	|>=| |>>| |>>=| |[| |]| |^| |^=| |{| |\|| |\|=|
	|\|\|| |}| |~|))

(setq c:keywords '(char int void float double extern static register typedef
		struct union enum sizeof if else while do for switch
		case default return break continue))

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
	; c:exprsem dispatches these two through c:semfunc like the rest, so
	; leaving them out of this table made (apply nil ...) fail on every
	; member access.  The handlers were there all along in semp.l.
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

(def c:init (lambda nil
	; Construct distinguished bastetypes, their markers
	; (like c:typeint) and map from token via c:basetype.
	(do ((l c:base-types (cdr l)) (b))
		((null l))
		(setq b (car l))
		(set (concat 'c:type b)
			(putprop (car l) (ncons (car l)) 'c:basetype)))
	(setq c:typebool '(c:bool))
	(setq c:typeptrtochar (c:findtype 'ptr-to c:typechar))
	(setq c:typeftnretint (c:findtype 'ftn-ret c:typeint))
	; binary operators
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
	; statement forms
	(do ((l c:statforms (cdr l)))
		((null l))
		(putprop (caar l) (cdar l) 'c:statform))
	; statement semantic templates
	(do ((l c:statsems (cdr l)))
		((null l))
		(putprop (caar l) (cdar l) 'c:statsem))
	; token sets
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

;	An identifier is a symbol that's not a keyword.

(def c:ident (lambda (x)
	(and
		(symbolp x)
		(not (c:in 'c:ctoken x)))))

; Interface to load and test semantic parser

(load '/user1/staff/john/ct/c)
(load 'type)
(load '/user1/other/brucee/lib/lisp/decl)
(load '/user1/other/brucee/lib/lisp/expr)
(load '/user1/other/brucee/lib/lisp/stat)
(load '/user1/other/brucee/lib/lisp/sem2)
(load 'semp)

(def cc (lambda (x)
	(c:open x)
	(c:xdefns)
	(c:close)))

(def startcc (lambda nil
	(cond ((fork) (wait)))))

(c:init)
(cfasl '~john/ct/clex.o '_clexit 'c::lex 'f "-ll")

; simulate asm primitives

(def a:globl (lambda (v)))

(def a:comm (lambda (v s)))

(def a:lcomm (lambda (v s)))
