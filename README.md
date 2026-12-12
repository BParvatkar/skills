# agent-skills

Reusable skills for AI coding agents (Claude Code, Cursor, Windsurf). Each skill is a folder with a `SKILL.md` that the agent loads when the task matches its description.

## Skills

| Skill | What it does |
| ----- | ------------ |
| [`nestjs-api-developer`](skills/nestjs-api-developer/README.md) | A 4-phase pipeline that takes a ClickUp task to working NestJS code and passing E2E tests: fetch task → plan → write code → write and run tests, with human approval gates between phases. |

## Using a skill

Copy the skill's folders into your agent's skills directory (`.claude/skills/`, `.cursor/skills/`, or `.windsurf/skills/`). Each skill's README has the exact steps and any requirements, such as MCP servers.
