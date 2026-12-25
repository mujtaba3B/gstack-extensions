# Designer Denise (`design` plugin)

Designer Denise is the design persona. New mockups, wireframes and style guides go in **Claude Design** (the Design artifact type on claude.ai). Pencil (`.pen`, via the Pencil MCP) is only for a project that already has `.pen` files, or when the user asks for Pencil. `shared/core.md` has the rule and the steps.

This directory is a Claude Code plugin named `design` (installed from this repo's local marketplace); its skills are invoked namespaced as `design:<skill>`.

## Skills

| Invocation | What it does |
|---|---|
| `/design:pencil-mockup` | Only for a project that already has `.pen` files, or when the user asks for Pencil. Create or update a Pencil mockup. Owns all creates and updates to `.pen` files: lays out new screens/variants per the canvas axes, makes surgical edits to existing frames, enforces the no-overlap protocol, and screenshots the result. Every new mockup canvas also gets a `Style guide · <Project>` frame, kept in sync on style-changing updates. |
| `/design:style-guide` | Create a project style guide from scratch: interview (one question at a time), light research (reference-site palette extraction, repo brand assets), on-canvas font option panels for taste decisions, then the standard five-card style guide (display type, body type, color, buttons, logos). |

Denise is a basket; more skills (review, variant exploration, and so on) will land here over time as sibling `design:*` skills.

## How it is wired

`bin/install` installs this `design/` directory as the `design` plugin via the repo's local marketplace (a copy lands in `~/.claude/plugins/cache/gstack-extensions/design/<version>/`). The skill lives in `design/skills/pencil-mockup/SKILL.md` and resolves `shared/core.md` relative to its plugin root (parent's-parent of the skill dir).

## Conventions

- `shared/core.md` carries the Denise persona, which design tool to use, and the Pencil ground rules (MCP-only, schema-first via `get_editor_state(include_schema: true)`, the in-memory save model).
- Canvas layout follows the plugin's bundled `skills/pencil-mockup/references/wireframes.md` (self-contained, so the plugin is portable). It defers to a project-level `spec/WIREFRAMES.md` when one exists. Horizontal is a new view, vertical is a state variant, overlap is a hard error, annotations are sticky notes, planned views carry the `🚧 NEW NEW` marker. The tool-agnostic principles alone (for Claude Design and any other non-Pencil tool) live at `references/wireframes-cross-tool.md`; the Pencil reference is the superset.

## Requirements

- For Claude Design: the `mcp__claude-artifacts__*` tools or the built-in `Artifact` tool.
- For existing `.pen` files only: the Pencil MCP tools (`mcp__pencil__*`).
