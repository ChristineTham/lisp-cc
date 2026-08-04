; run-maclisp.l -- the MacLisp-flavoured subset, on brucelisp only.
;
; Backquote and *catch/*throw are reader- and C-level features that
; PC-LISP does not have, so this suite runs under bl alone:
;
;	make test-ml

(load "lib/franz.l")
(load "lib/maclisp.l")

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

;-----------------------------------------------------------------------
; backquote, read-time
;-----------------------------------------------------------------------

(t:check 'bq-plain     `(a b c)                 '(a b c))
(t:check 'bq-unquote   `(a ,(plus 1 2) c)       '(a 3 c))
(t:check 'bq-splice    `(a ,@(list 1 2) b)      '(a 1 2 b))
(t:check 'bq-tailsplice `(x ,@(list 1 2))       '(x 1 2))
(t:check 'bq-nested-data `(a (b ,(plus 2 2)))   '(a (b 4)))
(t:check 'bq-empty-splice `(a ,@nil b)          '(a b))
(t:check 'bq-numbers   `(1 ,(add1 1) 3)         '(1 2 3))
(setq t:x 'val)
(t:check 'bq-symbol    `(quote-me ,t:x)         '(quote-me val))

;-----------------------------------------------------------------------
; *catch and *throw
;-----------------------------------------------------------------------

(t:check 'catch-plain
	(*catch 'tag (plus 1 2))
	3)

(t:check 'catch-throw
	(*catch 'tag (plus 1 (*throw 'tag 99)))
	99)

(def t:deep (lambda (n)
	(cond
		((zerop n) (*throw 'deep 'bottom))
		(t (t:deep (sub1 n))))))

(t:check 'catch-across-frames
	(*catch 'deep (t:deep 10))
	'bottom)

(t:check 'catch-nested-tags
	(*catch 'outer
		(plus 1 (*catch 'inner (*throw 'outer 42))))
	42)

; a throw must unwind dynamic bindings on its way out
(setq t:dyn 'global)
(def t:bindthrow (lambda (t:dyn) (*throw 'b t:dyn)))
(t:check 'throw-unwinds-bindings
	(list (*catch 'b (t:bindthrow 'local)) t:dyn)
	'(local global))

(t:check 'catch-alias
	(catch 'c (throw 'c 7))
	7)

;-----------------------------------------------------------------------
; the C-level list functions
;-----------------------------------------------------------------------

(t:check 'funcall     (funcall 'plus 1 2 3)          6)
(t:check 'assq        (assq 'b '((a . 1) (b . 2)))   '(b . 2))
(t:check 'assq-miss   (assq 'z '((a . 1)))           nil)
(t:check 'delq        (delq 'b (list 'a 'b 'c 'b))   '(a c))
(t:check 'delete      (delete '(1) (list '(1) 2 '(1) 3)) '(2 3))
(t:check 'nreverse    (nreverse (list 1 2 3))        '(3 2 1))
(t:check 'last        (last '(1 2 3))                '(3))
(t:check 'subst       (subst 'z 'a '(a (b a)))       '(z (b z)))
(t:check 'lessp-nary  (lessp 1 2 3 4)                t)
(t:check 'lessp-fail  (lessp 1 3 2)                  nil)
(t:check 'greaterp-nary (greaterp 5 3 1)             t)

;-----------------------------------------------------------------------
; the Lisp layer
;-----------------------------------------------------------------------

(t:check 'prog1     (prog1 1 2 3)                    1)
(t:check 'prog2     (prog2 1 2 3)                    2)
(t:check 'maplist   (maplist 'length '(1 2 3))       '(3 2 1))
(t:check 'mapcan    (mapcan '(lambda (x) (list x x)) '(1 2)) '(1 1 2 2))
(t:check 'sublis    (sublis '((a . 1) (b . 2)) '(a (b c))) '(1 (2 c)))
(t:check 'sort      (sort (list 3 1 2) 'lessp)       '(1 2 3))
(t:check 'neq       (neq 'a 'b)                      t)

; old-style do: (do var init step endtest body...)
(setq t:sum 0)
(do i 1 (add1 i) (greaterp i 5)
	(setq t:sum (plus t:sum i)))
(t:check 'old-style-do t:sum 15)

(terpr)
(princ "-----------------------------------------------") (terpr)
(princ "tests run: ") (princ t:run)
(princ "   FAILURES: ") (princ t:failed) (terpr)
(princ "-----------------------------------------------") (terpr)
