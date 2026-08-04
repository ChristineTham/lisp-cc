(load '/user1/staff/john/ct/c)
(load 'decl)

(def cc (lambda (file)
	(c:open file)
	(do ((c (c:token) (c:token)))
		((eq c 'c:eof) (c:close))
		(c:unget c)
		(c:decl 'at-outer))
))

(trace c:defn)
; (trace c:decl c:item c:opt-args c:const-expr c:declare c:function insist c:findtype constype c:mktype c:enum parseenum c:defn c:agg parseagg mk-anon-name check-no-args mk-type-name def-agg-enum)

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

(setq c:base-types '(char int void))
(setq c:storage-classes '(extern static register typedef))

(setq c:chartoks '(|!| |!=| |%| |%=| |&| |&&| |&=| |(| |)|
	|*| |*=| |+| |++| |+=| |,| |-| |--| |-=| |->| |.|
	|/| |/=| |:| |;| |<| |<<| |<<=| |<=| |=| |==| |>|
	|>=| |>>| |>>=| |[| |]| |^| |^=| |{| |\|| |\|=|
	|\|\|| |}| |~|))

(setq c:keywords '(char int void extern static register typedef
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

(setq c:binops '(|[| ptrdiff ptradd lchar))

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
	(|;| c:nullstat)))

(setq c:statdefault '(c:cexpr |;|))

(setq c:statsems '(
	(|{| c:\{sem c:chkslist)
	(if c:ifsem c:chkbool c:chks c:chkopts)
	(while c:whilesem c:chkbool c:chks)
	; The do entry carried a stray literal "while", giving it three
	; checkers for two slots, and case had a bare nil where a no-op
	; checker belongs -- (apply nil ...) is an error.  fst.l fixed both.
	(do c:dosem c:chks c:chkbool)
	(switch c:switchsem c:chkint c:chks)
	(case c:casesem c:chknil c:chks)
	(default c:defaultsem c:chks)
	(for c:forsem c:chkoptexpr c:chkoptbool c:chkoptexpr c:chks)
	(return c:returnsem c:chkretexpr)
	(break c:breaksem)
	(continue c:continuesem)
	(|;| c:\;sem)
	(expr c:exprsem c:chkexpr)))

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
	; p was assigned but never bound -- the do bound an unused r instead.
	(do ((i 0 (1+ i)) (l c:binprec (cdr l)) (p))
		((null l))
		(setq p (eq (caar l) 'L))
		(do ((m (cdar l) (cdr m)) (o))
			((null m))
			(setq o (car m))
			(c:add 'c:binop o)
			(putprop o i 'c:prec)
			(and p (c:add 'c:left o))))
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
	(c:set 'c:binop c:binops)
	(c:set 'c:unop c:unops)
	(c:set 'c:local-decl-head-tokens c:base-types)
	(c:set 'c:local-decl-head-tokens c:storage-classes)
	(c:set 'c:local-decl-head-tokens '(enum struct union))
	(c:set 'c:ctoken c:chartoks)
	(c:set 'c:ctoken c:keywords)
	(c:add 'c:ctoken 'c:eof)))

;	An identifier is a symbol that's not a keyword.

(def c:ident (lambda (x)
	(and
		(symbolp x)
		(not (c:in 'c:ctoken x)))))

(c:init)
