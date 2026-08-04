; Boot the Tiny C front end, for `make repl` under brucelisp.
;
; Loads the Franz compatibility prelude, then the
; 1987 driver fst.l, which pulls in type.l and semp.l and runs c:init to
; build all the token, precedence and semantic dispatch tables.
;
; The warnings about /user1/... are expected: those are the lecturer's
; framework files, which are not in this repository. See PORTING.md.

(load "lib/franz.l")
(load 'fst)

(terpr)
(princ "Tiny C front end loaded (1987 sources, brucelisp host).") (terpr)
(terpr)
(princ "Compile a file:") (terpr)
(princ "  (c:open 'foo.c) (c:xdefns) (c:close)") (terpr)
(terpr)
(princ "Compile a string:") (terpr)
(princ "  (c:opens \"int n; f(x) { return x + n; }\") (c:xdefns)") (terpr)
(terpr)
(princ "Individual phases:") (terpr)
; NOTE: the vertical bars below are backslash-escaped. PC-LISP's scanner
; (the retired first host) treated an unescaped | as a symbol delimiter
; even inside a double-quoted string, silently truncating the literal;
; the escaped form reads identically everywhere. See PORTING.md.
(princ "  (c:opens \"a + b * c\") (c:expr)          parse an expression") (terpr)
(princ "  (c:exprsem '(\|+\| 1 2))                  analyse one") (terpr)
(princ "  (c:opens \"if (a) b = 1;\") (c:stat)      parse a statement") (terpr)
(princ "  (c:findtype 'ptr-to c:typechar)         distinguished types") (terpr)
(terpr)
