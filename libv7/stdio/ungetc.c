#include <stdio.h>

ungetc(c, iop)
register FILE *iop;
{
	if (c == EOF)
		return(-1);
	if ((iop->_flag&_IOREAD)==0 || iop->_ptr <= iop->_base)
		if (iop->_ptr == iop->_base && iop->_cnt==0)
			*iop->_ptr++;
		else
			return(-1);
	iop->_cnt++;
	--iop->_ptr;
	/* On the pdp-11 string constants were writable data, so pushing
	 * a character back into a string read by sscanf simply rewrote
	 * the byte it came from.  Here string constants live in the text
	 * segment; when the character is the one already there -- which
	 * is every pushback scanf ever does -- leave the store alone. */
	if (*iop->_ptr != c)
		*iop->_ptr = c;
	return(0);
}
