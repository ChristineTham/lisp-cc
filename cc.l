(load 'trace)
(load 'c)
(load 'decl)

(c:init)

(def cc (lambda (file)
	(c:open file)
	(do ((c (c:token) (c:token)))
		((eq c 'c:eof) (c:close))
		(c:unget c)
		(c:decl 'at-outer))
))

(trace c:defn)
; (trace c:decl c:item c:opt-args c:const-expr c:declare c:function insist c:findtype constype c:mktype c:enum parseenum c:defn c:agg parseagg mk-anon-name check-no-args mk-type-name def-agg-enum)
