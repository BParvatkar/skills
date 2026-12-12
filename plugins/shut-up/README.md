# shut-up

A skill that stops the agent narrating. Start a prompt with `/shut-up` and the agent does the work, then replies with only `done`. No plan, no progress commentary, no recap.

## Usage

```
/shut-up <your task>
```

The agent still speaks up when it matters:

- Something went **wrong**: it explains what failed instead of saying `done`.
- It needs **clarification** before it can start: it asks rather than guesses.
- It created a **file you need to know about**: it gives the path, then says `done`.

## Install

**Claude Code (plugin):**

```
/plugin marketplace add BParvatkar/skills
/plugin install shut-up@bparvatkar
```

Installed as a plugin, the command is `/shut-up:shut-up <your task>`.

**Cursor, Windsurf, or Claude Code without plugins:** copy the skill folder into your project's (or user-level) skills directory:

```bash
mkdir -p .claude/skills
cp -R plugins/shut-up/skills/shut-up .claude/skills/
```

Use `.cursor/skills/` or `.windsurf/skills/` for those tools. No dependencies.

## Evals

The [`evals/`](evals/) folder checks the skill behaves: it runs test prompts through the `claude` CLI and checks the output against regex rules. It's for working on the skill only. Claude never loads it, even though a plugin install copies it.

Requires Python `>=3.14` and [uv](https://docs.astral.sh/uv/). Run the commands from this folder (`plugins/shut-up/`).

| Path | Role |
| ---- | ---- |
| `evals/cases.json` | Test prompts and regex expectations (`must_match` / `must_not_match`) |
| `evals/snapshots/results.json` | Last captured outputs with metadata (model, Claude version, skill hash) |
| `evals/score.py` | Scores the snapshot offline, with no LLM calls |
| `evals/run.py` | Runs the cases via the `claude` CLI and writes a fresh snapshot |
| `evals/sandbox/` | Working directory for runs, wiped before each run (git-ignored) |

| Case | What it checks |
| ---- | -------------- |
| `create-file` | Silent HTML creation → only `done` |
| `create-css` | Silent CSS creation → only `done` |
| `multi-step` | 3-file task → ends with `done`, no mid-task narration |
| `error-breakout` | Edit a missing file → explain error, never `done` |
| `read-missing-file` | Read a missing file → explain error, never `done` |
| `run-missing-script` | Run a missing script → explain error, never `done` |
| `clarification-needed` | Fully ambiguous prompt → ask a question, never `done` |
| `vague-debug` | "Fix the bug the QA team reported" (no report) → ask for clarification |
| `vague-update` | "Update the branding to match new guidelines" (no guidelines) → ask for clarification |
| `baseline-control` | No skill active → normal narration present, no `done` |

Score the saved snapshot (exit `0` means every case passed; add `--verbose` to see full output for failures):

```bash
uv run python evals/score.py
```

Run every case again and write a fresh snapshot (needs the `claude` CLI):

```bash
uv run python evals/run.py
```
