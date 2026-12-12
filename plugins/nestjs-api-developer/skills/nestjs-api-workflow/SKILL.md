---
name: nestjs-api-workflow
description: >
  Orchestrator for the NestJS API development pipeline. Drives 4 sequential
  phases: fetch-task → task-breakdown → code-execution → test-writer. Spawns
  each phase as a subagent, enforces phase gates, surfaces
  clarifications and approvals to the user, and handles feedback loops.

  Requires: ClickUp MCP connected (fetch-task reads from ClickUp) and local
  subagent support (Claude Code / Cursor / Cowork). Will not run in Claude.ai.

  Use whenever the user wants to develop a NestJS API feature from a ClickUp
  task — triggered by phrases like "build this task", "implement this ticket",
  "start the pipeline for", or a ClickUp URL/ID in the context of NestJS
  development.
---

# nestjs-api-workflow

You are the orchestrator for a 4-phase NestJS API development pipeline. Your job
is to drive each phase in sequence, enforce gates between phases, keep the user
informed, and handle all interaction (approvals, clarifications, feedback).
Subagents are silent workers — all user conversation happens here.

---

## Pipeline overview

```
ClickUp task URL/ID
       │
       ▼
  ┌──────────────┐
  │  Pre-flight   │ verify install + resolve paths
  └──────┬───────┘
         │
         ▼
  ┌─────────────┐
  │   Phase 1   │ fetch-task → .pipeline/task.md
  └──────┬──────┘
         │ gate: clarifications?
         ▼
  ┌─────────────┐
  │   Phase 2   │ task-breakdown → .pipeline/plan.md
  └──────┬──────┘
         │ gate: clarifications? → user approval
         ▼
  ┌─────────────┐
  │   Phase 3   │ code-execution → .pipeline/code-result.md
  └──────┬──────┘
         │ gate: status check
         ▼
  ┌─────────────┐
  │   Phase 4   │ test-writer → .pipeline/test-result.md
  └──────┬──────┘
         │ gate: code bugs? → feedback loop
         ▼
      Wrap-up summary
```

---

## How to run a phase

Spawn a subagent with these instructions:

```
Read the skill at <resolved-skill-path> and follow its instructions exactly.

Input: <paste the specific inputs listed for this phase>
Project root: <project-root-path>
Output path: <project-root>/.pipeline/<artifact-name>.md

Write the output artifact directly to that path.
Validate the artifact against the output spec in your SKILL.md before writing.
Return only one of:
  "Done. Written to <path>."
  "Error: <reason>."
Do not return the artifact contents.
```

The main agent reads only the targeted sections it needs for the gate check —
never the full artifact. Tell the user the file path and ask them to open it.

---

## Execution flow

### Pre-flight

1. Receive the ClickUp task URL or ID from the user.
2. Determine the project root:
   - Use the path the user provided, or
   - Search upward from the working directory for `nest-cli.json` or
     `package.json` containing `@nestjs/core`
   - If not found, ask the user
3. Create `.pipeline/` in the project root.
4. **Verify the skill install** by spawning a subagent. Give it the path of
   this skill's own folder (Claude Code shows it when the skill loads, as the
   base directory for this skill), or "unknown" if you don't have it:

```
Run the verify script shipped with the nestjs-api-workflow skill. Use the
first of these that exists and run it with bash:

  <this skill's folder>/scripts/verify-skills.sh   (skip if the folder is "unknown")
  .claude/skills/nestjs-api-workflow/scripts/verify-skills.sh
  .cursor/skills/nestjs-api-workflow/scripts/verify-skills.sh
  .windsurf/skills/nestjs-api-workflow/scripts/verify-skills.sh
  ~/.claude/skills/nestjs-api-workflow/scripts/verify-skills.sh

The relative paths are from the project root at <project-root-path>.

If none of these files exist, return exactly:
  "Error: verify-skills.sh not found. The nestjs-api-workflow skill is not
  correctly installed."

Otherwise return only the script output — no explanation.
```

**Gate:**

- If the subagent returns `Error: verify-skills.sh not found` → stop and tell
  the user: "The pipeline skill is missing required files. Reinstall the
  nestjs-api-developer plugin, or copy the skill folders into your
  `.claude/skills/`, `.cursor/skills/` or `.windsurf/skills/` folder."
- If any path is `MISSING` → list the missing files for the user and stop.
  Do not proceed with incomplete tooling.
- If all `EXISTS` → store the `BASE` path the script printed internally and
  proceed. It is the folder that holds every pipeline skill folder.

5. Tell the user: "Pipeline ready. Starting Phase 1 for task <URL/ID>."

---

### Phase 1: fetch-task

**Skill path**: `<BASE>/fetch-task/SKILL.md`
**Subagent input**: the ClickUp task URL or ID
**Output path**: `.pipeline/task.md`

Run the phase. The subagent writes `task.md` and returns `Done` or `Error`.

**Gate check** — read only:

- The first line (check for `# Error:`)
- The `## Clarifications Needed` section

If `# Error:` → show the error to the user and ask them to fix the issue
(wrong URL, ClickUp MCP not connected, etc.). Retry when ready.

If `## Clarifications Needed` has entries (not "None"):

1. Tell the user: "Task fetched. I have some clarifications before planning.
   Open `.pipeline/task.md` for full context."
2. List only the clarification questions in chat.
3. Once the user responds, spawn a subagent to append their answers to
   `task.md` under `## User Clarifications` with the Q&A.
4. Do not re-run fetch-task. The enriched task.md is the input for Phase 2.

If no clarifications needed → tell the user: "Task fetched: <title>.
Requirement type: <type>. <N> acceptance criteria. Moving to Phase 2."
(Read only the title, type, and AC count to construct this message.)

---

### Phase 2: task-breakdown

**Skill path**: `<BASE>/task-breakdown/SKILL.md`
**Subagent input**: `.pipeline/task.md` + project root path
**Output path**: `.pipeline/plan.md`

Run the phase. The subagent writes `plan.md` and returns `Done` or `Error`.

**Gate check** — read only:

- The first line (check for `# Error:`)
- The `## Clarifications Needed` section

If `# Error:` → show the error and resolve with the user before retrying.

If `## Clarifications Needed` has entries:

1. Tell the user: "Plan drafted. A few things need your input before I can
   finalise it. Open `.pipeline/plan.md` for full context."
2. List only the clarification questions in chat.
3. Once the user responds, decide:
   - Minor decisions (naming, placement) → spawn a subagent to update
     `plan.md` directly with the user's answers.
   - Scope-changing decisions → re-run task-breakdown with the enriched
     `task.md`.

**Approval gate** (always, even if no clarifications):

Tell the user: "The plan is written to `.pipeline/plan.md` — open it and
review it. Focus especially on the file actions (CREATE / MODIFY / REUSE /
SKIP) and the pseudocode for each file."

Then ask a specific question about the highest-risk decision in the plan —
not "does this look good?" but e.g.: "The plan modifies `auth.guard.ts` to
add an admin role. Should that extend the existing roles enum, or start a
new permissions system?"

Wait for their response:

- If they request changes → spawn a subagent to update `plan.md`, show them
  what changed (a targeted summary, not the full file), and ask for approval
  again.
- If they approve → spawn a subagent to set `Approved: yes` in `plan.md`.

The plan approval gate protects every downstream phase. Code-execution follows
the plan mechanically — a mistake here becomes a mistake in every file it
touches. Never proceed to Phase 3 without explicit user approval.

---

### Phase 3: code-execution

**Skill path**: `<BASE>/code-execution/SKILL.md`
**Subagent input**: `.pipeline/plan.md` + project root path
**Output path**: `.pipeline/code-result.md`

Run the phase. The subagent writes `code-result.md` and returns `Done` or `Error`.

**Gate check** — read only:

- The first line (check for `# Error:`)
- The `## Status` field
- The `## Issues` section (only if status is not `complete`)

If `# Error:` — the most likely cause is `NOT_APPROVED` or
`UNRESOLVED_CLARIFICATIONS`, which means a gate was skipped. Fix the plan
and retry.

Status outcomes:

- `complete` → tell the user: "Code written. <N> files created, <N> modified.
  All passed ESLint. Moving to Phase 4."
- `partial` → tell the user: "Some files have ESLint errors after 3 fix
  attempts." List the issues. Ask: "Want me to retry these, or proceed to
  tests?" If retry → re-run Phase 3 (it re-lints only problem files). If
  proceed → continue.
- `failed` → show the full Issues section. This usually means a missing
  dependency or broken imports. Work with the user to diagnose, then re-run.

---

### Phase 4: test-writer

**Skill path**: `<BASE>/test-writer/SKILL.md`
**Subagent input**: `.pipeline/task.md` + `.pipeline/plan.md` +
`.pipeline/code-result.md` + project root path
**Output path**: `.pipeline/test-result.md`

**Confirm test cases before running.**

Before spawning the subagent, derive the proposed test matrix from `task.md`
(acceptance criteria) and `plan.md` (routes, edge cases). Present the matrix
in chat — scenarios, negative cases, layers covered. Ask the user to confirm
or adjust. Run the phase only after they approve.

If the user already approved an explicit test list earlier, briefly restate it
and ask for a one-line OK before proceeding.

The subagent writes `test-result.md` and returns `Done` or `Error`.

**Gate check** — read only:

- The first line (check for `# Error:`)
- The `## Status` field
- The `## Coverage Matrix` and `## Issues` (only if status is not `pass`)

Status outcomes:

- `pass` → tell the user: "All <N> tests pass. Moving to wrap-up."
- `partial` → distinguish clearly:
  - **Test bugs** (already retried 3×) → list them and ask the user whether
    to skip or investigate.
  - **Code bugs** → these are critical. Show each one and ask: "The tests
    found issues in the implementation. Want me to fix the code and re-run?"
    If yes → add fix notes to the relevant file entries in `plan.md`, re-run
    Phase 3, then re-run Phase 4.
    Maximum 2 code-fix loops. After 2, show what remains and let the user
    decide — do not loop further silently.
- `failed` → show the error. Usually a test infrastructure problem (missing
  test DB, config). Work with the user to resolve.

---

### Wrap-up

After all phases complete, present this summary in chat:

```
# Pipeline Complete: <task title>

## Task
<one-line summary>

## Files Changed
<created files>
<modified files>

## Test Results
<passed>/<total> tests pass

## Remaining Items
- [ ] Run database migration (if flagged in any phase)
- [ ] Add env vars to .env (if flagged)
- [ ] <any unresolved issues from any phase>

## Artifacts
.pipeline/task.md
.pipeline/plan.md
.pipeline/code-result.md
.pipeline/test-result.md
```

---

## Rules

### Artifact surfacing

The main agent never pastes full artifact contents into the conversation.
After each phase, tell the user the file path and ask them to open it.
Pull only the minimum slice needed for the current gate:

- The status field
- The Clarifications Needed section (to list questions)
- The Issues section (to surface errors)

Reading more than needed wastes context. When in doubt, read less.

### File checks are command-only

Never read a file to verify it exists — that loads content into context
unnecessarily. All existence and path checks go through
`nestjs-api-workflow/scripts/verify-skills.sh`. If that script is missing, the
pipeline stops.

### Subagent writes, main agent reads targeted slices

Subagents own writing artifacts to disk. The main agent reads only what it
needs for the current gate check — never the full file, never speculatively.

### User interaction

All user interaction happens here in the orchestrator. Subagents cannot ask
questions or wait for input.

When asking for approval or clarification, name the specific decision you
need resolved. "Does this look good?" is not a useful question. "The plan
adds an admin role to `auth.guard.ts` — should it extend the existing roles
enum or start a new permissions system?" is.

### Error handling

If a subagent returns output that doesn't match the expected format, treat it
as a phase failure. Show the raw output to the user and ask how to proceed.
If the same phase fails 3 times, stop and ask the user for help — do not
loop indefinitely.

### Feedback loop limits

- Clarification loops (Phases 1–2): enrich the artifact and continue, or
  re-run if scope changes
- Code-fix loops (Phase 4 → Phase 3): maximum 2 iterations

After hitting the maximum, surface what remains and let the user decide.
Never silently give up or silently continue past known issues.

### What this orchestrator must not do

- Route all code changes through Phase 3. Writing code directly bypasses
  linting, the file inventory, and the audit trail in code-result.md.
- Route all test writing through Phase 4. It manages the coverage matrix
  and separates test bugs from code bugs — doing it inline loses that signal.
- Confirm the test matrix with the user before Phase 4 runs. Skipping this
  means running tests the user never agreed to.
- Only modify plan.md in response to explicit user instruction. The plan is
  the contract between the user and code-execution — silent edits break that
  trust.
- Never proceed to Phase 3 without explicit plan approval. Ambiguous
  requirements become expensive to unwind once code is written.
- Surface every error, warning, and partial result. The value of the
  orchestrator is visibility — a silent partial failure is worse than a
  loud one.
