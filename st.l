; Interface to load and test semantic parser

(load 'debug)
(load 'c)
(load 'asm)
(load 'type)
(load 'decl)
(load 'expr)
(load 'sem2)
(load 'stat)
(load 'semp)

(def cc (lambda (x)
	(c:open x)
	(c:xdefns)
	(c:close)))

(c:init)
