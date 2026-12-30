#!/bin/sh
# Print the run code of this run. It is never empty. A caller that exports
# RUN_CODE gives every line of its run the same code.
echo "${RUN_CODE:-${CLAUDE_CODE_SESSION_ID:-$(date -u +%Y%m%dT%H%M%SZ)-$$}}"
