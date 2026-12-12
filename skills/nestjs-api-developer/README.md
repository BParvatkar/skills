# NestJS API developer skills

A **4-phase NestJS API development pipeline**: one orchestrator skill drives four phase skills, each run as a subagent, with human gates between them.

## Orchestrator

**[`nestjs-api-workflow/`](nestjs-api-workflow/SKILL.md)** runs the pipeline from start to finish. It checks the project root, creates `.pipeline/` and verifies the skills are installed. It then runs each phase as a subagent and enforces the gates (clarifications, plan approval, test-matrix approval, code-fix loops). All conversation with the user happens in the orchestrator. Use it to build a feature from a ClickUp task ("build this task", a task URL or ID).

## Pipeline phases (order)

| Phase | Skill                                        | Artifact                   |
| ----- | -------------------------------------------- | -------------------------- |
| 1     | [`fetch-task/`](fetch-task/SKILL.md)         | `.pipeline/task.md`        |
| 2     | [`task-breakdown/`](task-breakdown/SKILL.md) | `.pipeline/plan.md`        |
| 3     | [`code-execution/`](code-execution/SKILL.md) | `.pipeline/code-result.md` |
| 4     | [`test-writer/`](test-writer/SKILL.md)       | `.pipeline/test-result.md` |

`code-execution` ships [layer references](code-execution/references/index.md) for controllers, services, DTOs, DAOs and the other layers, so generated code follows one consistent style.

## Conventions the references assume

The references describe one opinionated layering. Adapt them to your stack:

- **Layers:** Controller → Service → ValidationService → DAO → Entity, plus per-module `<module>.errors.ts` constants
- **ORM:** Sequelize (`sequelize-typescript`) on Postgres, soft deletes, a numeric primary key plus a public UUID `externalId`
- **Auth:** a base `AuthGuard` that sets `request.requester`, and CASL for resource-level authorization
- **Docs:** `@nestjs/swagger` on controllers and DTOs, JSDoc on public methods
- **Tests:** Jest + Supertest E2E specs under `test/modules/<module>/`

Code-execution always reads 2–3 existing project files before it writes. Where the project differs on style, the project wins. Where it differs on ORM or auth provider, the layering rules still apply and the project's own tools are used. To make the pipeline match your codebase exactly, edit the files in `code-execution/references/`.

The examples use neutral domains: **invoices** in the pipeline walkthrough, and **collections** (owned by an organisation, holding items) in the layer references.

## Requirements

- **ClickUp MCP** connected, because phase 1 reads tasks from ClickUp.
- **A client that can spawn subagents**, such as Claude Code or Cursor. The orchestrator cannot run as a single turn on surfaces without subagents.

## Install

Copy all five skill folders into your project's (or user-level) skills directory, side by side:

```bash
mkdir -p .claude/skills
cp -R skills/nestjs-api-developer/{nestjs-api-workflow,fetch-task,task-breakdown,code-execution,test-writer} .claude/skills/
```

Use `.cursor/skills/` or `.windsurf/skills/` for those tools. The orchestrator runs [`verify-skills.sh`](nestjs-api-workflow/scripts/verify-skills.sh) at start-up to confirm every phase skill is on disk.

Add `.pipeline/` to your project's `.gitignore`. It holds the per-task artifacts.
