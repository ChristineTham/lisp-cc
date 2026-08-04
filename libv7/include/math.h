/*
 * Unix v7 math.h.  The declarations resolve to the host libm,
 * which is the arithmetic v7 leaned on the fpu for.
 */
extern double fabs(), floor(), ceil(), fmod(), ldexp(), frexp(), modf();
extern double sqrt(), hypot(), atof();
extern double sin(), cos(), tan(), asin(), acos(), atan(), atan2();
extern double exp(), log(), log10(), pow();
extern double sinh(), cosh(), tanh();
extern double gamma();
extern double j0(), j1(), jn(), y0(), y1(), yn();

/* v7's values were the PDP-11 float ceiling: 1.7e38 and 39.  Floating
 * here is ieee double, so the ceiling moves accordingly. */
#define HUGE	1.797693134862315708e308
#define LOGHUGE 308
