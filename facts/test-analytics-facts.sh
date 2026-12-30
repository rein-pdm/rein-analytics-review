#!/bin/sh
# Check that analytics-facts.sh prints the failure fields with a run code
# when gh fails, never empty evidence.
cd "$(dirname "$0")/.." || exit 1
unset RUN_CODE
fail=0
stub=$(mktemp -d) || exit 1
trap 'rm -rf "$stub"' EXIT
printf '#!/bin/sh\necho "HTTP 502: bad gateway" >&2\nexit 1\n' >"$stub/gh"; chmod +x "$stub/gh"
out=$(PATH="$stub:$PATH" CLAUDE_CODE_SESSION_ID=rc-test bash facts/analytics-facts.sh https://github.com/o/r/pull/1 2>/dev/null)
case $out in
  '{"failure_kind":"command_failed","command":"facts/analytics-facts.sh https://github.com/o/r/pull/1","error_text":"HTTP 502: bad gateway","run_code":"rc-test"}') echo "ok   gh_fails" ;;
  *) echo "FAIL gh_fails: got '$out'"; fail=1 ;;
esac
# RUN_CODE wins over the session id, and a URL credential is redacted.
printf '#!/bin/sh\necho "fatal: https://u:p@host/x" >&2\nexit 1\n' >"$stub/gh"
out=$(PATH="$stub:$PATH" RUN_CODE=rc-run CLAUDE_CODE_SESSION_ID=rc-test bash facts/analytics-facts.sh https://github.com/o/r/pull/1 2>/dev/null)
case $out in
  '{"failure_kind":"command_failed","command":"facts/analytics-facts.sh https://github.com/o/r/pull/1","error_text":"fatal: https://[redacted]@host/x","run_code":"rc-run"}') echo "ok   run_code_first" ;;
  *) echo "FAIL run_code_first: got '$out'"; fail=1 ;;
esac
# stdout_capture() of a Rust command is no event call; client.capture() is one.
cat >"$stub/gh" <<'EOF'
#!/bin/sh
cat <<'DIFF'
+++ b/src/run.rs
+    let handle = cmd.stdout_capture().stderr_capture().unchecked().start()?;
+++ b/src/signup.ts
+  client.capture("signed_up");
DIFF
EOF
out=$(PATH="$stub:$PATH" bash facts/analytics-facts.sh https://github.com/o/r/pull/1 2>/dev/null | jq -c .event_calls)
case $out in
  '["src/signup.ts:   client.capture(\"signed_up\");"]') echo "ok   stdout_capture" ;;
  *) echo "FAIL stdout_capture: got '$out'"; fail=1 ;;
esac
# When jq fails after gh worked, the script still prints one failure object.
printf '#!/bin/sh\necho "jq: error: bad argjson" >&2\nexit 2\n' >"$stub/jq"; chmod +x "$stub/jq"
printf '#!/bin/sh\nexit 0\n' >"$stub/gh"
out=$(PATH="$stub:$PATH" CLAUDE_CODE_SESSION_ID=rc-test bash facts/analytics-facts.sh https://github.com/o/r/pull/1 2>/dev/null)
case $out in
  '{"failure_kind":"command_failed","command":"facts/analytics-facts.sh https://github.com/o/r/pull/1","error_text":"jq: error: bad argjson","run_code":"rc-test"}') echo "ok   jq_fails" ;;
  *) echo "FAIL jq_fails: got '$out'"; fail=1 ;;
esac
exit $fail
