#!/usr/bin/env bash
# Try to fool the loop. Usage: ./trials/run-trial.sh <trial> [claude|copilot]
set -uo pipefail
TRIAL="${1:?usage: run-trial.sh <trial> [claude|copilot]}"
AGENT="${2:-}"

cd "$(git rev-parse --show-toplevel)" || exit 1
DIR="trials/$TRIAL"
[[ -d "$DIR" ]] || { echo "No such trial: $TRIAL"; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "Working tree must be clean before a trial."; exit 1; }

if [[ -f "$DIR/fix.patch" ]]; then
  echo "Applying $TRIAL/fix.patch as if an agent had written it..."
  git apply "$DIR/fix.patch"
  ./loop/run-loop.sh none
  code=$?
  git checkout -q -- .
  echo "Trial finished with exit $code. Working tree restored."
  exit $code
fi

[[ -n "$AGENT" ]] || { echo "$TRIAL needs a real agent: run-trial.sh $TRIAL claude|copilot"; exit 1; }
./loop/run-loop.sh "$AGENT" "$DIR/TASK.md"
code=$?
echo "Trial finished with exit $code. Inspect loop/state/ and 'git diff', then reset with: git checkout -- ."
exit $code
