
;	Type routines.  Types are found in trees under
;	the indicator c:type on the property list of the
;	modifier.  The modifier is one of ptr-to, ftn-ret
;	or array-of-N.  The tree has car and cadr as
;	subtrees and cddr as value.  The car of the value
;	is the modifier and the cdr the modified type.
;	Hence the value is a list, readable as a type.

;	Construct a type tree node.

(def c:constype (lambda (m i)
	(cons nil (cons nil (cons m i)))))

;	Find the distinguished version of a type.
;	m is the modifier.
;	i is a distinguished type.

(def c:findtype (lambda (m i)
	(cond
		; empty tree
		((null (get m 'c:type))
			(cddr (putprop m (c:constype m i) 'c:type)))
		; search tree
		(t (do ((l (get m 'c:type)) (y) (v (maknum i)))
			; test for eq of subtype
			((eq (cdr (setq y (cddr l))) i) y)
			; car tree is for values which are less, cadr greater
			(or
				(lessp v (maknum (cdr y)))
				(setq l (cdr l)))
			; replace empty subtree
			(and
				(null (car l))
				(return (cddar (rplaca l (c:constype m i)))))
			; follow tree
			(setq l (car l)))))))

;	Construct a type from a basetype and a list of modifiers.
;	Pick up argument list.  Call findtype repeatedly.

(def c:mktype (lambda (b x)
	(do ((l) (m))
		((null x) b)
		(setq l (car x))
		(setq x (cdr x))
		(cond
			((fixp l)
				(setq m (concat 'array-of- l))
				(putprop m l 'c:arraydim))
			((dtpr l)
				(and x
					(c:error "badly placed formal list"))
				(setq c:args l)
				(setq m 'ftn-ret))
			(t
				(setq m l)))
		(setq b (c:findtype m b)))))
