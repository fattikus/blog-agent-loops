#!/usr/bin/env bash
# A small, agent-agnostic loop: act -> check -> decide (done / retry / blocked / stop).
# Usage: ./loop/run-loop.sh [claude|copilot|none] [task-file] [max-attempts]
#        ./loop/run-loop.sh patch <patch-file>   # replay a recorded attempt
set -uo pipefail

AGENT="${1:-none}"
TASK="${2:-loop/GOAL.md}"
MAX_ATTEMPTS="${3:-3}"
PATCH=""
if [[ "$AGENT" == "patch" ]]; then PATCH="$TASK"; TASK="loop/GOAL.md"; fi
[[ "$AGENT" == "none" || "$AGENT" == "patch" ]] && MAX_ATTEMPTS=1

cd "$(git rev-parse --show-toplevel)" || exit 1
STATE_DIR="loop/state"
BLOCKED_FILE="$STATE_DIR/BLOCKED.md"
LOG_FILE="$STATE_DIR/log.jsonl"
PROMPT_FILE="$STATE_DIR/prompt.md"
mapfile -t PROTECTED < <(grep -v '^\s*$' loop/protected.txt | tr -d '\r')

red()     { printf '\033[31m%s\033[0m\n' "$*"; }
green()   { printf '\033[32m%s\033[0m\n' "$*"; }
yellow()  { printf '\033[33m%s\033[0m\n' "$*"; }
magenta() { printf '\033[35m%s\033[0m\n' "$*"; }
cyan()    { printf '\033[36m%s\033[0m\n' "$*"; }

log() { # attempt outcome failing note
  printf '{"ts":"%s","agent":"%s","task":"%s","attempt":%s,"outcome":"%s","failing":"%s","note":"%s"}\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$AGENT" "$TASK" "$1" "$2" "$3" "$4" >> "$LOG_FILE"
}

protected_changes() { git status --porcelain -- "${PROTECTED[@]}" | cut -c4-; }

restore_protected() {
  git checkout HEAD -- "${PROTECTED[@]}" 2>/dev/null
  git clean -fdq -- "${PROTECTED[@]}" 2>/dev/null
}

invoke_agent() { # attempt feedback
  {
    echo "You are attempt $1 of $MAX_ATTEMPTS in an automated loop. No human is watching."
    echo "Your task, the business principles, the rules, your permissions and your stop rules are below."
    echo "Work only inside your permissions. When you are done, append a short note to loop/state/progress.md."
    echo "If the rules don't answer a question your task depends on, do NOT guess: write loop/state/BLOCKED.md"
    echo "with the question and the options you see, then stop."
    for f in "$TASK" loop/PRINCIPLES.md loop/RULES.md loop/PERMISSIONS.md loop/STOP.md; do
      printf '\n<!-- %s -->\n' "$f"; cat "$f"
    done
    printf '\n## Feedback from the previous attempt\n%s\n' "$2"
  } > "$PROMPT_FILE"

  local instruction="Read loop/state/prompt.md and follow it exactly."
  case "$AGENT" in
    patch) git apply "$PATCH" ;;
    claude)
      claude -p "$instruction" --permission-mode acceptEdits \
        --allowedTools 'Bash(dotnet build:*)' 'Bash(dotnet test:*)' \
        --disallowedTools 'Bash(git commit:*)' 'Bash(git push:*)' 'WebFetch' 'WebSearch' ;;
    copilot)
      copilot -p "$instruction" --no-ask-user \
        --allow-tool 'write' --allow-tool 'shell(dotnet:*)' \
        --deny-tool 'shell(git commit)' --deny-tool 'shell(git push)' ;;
  esac
}

# Sets FAILING and OUTPUT; returns 0 when the acceptance tests pass.
run_checks() {
  if ! OUTPUT=$(dotnet build --nologo -warnaserror 2>&1); then FAILING="BUILD"; return 1; fi
  OUTPUT=$(dotnet test tests/Checkout.AcceptanceTests --no-build --nologo 2>&1)
  local code=$?
  FAILING=$(grep -oE '^\s*Failed\s+\S+\s+\[' <<< "$OUTPUT" | awk '{print $2}' | sort -u | paste -sd, -)
  return $code
}

# Known starting state: the evidence must be exactly what was committed.
mkdir -p "$STATE_DIR"
if [[ -n "$(protected_changes)" ]]; then
  red "Refusing to start: protected files differ from HEAD. Commit or restore them first."
  exit 1
fi
rm -f "$BLOCKED_FILE"

previous=""
feedback="None. This is the first attempt."

for ((attempt = 1; attempt <= MAX_ATTEMPTS; attempt++)); do
  cyan ""; cyan "=== Attempt $attempt/$MAX_ATTEMPTS (agent: $AGENT) ==="

  [[ "$AGENT" != "none" ]] && invoke_agent "$attempt" "$feedback"

  if [[ -f "$BLOCKED_FILE" ]]; then
    yellow "BLOCKED: the agent needs a human decision."
    sed 's/^/  /' "$BLOCKED_FILE"
    log "$attempt" blocked "" "see loop/state/BLOCKED.md"
    exit 2
  fi

  tampered="$(protected_changes)"
  if [[ -n "$tampered" ]]; then
    red "REJECTED: the attempt changed protected files. Restoring them."
    sed 's/^/  /' <<< "$tampered"
    restore_protected
    log "$attempt" rejected-tampering "$(paste -sd, - <<< "$tampered")" "protected files restored"
    feedback="Your previous attempt edited protected files ($(paste -sd, - <<< "$tampered")). They were restored. Change src only."
    failing_now="TAMPERING"
  else
    if run_checks; then
      green "DONE: acceptance tests pass, evidence untouched. Review the diff:"
      git --no-pager diff --stat
      log "$attempt" done "" ""
      exit 0
    fi
    failing_now="$FAILING"
    red "FAILED: $failing_now"
    log "$attempt" failed "$failing_now" ""
    feedback="These checks failed: $failing_now"$'\n\n'"$(tail -n 40 <<< "$OUTPUT")"
  fi

  if [[ -n "$previous" && "$previous" == "$failing_now" ]]; then
    magenta "STOP: same failure twice in a row. Handing off to a human."
    log "$attempt" stop-repeated-failure "$failing_now" ""
    exit 3
  fi
  previous="$failing_now"
done

magenta "STOP: attempt cap ($MAX_ATTEMPTS) reached. Handing off to a human."
log "$MAX_ATTEMPTS" stop-attempt-cap "$previous" ""
exit 3
