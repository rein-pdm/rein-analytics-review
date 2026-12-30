#!/bin/sh
# Walk main with fixed facts and check where each walk ends.
cd "$(dirname "$0")" || exit 1
fail=0

out_of() {
  rein step --root . --json --input pr=PR --answer "main.facts={$1}" | python3 -c \
    'import json,sys; print(" ".join(json.load(sys.stdin).get("instruction", "").split()))'
}
# has <name> <text the output must hold> <facts>
has() {
  out=$(out_of "$3")
  case $out in
    *"$2"*) echo "ok   $1" ;;
    *) echo "FAIL $1: want '$2' in: $out"; fail=1 ;;
  esac
}
# lacks <name> <text the output must not hold> <facts>
lacks() {
  out=$(out_of "$3")
  case $out in
    "") echo "FAIL $1: empty output"; fail=1 ;;
    *"$2"*) echo "FAIL $1: found '$2' in: $out"; fail=1 ;;
    *) echo "ok   $1" ;;
  esac
}

# facts <name=value...>: a clean new main flow, with the named fields changed.
facts() {
  python3 -c '
import json, sys
f = dict(deployed=True, gap_from_pr=False, user_flow=True, has_sdk=True,
         main_flow=True, start_sent=True, success_sent=True, can_fail=False,
         failure_sent=True, naming_matches=True, identified=True, pii=False,
         secrets=False, queued=True, details="D", failure_kind="none",
         command="-", error_text="-", run_code="-")
for a in sys.argv[1:]:
    k, v = a.split("=", 1)
    f[k] = {"true": True, "false": False}.get(v, v)
print(json.dumps(f)[1:-1])' "$@"
}

has "no user flow is -" 'Set found to "-"' "$(facts user_flow=false)"
has "a gap older than the PR is -" 'Set found to "-"' "$(facts has_sdk=false)"
has "no SDK from this PR is a bug" 'with no product analytics, which is a bug' \
  "$(facts has_sdk=false gap_from_pr=true)"
lacks "a gap from this PR files no issue" 'issue-creation' \
  "$(facts has_sdk=false gap_from_pr=true)"
lacks "a gap older than the PR files no issue" 'issue-creation' "$(facts has_sdk=false)"
has "no SDK and nothing deployed is -" 'Set found to "-"' \
  "$(facts has_sdk=false deployed=false)"
has "missing start on a main flow is Major" 'for secrets with "Major: analytics:"' \
  "$(facts start_sent=false)"
has "missing start on a minor flow is Minor" 'each starting "Minor: analytics: "' \
  "$(facts start_sent=false main_flow=false)"
has "secrets on a main flow are Major" 'for secrets with "Major: analytics:"' \
  "$(facts secrets=true)"
has "personal data alone is Minor" 'each starting "Minor: analytics: "' "$(facts pii=true)"
has "clean details give -" 'or "-" when the details are "-"' "$(facts details=-)"
# A failed read gives the not-checked line on the path of every branch.
lost='failure_kind=command_failed command=C error_text=E run_code=R'
line='Minor: analytics: not checked: we could not read PR. Command: C. Error: E. Run code: R. Fix: run the review again.'
has "failed read, no SDK from this PR" "$line" "$(facts $lost has_sdk=false gap_from_pr=true)"
has "failed read, no user flow" "$line" "$(facts $lost user_flow=false)"
has "failed read, Major path" "$line" "$(facts $lost secrets=true)"
has "failed read, Minor path" "$line" "$(facts $lost)"
lacks "failed read never reads as passed" 'Set found to "-"' "$(facts $lost user_flow=false)"
exit $fail
