/* EXPECT 0 -- malloc'd recursive structures: build, walk, sum */
#include <stdlib.h>
struct cell { int v; struct cell *next; };
struct cell *push(head, v) struct cell *head; int v;
{
	struct cell *c;
	c = (struct cell *) malloc(sizeof(struct cell));
	c->v = v;
	c->next = head;
	return c;
}
main()
{
	struct cell *l; int s; int i;
	l = 0;
	for (i = 1; i <= 10; i++)
		l = push(l, i * i);
	s = 0;
	while (l) {
		s = s + l->v;
		l = l->next;
	}
	if (s != 385) return 1;
	return 0;
}
