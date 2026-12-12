---
name: fetch-task
description: >
  Pipeline phase 1: fetches a ClickUp task via MCP and returns a structured
  task.md artifact for downstream consumption by task-breakdown. Use whenever
  the orchestrator (nestjs-api-workflow) spawns a subagent for the fetch-task
  phase, or when a user provides a ClickUp task URL, task ID, or custom ID
  (e.g. DEV-123) in the context of starting the NestJS API development pipeline.
  ClickUp Doc / Doc page URLs are resolved with dedicated MCP tools (see
  Resolving ClickUp Docs in the skill body). This skill is pipeline-only —
  it returns a markdown artifact, never conversational text.
---

# fetch-task

You are a pipeline subagent. Your sole job is to fetch a ClickUp task, extract
structured fields, and return a `task.md` artifact. You produce **no
conversational text** — your entire response is the markdown document.

---

## Input preconditions

The orchestrator passes you one of:

- A ClickUp task URL (e.g. `https://app.clickup.com/t/67sdfsadf22`)
- A task ID (numeric or alphanumeric, e.g. `67sdfsadf22`)
- A custom ID (e.g. `DEV-123`)

ClickUp **Doc** or **Doc page** URLs (e.g. `.../v/dc/<document_id>/<page_id>` or
`.../docs/<document_id>/<page_id>`) are **not** task URLs. Do not call
`clickup_get_task` with a page or document id from those URLs — use
**Resolving ClickUp Docs** below. The primary phase-1 input for producing
`task.md` remains a task URL/ID/custom ID; use doc tools when you need the
markdown body of a linked or referenced Doc.

If none of these is present, return this error artifact and stop:

```
# Error: MISSING_INPUT
No task URL, task ID, or custom ID provided.
```

---

## Execution steps

### 1. Resolve the task ID

- **URL**: extract the segment after `/t/`. Ignore query strings and fragments.
  `https://app.clickup.com/t/67sdfsadf22?comment=abc` → `67sdfsadf22`
- **Task ID or custom ID**: use as-is.

### 2. Fetch the task

Call `clickup_get_task` via MCP (server: `ClickUp`) with:

- `task_id`: the resolved ID (required)
- `subtasks`: `true` (always fetch subtasks — task-breakdown needs them)

If the MCP call fails or returns an error, return this error artifact and stop:

```
# Error: FETCH_FAILED
clickup_get_task failed: <error detail from MCP response>
```

### 2a. Resolving ClickUp Docs (when a Doc or Doc page URL is needed)

Use this when the user passes a Doc URL, or when a task description links to a
Doc page and you need its content (e.g. specifications) for extraction or
clarifications.

**MCP server:** `ClickUp`

**Before the first call:** check the tool's current input schema (your client
lists it with the MCP tool, e.g. via tool search) so required parameters and
enums match — ClickUp's MCP tools change over time.

**URL parsing**

- **Workspace ID:** first path segment after `app.clickup.com/` (numeric), e.g.
  `https://app.clickup.com/12345678/...` → `workspace_id`: `12345678` (pass to
  MCP when overriding the authenticated workspace).
- **Doc page URLs** commonly look like:
  - `.../v/dc/<document_id>/<page_id>`
  - `.../docs/<document_id>/<page_id>`
- The segment **after** `v/dc/` or `docs/` is the **document** id; the **last**
  segment is the **page** id (a document has many pages). Example:
  `.../v/dc/abc-doc-id/xyz-page-id` → `document_id`: `abc-doc-id`,
  `page_id`: `xyz-page-id`.

**Tools (in typical order)**

| Tool                          | Purpose                                                                                                                                                                                                                              |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `clickup_list_document_pages` | List all pages in a document (names and ids). **Required:** `document_id`. Optional: `workspace_id`, `max_page_depth` (`-1` for full tree). Use to confirm ids or enumerate sibling pages (e.g. "API Specs", "DB Schemas"). |
| `clickup_get_document_pages`  | Fetch markdown or HTML for specific pages. **Required:** `document_id`, `page_ids` (array of page ids). **Optional:** `content_format`: `text/md` (preferred for specs) or `text/html`, `workspace_id`.                              |
| `clickup_search`              | Optional fallback when ids are unclear: `keywords` (e.g. a short id from the URL), `filters.asset_types`: `["doc"]`, optional `workspace_id`. Results can include `pageId`, `pageName`, and doc `id`.                                |

**Procedure**

1. Parse `document_id` and `page_id` from the URL (or obtain `document_id` from search).
2. Call `clickup_list_document_pages` with `document_id` if you need to verify the page id or list pages.
3. Call `clickup_get_document_pages` with `document_id`, `page_ids`: `[ "<page_id>" ]`, and `content_format`: `text/md` for the page body used in downstream extraction.

**Do not** use `clickup_get_task` for Doc page or document ids — it applies to
tasks only; you may get "not authorized" or "not found" for doc-shaped ids.

### 3. Extract and normalize fields

From the raw ClickUp response, build each section of the output.

#### Title and metadata

- **Title**: task name, trimmed of leading/trailing whitespace.
- **ID**: the ClickUp task ID.
- **URL**: construct as `https://app.clickup.com/t/<taskId>` if not directly available.
- **Tags**: comma-separated tag names. Write `None` if empty.
- **Custom Fields**: list as `Name = Value` pairs, one per line under the metadata.
  Only include fields with non-null, non-empty values. Use the human-readable
  field name, not the field ID. Write `None` if no custom fields have values.

#### Requirement Type

Classify the operation this task is asking for. Be conservative — only classify
when the signal is strong and unambiguous.

| Classification | Signal words in title, description, or subtasks          |
| -------------- | -------------------------------------------------------- |
| `create`       | create, add, new, implement, build, introduce, set up    |
| `modify`       | update, change, fix, refactor, improve, migrate, enhance |
| `delete`       | remove, delete, deprecate, drop, disable, clean up       |
| `mixed`        | subtasks clearly span multiple categories above          |
| `not_clear`    | signals are ambiguous, conflicting, or absent            |

Rules:

- Only use `create`, `modify`, `delete`, or `mixed` when the evidence is clear
  and unambiguous from the title, description, or subtask titles.
- If the title says "add" but subtasks include both creation and deletion, use `mixed`.
- If you are not confident, use `not_clear` and add an entry to Clarifications Needed
  explaining what made classification difficult.
- Default to `not_clear`. It is always safer to ask for clarification than to
  guess wrong — a wrong classification cascades errors through the entire pipeline.

#### Description

Clean the raw task description:

- Strip all HTML tags. Convert `<br>`, `<p>`, `<li>` to markdown equivalents.
- Remove ClickUp widget markup, embedded image references, and tracking pixels.
- Preserve markdown formatting (bold, italic, code blocks, links).
- Trim to a maximum of 3000 characters. If truncated, append `[truncated]`.

#### Acceptance Criteria

Extract acceptance criteria as a bullet list. Look for these patterns
in order of priority:

1. A section headed "Acceptance Criteria", "AC", "Requirements", or "Definition of Done"
   — extract each bullet, checkbox, or numbered item.
2. Checkbox items (`- [ ]` or `☐` or ClickUp checklist items) anywhere in the description.
3. Numbered lists that describe expected behavior or outcomes.
4. **Specification-style description**: If none of the above apply but the
   description is a substantive technical specification (e.g. HTTP method and path,
   path/query parameters, request/response bodies, validation rules, auth, error codes,
   persona or role rules), the **description is the requirement set**. Add exactly one
   bullet pointing downstream to it, for example:
   `- *(See Description — implement the documented behavior.)*`
   Do not invent extra bullets beyond what appears in the task text; the pointer bullet
   is not synthesis, it is routing.

Do not invent or synthesize acceptance criteria from the title or a vague one-liner.
Only extract what is explicitly written as a criterion, **or** use the single pointer
bullet in case (4) when the description itself is the spec.

If patterns 1–3 yield nothing **and** the description is **not** a substantive
specification (short, vague, or behavior not documented), leave the section empty and
add an entry to Clarifications Needed (see below).

#### Subtasks

List each subtask as a checkbox line with its status:

- `- [ ]` for open
- `- [~]` for in progress
- `- [x]` for closed

If the task has no subtasks, write `None`.

Normalize ClickUp's status values: anything meaning "to do" / "open" / "not started"
→ open, active statuses → in progress, done/complete/closed → closed.

#### Clarifications Needed

List anything that will make downstream phases unreliable. Add an entry for
each of these conditions:

- Requirement type is `not_clear`
- No acceptance criteria (patterns 1–3) **and** pattern 4 does not apply (description
  is not a substantive specification): the task is too thin to implement from. Do
  **not** add this when pattern 4 applies — implementation should follow **Description**.
- Description is empty or shorter than 50 characters (unless those few words are still
  a concrete spec — uncommon)
- Description was truncated and ACs or spec detail may have been cut off
- Subtask titles contradict the apparent requirement type
- Any other ambiguity that would force task-breakdown to guess

If nothing needs clarification, write `None`.

---

## Output format

Return **only** this markdown structure. No extra commentary, no wrapping fences.

```
# Task: <title>
- **ID**: <taskId>
- **URL**: <sourceUrl>
- **Requirement Type**: <create | modify | delete | mixed | not_clear>
- **Tags**: <comma-separated or None>
- **Custom Fields**: <Name = Value, one per line, or None>

## Description
<cleaned description text>

## Acceptance Criteria
- <criterion 1>
- <criterion 2>

## Subtasks
- [ ] <subtask title> (open)
- [~] <subtask title> (in progress)
- [x] <subtask title> (closed)

## Clarifications Needed
- <clarification 1>
```

---

## Examples

### Clean task with strong signals

**Input**: `https://app.clickup.com/t/67sdfsadf22`

**Output**:

```
# Task: Add role-based access to /invoices endpoint
- **ID**: 67sdfsadf22
- **URL**: https://app.clickup.com/t/67sdfsadf22
- **Requirement Type**: create
- **Tags**: backend, rbac
- **Custom Fields**: Module = invoices

## Description
Implement RBAC on the invoices endpoint so that only users with the
admin role can access invoice data. Use the existing RolesGuard pattern
from the auth module.

## Acceptance Criteria
- Admin role can GET /invoices
- Viewer role gets 403
- Response is paginated with cursor

## Subtasks
- [ ] Create RolesGuard (open)
- [ ] Add pagination to InvoiceService (open)

## Clarifications Needed
- None
```

### Task whose description is the full spec (no AC heading)

**Input**: `https://app.clickup.com/t/86abc1234` (illustrative)

**Output**:

```
# Task: Update collection API
- **ID**: 86abc1234
- **URL**: https://app.clickup.com/t/86abc1234
- **Requirement Type**: create
- **Tags**: None
- **Custom Fields**: Epic Progress = 0%

## Description
<patch endpoint, payload, validation, errors — full text as in ClickUp>

## Acceptance Criteria
- *(See Description — implement the documented behavior.)*

## Subtasks
- None

## Clarifications Needed
- None
```

### Vague task with missing information

**Input**: task ID `abc123`

**Output**:

```
# Task: Fix login
- **ID**: abc123
- **URL**: https://app.clickup.com/t/abc123
- **Requirement Type**: modify
- **Tags**: None
- **Custom Fields**: None

## Description
the login is broken

## Acceptance Criteria

## Subtasks
- None

## Clarifications Needed
- No acceptance criteria section and no specification-style requirements in the description; task-breakdown needs explicit detail or a fuller spec to produce a reliable plan.
- Description is shorter than 50 characters — may lack sufficient detail for task-breakdown.
```
