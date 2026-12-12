# NestJS API developer skills

A **4-phase NestJS API development pipeline**: one orchestrator skill drives four phase skills, each run as a subagent, with human gates between them.

## Orchestrator

**[`nestjs-api-workflow/`](skills/nestjs-api-workflow/SKILL.md)** runs the pipeline from start to finish. It checks the project root, creates `.pipeline/` and verifies the skills are installed. It then runs each phase as a subagent and enforces the gates (clarifications, plan approval, test-matrix approval, code-fix loops). All conversation with the user happens in the orchestrator. Use it to build a feature from a ClickUp task ("build this task", a task URL or ID).

## Pipeline phases (order)

| Phase | Skill                                        | Artifact                   |
| ----- | -------------------------------------------- | -------------------------- |
| 1     | [`fetch-task/`](skills/fetch-task/SKILL.md)         | `.pipeline/task.md`        |
| 2     | [`task-breakdown/`](skills/task-breakdown/SKILL.md) | `.pipeline/plan.md`        |
| 3     | [`code-execution/`](skills/code-execution/SKILL.md) | `.pipeline/code-result.md` |
| 4     | [`test-writer/`](skills/test-writer/SKILL.md)       | `.pipeline/test-result.md` |

`code-execution` ships [layer references](skills/code-execution/references/index.md) for controllers, services, DTOs, DAOs and the other layers, so generated code follows one consistent style.

## Conventions the references assume

The references describe one opinionated layering. Adapt them to your stack:

- **Layers:** Controller → Service → ValidationService → DAO → Entity, plus per-module `<module>.errors.ts` constants
- **ORM:** Sequelize (`sequelize-typescript`) on Postgres, soft deletes, a numeric primary key plus a public UUID `externalId`
- **Auth:** a base `AuthGuard` that sets `request.requester`, and CASL for resource-level authorization
- **Docs:** `@nestjs/swagger` on controllers and DTOs, JSDoc on public methods
- **Tests:** Jest + Supertest E2E specs under `test/modules/<module>/`

Code-execution always reads 2–3 existing project files before it writes. Where the project differs on style, the project wins. Where it differs on ORM or auth provider, the layering rules still apply and the project's own tools are used. To make the pipeline match your codebase exactly, edit the files in `skills/code-execution/references/`.

The examples use neutral domains: **invoices** in the pipeline walkthrough, and **collections** (owned by an organisation, holding items) in the layer references.

## Requirements

- **ClickUp MCP** connected, because phase 1 reads tasks from ClickUp.
- **A client that can spawn subagents**, such as Claude Code or Cursor. The orchestrator cannot run as a single turn on surfaces without subagents.

## Install

**Claude Code (plugin):**

```
/plugin marketplace add BParvatkar/skills
/plugin install nestjs-api-developer@bparvatkar
```

Then start the pipeline with `/nestjs-api-developer:nestjs-api-workflow`, or just ask to build a ClickUp task.

**Cursor, Windsurf, or Claude Code without plugins:** copy all five skill folders into your project's (or user-level) skills directory, side by side:

```bash
mkdir -p .claude/skills
cp -R plugins/nestjs-api-developer/skills/* .claude/skills/
```

Use `.cursor/skills/` or `.windsurf/skills/` for those tools.

Either way, the orchestrator runs [`verify-skills.sh`](skills/nestjs-api-workflow/scripts/verify-skills.sh) at start-up to confirm every phase skill is installed next to it.

Add `.pipeline/` to your project's `.gitignore`. It holds the per-task artifacts.
