---
name: cr
description: >-
  Engineer Ernie's master code-review skill for ~/dev work. Reviews ANY code: your own uncommitted diff, your own PR, or someone else's. Scopes the diff, picks depth by risk (trivial -> light; routine -> one adversarial pass; major/risky like auth, money, migrations, concurrency, cross-host, or large refactors -> full pr-review-toolkit lens set plus a cross-model pass), verifies findings against the real repo, and surfaces a bucketed verdict. Optional: nothing requires it before a PR opens, merges or deploys. Routes rather than duplicates: someone else's PR -> eng:cr-teammate; existing review comments -> eng:address-pr-feedback or eng:pr-watcher. Trigger on "cr", "cr this", "code review", "review this", "review my diff", "review my PR", "review before merge", "is this ready to merge", "/eng:cr".
---

## Update check (run first)

Before the skill body, check whether the gstack-extensions repo has merged updates this clone has not pulled. Silent unless an upgrade is available; never changes anything:

```bash
~/dev/tooling/gstack-extensions/bin/gstack-extensions-update-check 2>/dev/null || true
```

If there is no output, proceed straight to the skill body. If it prints `UPGRADE_AVAILABLE <n> <range>`, tell the user via AskUserQuestion that gstack-extensions is `<n>` commit(s) behind `origin/main` and offer:

- **Upgrade now (recommended)**: run `~/dev/tooling/gstack-extensions/bin/gstack-extensions-upgrade`, then continue. It fast-forwards `main` and refreshes the installed plugins, and refuses safely (printing why) if the clone is not on a clean `main`; relay that message and continue without upgrading if so.
- **Skip this time**: run `~/dev/tooling/gstack-extensions/bin/gstack-extensions-update-check --snooze` to suppress the prompt for ~8h (so other skills do not re-ask this session), then continue without upgrading.

Do not upgrade without asking. Ask at most once per session: if you have already prompted (or the user skipped) this session, proceed silently.

# eng:cr

**Read first:** Load `shared/core.md` (Engineer Ernie's identity and how he thinks about review) and `shared/review-engine.md` (the multi-lens review machinery: locate toolkit, depth tiers, lenses, verify-don't-trust). This skill is the *orchestrator*; `review-engine.md` is *how a review runs*.

You are running `/eng:cr`, the **master code-review path**. When someone wants a local review, this is the one place that decides depth and verification, instead of half a dozen look-alike tools.

**This review is optional.** Nothing requires it, records it or waits for it before a merge.

---

## Step 0: Determine the target and route

Figure out what is being reviewed and who authored it.

```bash
# Local branch + PR context (best-effort; any may be empty)
git rev-parse --abbrev-ref HEAD 2>/dev/null
gh pr view --json number,author,headRefName,url -q '{n:.number,author:.author.login,head:.headRefName,url:.url}' 2>/dev/null || true
gh api user --jq .login 2>/dev/null
```

Resolve to one of three cases:

1. **Your own uncommitted diff or your own PR/branch** -> review it here (Steps 1-3). This is the common case.
2. **Someone else's PR** (the PR author is not you: another human teammate, or an autonomous agent like a `mu*`/`*-ai` bot) where the job is to give *them* feedback -> this is `eng:cr-teammate`'s job (it runs the same engine and posts one author-tagged comment). Hand off: tell the user you are switching to `/eng:cr-teammate <PR>` and invoke it.
   - Exception: if you (in your local checkout) are about to *merge* someone else's PR, that is case 1 for your checkout, run the review here; you may also post a comment via `cr-teammate` if you want to notify the author.
3. **There are existing review comments to work through, not fresh code to review** (CodeRabbit flagged things, a reviewer left comments) -> that is responding to a review, not reviewing. Point the user at:
   - `eng:address-pr-feedback` for a manual, one-comment-at-a-time pass with lesson capture, or
   - `eng:pr-watcher` for the autonomous CodeRabbit watch-and-fix loop.

   `cr` reviews; those two respond to reviews. Route, do not reimplement.

If the case is ambiguous (e.g. it is your PR but it already has comments), ask once with `AskUserQuestion`: "Review the code fresh (`cr`), or work through the existing comments (`address-pr-feedback` / `pr-watcher`)?"

---

## Step 1: Pick depth (review-engine Step B)

Follow `shared/review-engine.md` Step B: scope the diff, pick a tier (trivial / routine / major-risky), and apply the **hard escalation** rules (auth, money, migrations, concurrency, cross-host, generated code, dependency upgrades, large refactors force the Major tier regardless of diff size). State the tier and the one-line reason out loud; name any escalation trigger that fired. Never silently downgrade a risky-but-small diff.

---

## Step 2: Run the review (review-engine Steps A, C, D, E)

Run the engine at the chosen depth:

- **Step A**: locate the pr-review-toolkit lenses (offer to install if missing).
- **Step C**: for your own local branch you already have the checkout; no worktree needed. (The worktree dance is for reviewing a separate PR, which is `cr-teammate`'s path.)
- **Step D**: run the selected lenses as parallel `general-purpose` subagents (feed each toolkit prompt file's contents + the diff), then apply the seventh design / blast-radius lens yourself.
- **Step E**: consolidate, verify the sharp findings against the real repo, bucket into Blockers / Important / Nits / Strengths.

For a **trivial** diff, skip the lens fan-out: do a quick sanity read, say why it is trivial, and go to Step 3 with an empty or near-empty finding set.

---

## Step 3: Surface the verdict

Give the user a tight, verdict-first read:

- **Verdict** in one line: clear to merge, or not yet, and why.
- **Blockers** (must fix before merge), each one sentence, verified.
- **Important / Nits** below that.
- **Strengths** worth keeping.
- The **tier** you ran and what you skipped (and why).

If there are Blockers, the code is not ready: the user fixes them (or you do, if asked), which moves HEAD. Offer to review the fixes too, since a fix can be worse than the bug; re-running is their choice.

---

## What this skill never does

- Does not merge, push, or open/close PRs. (Merging is `/land-and-deploy`.)
- Does not resolve review threads.
- Does not reimplement `cr-teammate` (someone else's PR), `address-pr-feedback`, or `pr-watcher`; it routes to them.
- Does not hold up a merge. Its verdict is advice; no hook or skill waits for it.
- Does not silently downgrade a hard-escalation diff to a lighter tier.
