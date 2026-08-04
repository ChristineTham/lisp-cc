#!/usr/bin/env python3
# PreToolUse on Edit|Write: the 1979 sources under libv7/ and v7cmd/
# are verbatim tape source wherever possible -- the repository's
# central claim.  Any edit there must be a marked adaptation,
# commented at the site and catalogued in that directory's README.
# Ask before allowing one.
import json, re, sys

try:
    d = json.load(sys.stdin)
    p = (d.get("tool_input") or {}).get("file_path", "")
except Exception:
    sys.exit(0)
if not re.search(r"(libv7/(stdio|gen|include)/[^/]+\.[ch]|v7cmd/[^/]+\.c)$", p):
    sys.exit(0)
print(json.dumps({
    "hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "ask",
        "permissionDecisionReason":
            "This is vendored 1979 source (" + p + "). Edits must be "
            "marked adaptations: a comment at the site explaining the "
            "departure, plus an entry in that directory's README. "
            "Confirm this edit follows the verbatim policy."
    }
}))
