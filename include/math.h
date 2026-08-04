/* math.h -- see include/stdio.h for the ground rules.  All of libm's
 * classic entry points take and return double, which arrives and
 * leaves in d0 -- no 32/64 boundary to patch. */
#ifndef TC_MATH_H
#define TC_MATH_H

extern double sqrt();
extern double fabs();
extern double floor();
extern double ceil();
extern double sin();
extern double cos();
extern double atan();
extern double atan2();
extern double exp();
extern double log();
extern double pow();
extern double atof();
extern double modf();
extern double ldexp();
extern double frexp();

#endif
