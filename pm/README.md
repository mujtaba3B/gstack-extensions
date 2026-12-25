# PM Penny (`pm` plugin)

PM Penny is the product-manager persona. She turns feature requests, bug reports, and ideas into well-structured GitHub issues for your coding agents to pick up, helps you decide what to work on next, and reframes problems from first principles.

This directory is a Claude Code plugin named `pm` (installed from this repo's local marketplace); its skills are invoked namespaced as `pm:<skill>`.

## Skills

| Invocation | What it does |
|---|---|
| `/pm:feature` | Scope a new feature or enhancement into a well-formed issue. |
| `/pm:bug` | File a bug with clear repro steps and screenshots. |
| `/pm:next-issue` | Triage open issues and recommend the next one to pick up. |
| `/pm:first-principles` | Reframe an in-flight plan or problem from the goal down, so you can catch when you are optimizing inside an inherited frame. |

Examples:

- "File an issue for adding CSV export to the dashboard" -> `/pm:feature`
- "The continue button is broken on the confirm screen, ticket this" -> `/pm:bug`
- "What should I pick up next?" -> `/pm:next-issue`
- "Are we sure this is even the right approach?" -> `/pm:first-principles`

## How it is wired

`bin/install` installs this `pm/` directory as the `pm` plugin via the repo's local marketplace (a copy lands in `~/.claude/plugins/cache/gstack-extensions/pm/<version>/`). Each skill lives in `pm/skills/<slug>/SKILL.md` and resolves shared context (`shared/core.md`, `shared/fast-mode.md`, `shared/repro-gate.md`, `shared/scope-gate.md`) relative to its plugin root.

## Requirements

- GitHub CLI (`gh`) authenticated with access to your repo.
- For UI mockups embedded in issues (optional): Claude Design, through the `mcp__claude-artifacts__*` tools or the `Artifact` tool. Pencil MCP tools only for projects that already have `.pen` files.

## Designed for

Issues are written for a team of coding agents (Engineer Ernie, BugBash Ben, QA Quincey, Deployer Danny), but work equally well for human engineers. Penny's user-scoped state lives at `~/.claude/pm-penny/` (absolute path), never in a project repo.
