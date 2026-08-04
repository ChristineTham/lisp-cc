; Minimal stand-in for the scanner interface in the missing c.l
;
; The 1987 course framework supplied c.l, which wrapped a lex-generated C
; scanner (clex.o, loaded with cfasl). Neither is in this repository. This
; file implements just enough of that interface to drive the expression
; parsers from a list of tokens, so that mkrexpr.l and pexpr.l can be
; exercised. It is a test fixture, not a replacement for c.l -- it does no
; lexing at all.
;
; The interface, reconstructed from the call sites:
;
;	(c:token)	return the next token, or c:eof at end
;	(c:get v)	assign the next token to the VARIABLE v -- note that
;			v is not evaluated. This was an fexpr in c.l.
;	(c:unget x)	push x back
;	(c:error ...)	report an error, variadic
;	(c:open f)	begin reading
;	(c:close)	finish

(setq c:toks nil c:filename 'test c:lineno 0 c:errors 0)

; Load the token list to be served by c:token.
(def c:feed (lambda (l)
	(setq c:toks l c:errors 0)
	nil))

(def c:token (lambda nil
	(prog (x)
		(and (null c:toks) (return 'c:eof))
		(setq x (car c:toks) c:toks (cdr c:toks))
		(return x))))

; (c:get v) takes an UNEVALUATED variable name and assigns the next token
; to it, returning the token. A macro reproduces the fexpr behaviour.
(def c:get (macro (l)
	(list 'setq (cadr l) '(c:token))))

(def c:unget (lambda (x)
	(setq c:toks (cons x c:toks))
	nil))

(def c:error (lexpr (n)
	(prog (i)
		(setq c:errors (add1 c:errors) i 1)
		(princ "c:error:")
		(do () ((greaterp i n))
			(princ " ")
			(princ (arg i))
			(setq i (add1 i)))
		(terpr)
		(return nil))))

; (term) is the bottom of both expression parsers -- the leaf reader that
; mkrexpr's generated expr11 and pexpr's expr both call. rexpr.l:19 and
; frexpr.l:19 define it exactly this way.
(def term (lambda nil
	(c:token)))

(def c:open (lambda (f) (setq c:filename f c:lineno 1) nil))

(def c:close (lambda nil nil))
