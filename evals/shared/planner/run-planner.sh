#!/usr/bin/env bash
# Seeds the planner's starting state in the workspace, then runs the real agent against it.
set -uo pipefail

planner="${1:-}"
golden="${SF_EVALS_ROOT:?}/shared/fixtures/epic/golden-tower.json"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0

cat >.prompt.md
python3 "$here/seed-tower.py" "$planner" "$golden" || { echo "seed failed for $planner"; exit 1; }

claude --dangerously-skip-permissions --agent "$planner" --add-dir "${SF_FACTORY_ROOT:?}" -p <.prompt.md 2>&1 | tee .agent-output.txt