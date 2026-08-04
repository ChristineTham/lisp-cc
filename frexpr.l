; Franz Lisp interface to rexpr and pexpr
; Load before using (expr)
;
; To test rexpr, do this:
;	(eval (mkrexpr c:binprec))
;	(getexpr 'file)
;
; To test pexpr, do this:
;	(load 'pexpr)
;	(mkpexpr c:binprec)
;	(getexpr 'file)
;
; Chris Tham (christie)
; SID: 8444828

(load '/user1/staff/john/ct/c)
(load 'mkrexpr)

(def term (lambda nil
	(c:token)
))

(def getexpr (lambda (f)
	(c:open f)
	(do
		((c (c:token) (c:token)))
		((eq c 'c:eof) (c:close))
		(or (eq c '|;|) (c:unget c))
		(print (expr))
		(terpr)
)))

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
