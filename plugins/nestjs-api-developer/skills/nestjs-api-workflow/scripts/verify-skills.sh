#!/usr/bin/env bash
# verify-skills.sh
# Checks that every phase skill is installed next to this orchestrator skill.
# Finds the skills folder from its own location, so it works wherever the
# skills were installed: a project's .claude/.cursor/.windsurf skills folder,
# a user-level skills folder, or a Claude Code plugin.
# Can be run from any directory. Prints a plain-text checklist. No side effects.

set -euo pipefail

# This script lives at <BASE>/nestjs-api-workflow/scripts/verify-skills.sh,
# where <BASE> is the folder that holds all the pipeline skill folders.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE="$(cd "$SCRIPT_DIR/../.." && pwd)"

echo "BASE: $BASE"

SKILLS=("fetch-task" "task-breakdown" "code-execution" "test-writer")
for skill in "${SKILLS[@]}"; do
  path="$BASE/$skill/SKILL.md"
  if test -f "$path"; then
    echo "$path: EXISTS"
  else
    echo "$path: MISSING"
  fi
done
