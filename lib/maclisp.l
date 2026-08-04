; maclisp.l -- a MacLisp-flavoured convenience layer, in Lisp.
;
; This is a SUBSET chosen for usefulness, not a compatibility claim:
; brucelisp provides the C-level pieces (funcall, assq, delq, delete,
; nreverse, last, subst, *catch/*throw, n-ary lessp/greaterp, and a
; read-time backquote); this file adds what is comfortably expressed in
; Lisp, and defines portable fallbacks (getd-guarded) so the file does
; not depend on any one host's C level -- a habit from when the retired
; PC-LISP ran this code too.
;
; Deliberately absent, and why, in brucelisp/README: bignums,
; flonums, arrays, readtables, fasl, and a garbage collector.

;-----------------------------------------------------------------------
; Fallbacks: define only when the host lacks the primitive.
;-----------------------------------------------------------------------

(or (getd 'nreverse)
	(def nreverse (lambda (l) (reverse l))))

(or (getd 'funcall)
	(def funcall (lexpr (n)
		(prog (r i)
			(setq i n)
		loop
			(cond ((greaterp i 1)
				(setq r (cons (arg i) r))
				(setq i (sub1 i))
				(go loop)))
			(return (apply (arg 1) r))))))

(or (getd 'assq)
	(def assq (lambda (x l)
		(prog nil
		loop
			(cond ((null l) (return nil))
			      ((eq (caar l) x) (return (car l))))
			(setq l (cdr l))
			(go loop)))))

(or (getd 'last)
	(def last (lambda (l)
		(prog nil
		loop
			(cond ((null l) (return nil))
			      ((null (cdr l)) (return l)))
			(setq l (cdr l))
			(go loop)))))

(or (getd 'delq)
	(def delq (lambda (x l)
		(cond
			((null l) nil)
			((eq (car l) x) (delq x (cdr l)))
			(t (cons (car l) (delq x (cdr l))))))))

(or (getd 'delete)
	(def delete (lambda (x l)
		(cond
			((null l) nil)
			((equal (car l) x) (delete x (cdr l)))
			(t (cons (car l) (delete x (cdr l))))))))

(or (getd 'subst)
	(def subst (lambda (new old tree)
		(cond
			((equal tree old) new)
			((dtpr tree)
				(cons (subst new old (car tree))
				      (subst new old (cdr tree))))
			(t tree)))))

;-----------------------------------------------------------------------
; The comfortable extras.
;-----------------------------------------------------------------------

(def prog1 (lexpr (n) (arg 1)))
(def prog2 (lexpr (n) (arg 2)))

(def neq (lambda (a b) (not (eq a b))))

(def maplist (lambda (f l)
	(prog (r)
	loop
		(cond ((null l) (return (nreverse r))))
		(setq r (cons (funcall f l) r))
		(setq l (cdr l))
		(go loop))))

(def mapcan (lambda (f l)
	(prog (r)
	loop
		(cond ((null l) (return r)))
		(setq r (nconc r (funcall f (car l))))
		(setq l (cdr l))
		(go loop))))

(def sublis (lambda (al x)
	(prog (e)
		(setq e (assq x al))
		(return (cond
			(e (cdr e))
			((dtpr x) (cons (sublis al (car x)) (sublis al (cdr x))))
			(t x))))))

; insertion sort by a two-argument predicate -- small lists, no hurry
(def sort (lambda (l p)
	(prog (r)
	loop
		(cond ((null l) (return r)))
		(setq r (sort:ins (car l) r p))
		(setq l (cdr l))
		(go loop))))

(def sort:ins (lambda (x l p)
	(cond
		((null l) (ncons x))
		((funcall p x (car l)) (cons x l))
		(t (cons (car l) (sort:ins x (cdr l) p))))))
