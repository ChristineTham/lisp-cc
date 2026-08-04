/*
 * exit -- flush the standard i/o streams, then leave.
 *
 * On the PDP-11 this lived in cuexit.s.  _exit is the host's;
 * everything before it is v7's own _cleanup in flsbuf.c.
 *
 * One host difference worth knowing: v7's crt0 called exit when
 * main returned, so buffers always flushed.  Here a return from
 * main goes back to the host runtime, which flushes only its own
 * stdio -- a v7 program should end with exit(n), which real v7
 * programs did anyway.
 */
exit(status)
{
	_cleanup();
	_exit(status);
}
