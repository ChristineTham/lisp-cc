# v7cmd -- the Unix v7 user commands, compiled by the 1987 compiler
# against the 1979 C library.  The conformance suite: real programs
# by the people who invented the language.

CC	= ../bin/cc
CFLAGS	= -lv7

CMDS	= bin/basename bin/cal bin/cat bin/cb bin/cmp bin/col bin/comm \
	  bin/deroff bin/diff bin/diff3 bin/echo bin/fgrep bin/grep \
	  bin/join bin/look bin/od bin/rev bin/sort bin/split bin/sum \
	  bin/tr bin/tsort bin/uniq bin/units bin/wc bin/yes

all: $(CMDS)

bin/%: %.c
	@mkdir -p bin
	$(CC) $(CFLAGS) -o $@ $<

clean:
	rm -rf bin
