# Engineer Ernie (`eng` plugin)

Engineer Ernie is the engineering persona. He picks up PM Penny's feature issues, builds and ships them, reviews other authors' PRs, works through review feedback on his own, and keeps the supporting eng tooling sharp. Critically, he learns from the feedback that comes back and compounds it into durable tooling so future sessions do not repeat the mistake.

This directory is a Claude Code plugin named `eng` (installed from this repo's local marketplace); its skills are invoked namespaced as `eng:<skill>`.

## Skills

| Invocation | What it does |
|---|---|
| `/eng:cr` | Master code review. Reviews any code (your own or someone else's), risk-tiers the depth, and runs the shared review engine. Optional: nothing requires it before a merge. Routes to the specialists below rather than duplicating them. |
| `/eng:cr-teammate` | Review a PR authored by someone else (a human teammate or an autonomous agent), run it through the shared review engine, verify the sharp findings, and post exactly one author-tagged comment. |
| `/eng:address-pr-feedback` | Manually work through review comments on a PR you authored: diagnose what each comment wants and how the mistake got through, then patch, push back, or skip, and capture a durable lesson. |
| `/eng:pr-watcher` | Autonomous watcher that pairs a dispatcher with a polling sensor to handle CodeRabbit feedback on a PR: classify, fix, test, commit, push, reply, repeat. The auto sibling of `address-pr-feedback`. |
| `/eng:spike` | Cheaply prove or disprove a feature's riskiest unknown before committing to plan and build. Throwaway code on a `spike/<slug>` branch, verdict in `SPIKE.md`. |
| `/eng:coderabbit-config` | Generate or update a tailored `.coderabbit.yaml` for the current repo. |
| `/eng:shortcut` | Create a signed macOS/iOS Shortcut from a spec, especially a Run Shell Script bridge for a CLI. macOS only. |

## Hooks

One hook, and it never blocks. `ship-watch-nudge.sh` (PostToolUse Bash) runs after a `gh pr create` that opened a PR under one of our GitHub owners, and reminds the agent to start `/eng:pr-watcher`. In a repo whose PRs the review chain reads (today only `mutwo-tools`), it also asks the agent to start `mu-review-wait` in the background, which wakes it when the reviews are in; where that command isn't installed, it says nothing about it. It reminds once per PR. Its pure logic lives in `ship-watch-nudge-lib.sh`, tested in `hooks/tests/`.

The ship gate, deploy gate, `/ship` sentinel and review stamp were removed in eng 4.0.0. Opening, merging and deploying a PR no longer depend on any hook here.

## How it is wired

`bin/install` installs this `eng/` directory as the `eng` plugin via the repo's local marketplace (a copy lands in `~/.claude/plugins/cache/gstack-extensions/eng/<version>/`). Shared context lives under `shared/`: `core.md` (the Engineer Ernie persona) is loaded by `eng:cr` and `eng:address-pr-feedback`, and `review-engine.md` (the multi-lens review machinery) is loaded by `eng:cr` and `eng:cr-teammate`. The remaining skills run self-contained.

## Philosophy

Every review comment is signal. The cheapest way to get better at shipping is to treat feedback as curriculum: fix the code now, and capture the rule that should have caught it next time.
