# skills

Reusable skills for AI coding agents (Claude Code, Cursor, Windsurf). Each skill is a folder with a `SKILL.md` that the agent loads when the task matches its description. The repo is also a Claude Code plugin marketplace: each folder in `plugins/` is one plugin.

## Skills

| Skill | What it does |
| ----- | ------------ |
| [`nestjs-api-developer`](plugins/nestjs-api-developer/README.md) | A 4-phase pipeline that takes a ClickUp task to working NestJS code and passing E2E tests: fetch task → plan → write code → write and run tests, with human approval gates between phases. |
| [`shut-up`](plugins/shut-up/README.md) | Silent mode: start a prompt with `/shut-up` and the agent does the work, then replies with only `done`. It still reports errors and asks when the task is unclear. |

## Using a skill

**Claude Code:** add this repo as a plugin marketplace, then install the plugins you want:

```
/plugin marketplace add BParvatkar/skills
/plugin install shut-up@bparvatkar
/plugin install nestjs-api-developer@bparvatkar
```

**Cursor, Windsurf, or anywhere else:** copy the folders from the plugin's `skills/` folder into your agent's skills directory (`.claude/skills/`, `.cursor/skills/`, or `.windsurf/skills/`).

Each plugin's README has the exact steps and any requirements, such as MCP servers.

## Repo layout

```
.claude-plugin/marketplace.json     lists every plugin in the repo
plugins/<plugin>/
├── .claude-plugin/plugin.json      the plugin's name, description and version
├── skills/<skill>/SKILL.md         the skills the plugin installs
├── README.md
└── evals/ …                        optional, for developing the skill (Claude never loads it)
```

To add a plugin: create its folder under `plugins/`, add its `plugin.json`, list it in `marketplace.json`, then check the manifests with `claude plugin validate .` (the marketplace) and `claude plugin validate plugins/<plugin>` (the plugin).
