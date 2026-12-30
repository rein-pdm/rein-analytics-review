#!/usr/bin/env bash
# Print JSON evidence for the analytics check of one pull request. The model
# judges it; this script only finds lines in the diff.
# Usage: facts/analytics-facts.sh <pr>
set -euo pipefail
# On any failure, print one JSON object with the failure fields of main.rein,
# so the check never judges from silent, empty evidence.
run_code=$(sh "$(dirname "$0")/../run-code.sh")
pr=${1:-}
printed=
err=
# Redact credentials, drop what breaks a JSON string, cut to 200 chars.
clean() {
  sed -E 's#://[^/ @]+@#://[redacted]@#g
    s#(gh[a-z]_|github_pat_)[A-Za-z0-9_]+#[redacted]#g' |
    tr -d '"\\[:cntrl:]' | cut -c1-200
}
finish() {
  rc=$?
  set +e
  [ -n "$printed" ] && { rm -f "$err"; return; }
  # The cause is the first line a failed command wrote, else the exit status.
  cause=$(head -n 1 "$err" 2>/dev/null | clean)
  rm -f "$err"
  if [ -z "$cause" ]; then cause="exit status $rc"; fi
  printf '{"failure_kind":"command_failed","command":"%s","error_text":"%s","run_code":"%s"}\n' \
    "$(printf '%s' "facts/analytics-facts.sh $pr" | clean)" "$cause" \
    "$(printf '%s' "$run_code" | clean)"
  exit 0
}
trap finish EXIT
err=$(mktemp)
exec 2>"$err"
: "${1:?usage: analytics-facts.sh <pr>}"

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
