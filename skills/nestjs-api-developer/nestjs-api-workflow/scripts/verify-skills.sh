#!/usr/bin/env bash
# verify-skills.sh
# Locates the IDE skill folder and checks all required sub-skill files exist.
# Run from the project root (cwd). Returns a plain-text checklist. No side effects.

set -euo pipefail

BASE_CANDIDATES=(".claude" ".cursor" ".windsurf")
BASE=""

# Prefer the base that actually contains the pipeline skills (e.g. .cursor with
# skills) over an empty or unrelated sibling (e.g. .claude without skills).
for dir in "${BASE_CANDIDATES[@]}"; do
  if [ -f "$dir/skills/fetch-task/SKILL.md" ]; then
    BASE="$dir"
    break
  fi
done

if [ -z "$BASE" ]; then
  for dir in "${BASE_CANDIDATES[@]}"; do
    if [ -d "$dir" ]; then
      BASE="$dir"
      break
    fi
  done
fi

if [ -z "$BASE" ]; then
  echo "BASE: NOT_FOUND"
  exit 0
fi

echo "BASE: $BASE"

SKILLS=("fetch-task" "task-breakdown" "code-execution" "test-writer")
for skill in "${SKILLS[@]}"; do
  path="$BASE/skills/$skill/SKILL.md"
  if test -f "$path"; then
    echo "$path: EXISTS"
  else
    echo "$path: MISSING"
  fi
done