; Franz Lisp compatibility functions
(def listp (lambda (l)
	(cond
		((or (null l) (dtpr l)) t)
		(t nil))
))
