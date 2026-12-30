#!/usr/bin/env bash
# Print JSON evidence for the analytics check of one pull request. The model
# judges it; this script only finds lines in the diff.
# Usage: facts/analytics-facts.sh <pr>
set -euo pipefail
# On any failure, print one JSON object that says the facts were not read,
# with a run code, so the check never judges from silent, empty evidence.
run_code=${CLAUDE_CODE_SESSION_ID:-$(date -u +%Y%m%dT%H%M%SZ)-$$}
printed=
err=
finish() {
  rc=$?
  set +e
  [ -n "$printed" ] && { rm -f "$err"; return; }
  # The cause is the first line a failed command wrote, else the exit status.
  cause=$(head -n 1 "$err" 2>/dev/null | tr -d '"\\[:cntrl:]' | cut -c1-120)
  rm -f "$err"
  if [ -z "$cause" ]; then cause="exit status $rc"; fi
  printf '{"not_checked":"analytics-facts.sh failed: %s (run code %s)"}\n' "$cause" "$run_code"
  exit 0
}
trap finish EXIT
err=$(mktemp)
exec 2>"$err"
pr="${1:?usage: analytics-facts.sh <pr>}"

diff=$(gh pr diff "$pr")
# Each added line as "path: text", from the unified diff.
added=$(printf '%s\n' "$diff" | awk '
  /^\+\+\+ b\// { f = substr($0, 7); next }
  /^\+\+\+ / { f = ""; next }
  /^\+/ && f != "" { print f ": " substr($0, 2) }')
paths=$(printf '%s\n' "$diff" | sed -n 's#^+++ b/##p')

# JSON array of the lines on stdin, each cut to 200 chars, at most 40.
arr() {
  { { grep -v '^$' || true; } | cut -c1-200 | head -40 || true; } | jq -R . | jq -sc .
}
# Lines of $1 that match the extended regex $2.
grab() { { printf '%s\n' "$1" | grep -E -- "$2" || true; } | arr; }

flow='(^|/)(pages?|routes?|app|views?|screens?|forms?|onboarding|auth|'
flow="${flow}sign-?(in|up)|login|signup|settings|components)/|\\.(tsx|jsx|vue|svelte)\$"
sdk='posthog|segment|analytics\.(track|identify|page)|amplitude|mixpanel'
sdk="$sdk|gtag\\(|plausible|\\btrack(Event)?\\(|logEvent\\(|\\bcapture\\("
ident='identify\(|setUserId|set_user_id|\.alias\('
pii='(email|e-?mail|phone|name|address|message|comment|query|text|input'
pii="$pii|password|token|secret|api_?key|session)"
lazy='import\(.*(posthog|segment|amplitude|mixpanel)|lazy|defer|onload'
lazy="$lazy|async.*script|requestIdleCallback"

out=$(jq -n \
  --argjson flow_files "$(grab "$paths" "$flow")" \
  --argjson event_calls "$(grab "$added" "$sdk")" \
  --argjson identify_calls "$(grab "$added" "$ident")" \
  --argjson pii_like_properties "$(grab "$added" "($sdk).*$pii")" \
  --argjson lazy_loading "$(grab "$added" "$lazy")" \
  '{flow_files:$flow_files, event_calls:$event_calls,
    identify_calls:$identify_calls, pii_like_properties:$pii_like_properties,
    lazy_loading:$lazy_loading}')
printed=1
printf '%s\n' "$out"
