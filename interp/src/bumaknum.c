

/*
 | PC-LISP (C) 1984-1989 Peter J.Ashwood-Smith
 |
 | ADDED FOR lisp-cc: not part of upstream PC-LISP. See interp/PROVENANCE.md.
 */
#include <stdio.h>
#include <math.h>
#include <stdint.h>
#include "lisp.h"


/*************************************************************************
 ** bumaknum : Franz Lisp compatibility. (maknum x) returns the machine **
 ** address of x as a fixnum. Franz programs use this to impose an arb- **
 ** itrary but stable total order on objects that have no natural one,  **
 ** so that they can be held in a search tree keyed on identity rather  **
 ** than value.  (maknum nil) is 0.                                     **
 **                                                                     **
 ** STABILITY: cons cells and symbols are managed by mark-and-gather    **
 ** over fixed blocks and are never relocated, so their addresses are   **
 ** stable for the life of the process. The *heap* (string and array    **
 ** bodies) IS compacted -- see CompactHeapBlock in limman.c -- so an   **
 ** address taken of a string may change across a garbage collection.   **
 ** Ordering a long-lived structure by (maknum <string>) is therefore   **
 ** unsafe; ordering one by (maknum <list>) or (maknum <symbol>) is     **
 ** safe. The Tiny C type tables in type.l/decl.l order lists only.     **
 **                                                                     **
 ** Franz Lisp had the same caveat for a different reason: it did not   **
 ** compact, but maknum values were invalidated by any GC that moved    **
 ** the object. See the Franz Lisp Manual, section on maknum/makval.    **
 *************************************************************************/
struct conscell * bumaknum(struct conscell *form)
{      if ((form != NULL)&&(form->cdrp == NULL))
           return(newintop((long int)(uintptr_t) form->carp));
       ierror("maknum");  /*  doesn't return  */
       return NULL;   /*  keep compiler happy  */
}
