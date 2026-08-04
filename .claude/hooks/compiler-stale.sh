#!/usr/bin/env python3
# PostToolUse on Edit|Write: after any change to a compiler source
# (*.l), remind the session that make does not track the compiler --
# libv7 objects and v7cmd binaries compiled by the OLD compiler go
# stale silently.  This exact oversight once cost an hour of phantom
# debugging (printf reading garbage doubles from a stale printf.o).
import json, sys

try:
    d = json.load(sys.stdin)
    p = (d.get("tool_input") or {}).get("file_path", "")
except Exception:
    sys.exit(0)
if not p.endswith(".l"):
    sys.exit(0)
print(json.dumps({
    "hookSpecificOutput": {
        "hookEventName": "PostToolUse",
        "additionalContext":
            "Compiler source changed (" + p.split("/")[-1] + "). "
            "make does NOT track the compiler: run `make -C libv7 clean "
            "&& make libv7` and rebuild v7cmd/bin before trusting any "
            "-lv7 result, and re-run `make bootstrap` before claiming "
            "the fixed point holds."
    }
}))
