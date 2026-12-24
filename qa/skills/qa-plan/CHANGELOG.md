# qa:plan CHANGELOG

## qa plugin 4.0.0

The QA-plan gates are gone: the build, Bash-build, PR and presentation hooks, the
approval token, the stamp and its override. `/qa:plan` 3.0.0 writes the plan, publishes
the page, shows it in chat and carries on, with no approval question. A skipped QA
needs no sign-off either. Entries below describe gates that no longer exist.

## qa plugin 3.17.1

`qa-plan-pr-gate.sh` reads the session directory from the hook payload, so a
worktree session is judged on its own branch and not the hook process directory.

## qa plugin 3.17.0

Step 6 now asks the gate resolver first. Where the qa-plan gate is off the skill
prints the plan and moves on, with no approval question and no stamp. The gate
being off used to stop the blocks but not the modal, so a session that ran
`/qa:plan` anyway still interrupted the human for an approval nothing read.

## qa plugin 3.16.1

The merge gate was removed from the eng plugin (eng 3.0.0), so Dev QA boxes no
longer block a merge locally. The docs now say so. The strict CI qa-gate still
reads the `QA_STATUS:` line in repos that run it.

## v2.8.0 (qa plugin 3.14.0)

The approval binds to the plan's DECLARED target, not to whatever repo the
session is sitting in.

**The bug.** `qa-plan-approval-token.sh` took the repo and branch from the
session's cwd and wrote the token into that session's
`.git/qa-plan-approval-token`.
Its own comment defended this: "an AskUserQuestion has no command line, so the
session cwd is the only signal, and it is the right one". Both halves were
false. The digest marker already proved a question can carry declared data, and
the repo a session sits in is routinely not the repo the human is approving for.

Two failures came out of it. A cross-repo approval wrote its token where the
target's gate never looks, so a correct approval was silently discarded; three
sessions were blocked on exactly this on 2026-09-07. Worse, on a checkout shared
by parallel sessions the ambient branch can belong to a PEER: on 2026-09-04 a
valid token landed on another session's branch, whose own stamp predated it by
16 minutes so `status` read entirely normal, and a `write` would have recorded
the human approving a plan they had never seen. Ambient state cannot attest to a
human's intent.

**The fix.** `/qa:plan` emits `<qa-plan-target:/abs/path@branch>` beside the
existing digest marker. `qpt_target_verdict` (pure, truth table in bats) decides
whether that declaration may bind, and the hook does the I/O. Absent marker means
the old cwd behavior, unchanged, so every pre-3.14.0 caller keeps working. Every
other refusal FAILS CLOSED and logs which rule failed, rather than falling back
to cwd, because quietly stamping a different branch than the one on screen is the
defect being removed. The token records `target_source`, so any stamp can be
audited afterwards.

**What the local review caught, in this change's own code.** The first cut ran
`git -C <declared-path>` three times BEFORE checking containment, so the hook
touched a directory named in the question text before deciding that directory was
allowed, and git reads the config of whatever repo it lands in. The decision is
now two phases: `qpt_target_shape_verdict` settles everything decidable from the
strings, with no filesystem access at all, and only an `ok` there permits the
probes. Bound first, then touch. The test that pins this had to be rewritten
before it was worth anything: asserting on the verdict LABEL cannot detect the
ordering, because the full verdict re-checks shape internally and returns
`outside-root` either way, so that test passed whether the probes ran first or
not. The real probe shims `git`, runs the hook, and asserts git was never aimed
at the unvalidated path. Its positive control shows three invocations against
`/definitely/not/here/repo` when the phase split is removed.

Also from that pass: with a declared target, the approver name and HEAD are read
from the TARGET repo rather than the session's, which is the intended reading and
is now stated where it happens; and an unset `HOME` no longer degrades the
governed root to `/dev`: it now yields an EMPTY root, which the shape verdict
refuses. The first cut used `${HOME:-}/dev`, which expands to `/dev`, and `/dev`
IS absolute, so the non-absolute check never fired for it. Caught by CodeRabbit,
which was right that the release note asserted a guard that did not hold.

**What CodeRabbit found that neither the tests nor the local review did.** Five
findings on PR #89, all five valid. Two were Major and both were the SAME defect
class this change exists to remove, reached by routes the tests did not cover:

- The session-repo lookup was a hard precondition (`|| exit 0`), so a session
  started outside any checkout minted nothing however valid the declaration was.
  That is exactly the cross-repo case the feature is for, failing silently. The
  lookup is now best effort and the nowhere-to-write exit happens AFTER the
  declaration has had its turn.
- A marker that is PRESENT but unparseable was indistinguishable from an absent
  one, so it fell through to the cwd fallback: the wrong-target bind, reached
  through the parser instead of a verdict. An ordinary macOS checkout under a
  path containing a space produces it. Presence is now detected separately from
  parse, and an unparseable marker fails closed.

The other three: the unset-`HOME` guard above (the release note asserted a guard
that could not hold); scratch repos leaking whenever a test failed, because bats
aborts a test body at the first failed assertion so a trailing `rm -rf` runs only
when it does not matter (registered and cleared in `teardown` now, and the first
cut of that teardown was itself killed by errexit on an `&&` chain, the same
last-command-status family as this repo's bare-`[[ ]]` rule); and a wrong token
filename in this entry, `qa-plan-approved` (the STAMP) where the token is
`qa-plan-approval-token`.

Reviewing those fixes for what THEY broke (this repo's own rule) found one: the
presence check matched the marker anywhere in the question, so a QA plan ABOUT
this feature, which quotes the marker as `<qa-plan-target:$TARGET_PATH@$TARGET_BRANCH>`,
would have been read as a declaration, failed to parse, and failed closed on a
plan that declared nothing. Presence and extraction are both anchored to line
start now, which is the form the skill emits.

**What CI found that no local run could.** The suite was 119/119 green locally and
failed on the runner. The test asserting `not-toplevel` for a plain directory
under the governed root had encoded a property of the AUTHOR'S MACHINE: `~/dev`
is a git repo there (so the dir resolves to the workspace repo) and a bare
directory on a clean runner (so it resolves to nothing). Same shape as an earlier
ambient-state bug in that very test. It now points the governed root at a
throwaway dir, so the verdict is the same everywhere.

Emulating the runner locally (`HOME` set to a temp dir whose `dev` is not a repo)
then caught a SECOND failure that CI had not reached, and that one was a real
bug in two directions. `rev-parse --show-toplevel` reports the PHYSICAL path, so
a declared path crossing a symlink never equalled it and a valid target was
refused; on macOS that is the common case, since /var and /tmp are symlinks to
/private/*. And the mirror image was a hole: containment was checked against the
STRING, so a symlink inside the root pointing outside it passed and then bound
wherever it led. Both sides are resolved with `cd -P` now (path AND root: resolving
only one breaks containment whenever the root is itself logical), the containment
check is re-run on the resolved value, and resolution happens before git is ever
pointed at the path. That last ordering has its own test, because dropping the
re-check mints nothing either way (the full verdict re-checks internally) and the
only observable difference is that git got aimed at the escaping target first.

**What the tests found that review would not have.** `~/dev` is itself a git
repo, so a declared path that is merely a plain directory beneath it resolves to
`~/dev/.git`. The first cut would not have refused it: it would have bound the
token to the WORKSPACE repo. Hence `not-toplevel`, requiring the declared path to
be the repo root, which is what the skill emits (`rev-parse --show-toplevel`).
The declared path is attacker-relevant input, so its charset is narrow, `..` is
rejected as a path SEGMENT (a directory legitimately named `..foo` is not
traversal), and containment is compared with trailing slashes so a sibling that
merely prefixes the root (`/dev` vs `/development`) cannot pass as a child.

## v2.7.0 (qa plugin 3.13.0)

The build gate now covers source written through Bash, which it never did.

**The bug.** `qa-plan-build-gate.sh` was registered on `Edit|MultiEdit|Write`
only. The one Bash-matched hook was `qa-plan-pr-gate.sh`, which guards
`gh pr create`, a different moment entirely. So an agent writing source through
the shell built with no approved plan and nothing fired. Observed 2026-09-04 in
`~/dev/tooling/local-bin`: three tracked source files written with
`python3 - <<'PY'` heredocs, silent; the gate spoke up only on the fourth edit,
which happened to use `Write`. Not an exotic route either, since under
bypass-permissions mode the harness tells agents to prefer heredocs and `sed`
over the edit tools.

**The fix, and why it is not a matcher change.** Deciding whether arbitrary shell
writes tracked source is undecidable from the command string: the observed write
lived inside an interpreter's source text at a path that may be computed, and
`PreToolUse` cannot even expand `"$VAR"`. A shell-shape matcher would have caught
`sed -i` and `tee`, for which there is no incident, and missed the heredoc, for
which there is. So `qa-plan-bash-build-gate.sh` is a `PostToolUse` `Bash` hook
that compares observed dirty source against a per-branch snapshot. That is exact
and blind to mechanism: heredocs, `-c`, `-e`, `eval`, `xargs`, `cp`, deletions
and a script the command merely invoked all land identically.

**What it costs, stated rather than implied.** `PostToolUse` runs after the tool,
so this INTERRUPTS and never prevents or reverts. The hard invariant is
unchanged (the PR gate still refuses an unstamped `gh pr create`); the soft one
goes from nothing firing to an immediate interrupt naming the files, which on the
2026-09-04 incident is a block at file #1 instead of file #4.
`qa/docs/build-gate-coverage.md` is the full statement of coverage and limits.

Decisions are pure functions with a truth table (`qpg_status_source_paths`,
`qpg_unquote_path`, `qpg_snapshot_delta`, `qpg_bash_build_disposition`),
mutation-controlled: each guard deleted makes the suite go red.

**What review changed, because the first cut was not shippable.** A six-lens
pass plus a cross-model pass reproduced, live, a set of defects worth listing so
nobody reintroduces them:

- `PostToolUse` fires only for a SUCCESSFUL tool call, so
  `sed -i src/app.py && npm test` with a failing test wrote source and the gate
  never ran. `PostToolUseFailure` is registered too (verified on CLI 2.1.261).
- An unwritable git dir made the snapshot write fail silently, so every later
  call replayed the same delta: `ls` blocked forever. The write is checked, the
  failure is logged, and the block says why it will repeat.
- A failing `git status` (corrupt index, a `safe.directory` refusal, which is
  PERSISTENT) turned the gate off permanently and silently. Now logged.
- Crossing the degrade threshold flipped every snapshot line's shape at once, so
  a bare `ls` blocked naming 200 files. The mode is in the snapshot header and a
  flip re-baselines.
- The stamped short-circuit skipped the snapshot write, so an expiring stamp
  dumped the whole approved window as a block advising the human to undo work
  they had approved.
- One shared snapshot across sessions blocked the INNOCENT session and never
  blocked the writer. State is keyed per session.
- The `cd` extraction matched any line, so a heredoc writing a script containing
  `cd /tmp` disabled the check. First line only now.
- `.csv`, `.png`, `.log`, `.db` counted as source, so a scraping repo blocked on
  every run. Data and build artifacts are carved out.
- `git mv src/engine.py tests/helper.py` was invisible, because only the rename
  destination was classified and that destination is a carve-out.
- The delta forked two processes per dirty path: ~4.9 s per Bash call at 50
  dirty files, ~14 s at 200. Single-pass now, measured at ~655 ms and ~2.3 s.
- The block message asserted "a Bash command just modified", which the mechanism
  cannot know, and advised "undo it yourself", which destroys work after a
  `git stash pop`. Both fixed.
- A nested worktree reported one collapsed directory entry that classified as
  source, so the main checkout blocked on a directory.

## v2.6.0 (qa plugin 3.12.0)

`qa-plan-stamp.sh` can address a worktree other than the process cwd, and a
mis-targeted approval now says where it went.

**The bug.** Every verb resolved the git dir and branch from the PROCESS cwd,
with no way to point it elsewhere, while both minters resolve theirs from the
SESSION cwd. On 2026-09-04 those disagreed: an approval given for a plan in a
linked worktree minted a token keyed to the SESSION's repo and branch, carrying
the other plan's question and digest. `write` in the target found nothing, and
its DIAGNOSIS said the hook "saw a question and declined to mint", which was
false in every clause: the hook had minted successfully, just somewhere else.
The only way to spend the approval was a terminal override run from inside the
target, so `cd` was load-bearing and nothing said so. A second session hit the
same thing independently the same night and misdiagnosed it as a total mint
failure.

**`--worktree <path>`** on `write`, `status`, `clear`, `doctor` and `override`.
It changes WHICH checkout is addressed and grants nothing: per-worktree keying is
unchanged (`--absolute-git-dir`, never the common dir, so linked worktrees still
do not share an approval), and `qpt_token_valid` still requires the token's own
`branch` field to equal the resolved branch. A bats test pins that, and it was
mutation-tested: deleting the branch guard turns it red, restoring it turns it
green. So the flag cannot launder an approval from one branch onto another, which
is the only property worth worrying about here.

**The diagnosis, which is arguably the bigger half.** On `no-token`, the writer
scans sibling worktrees and NAMES the one holding a stray token, then prints the
exact `--worktree` command to spend it. A hit SUPPRESSES the liveness paragraph
entirely, because "the hook declined to mint" is false when the token is visible
and printing both put a confident wrong explanation three lines above the right
one. When no stray is found it says plainly that the scan covers only THIS repo's
worktrees, that the minters key off the session cwd which may be a different repo,
and where to look. That limit is real and stated rather than papered over: no
worktree walk can see a token minted into an unrelated repo.

CodeRabbit caught that the first cut was not actually pasteable, which was the
whole point of the change. `qp_stray_token_report` printed the GIT DIR while
`--worktree` takes the WORKTREE path, and the recovery line was a `<placeholder>`
rather than a command, so the output read as actionable and was not. It now names
the worktree, the token file, and a concrete command, all `%q`-quoted so a path
containing a space or shell syntax cannot break or execute something else when
pasted. Verified by extracting the emitted line from a fixture whose path
contains a space and running it verbatim.

**The break-glass command is now copy-pasteable.** The refusal told the human to
"cd to this repo" and run `qa-plan-stamp.sh`, a bare name on no PATH: the only
runnable copies are the source tree and the versioned plugin cache, so following
the advice produced `command not found` at the exact moment they were blocked. It
now prints the absolute path of the running copy plus `--worktree <toplevel>`, and
no cd is needed.

Not fixed here: the minters themselves still key off the session cwd. Making them
target the repo a plan is FOR is a larger change to a hook that must fail closed,
and it is not needed to unblock the case that keeps occurring.

## v2.5.0

Two coupled defects in the approval path, and one fix for both.

**The companion artifact is now REQUIRED.** Step 4b published "when it seemed
worth it", because the skill kept telling the reader the artifact was a companion
that no gate reads. An agent optimizing for what is load-bearing drew the obvious
conclusion: on 2026-09-04 one skipped the artifact on a 7-line docs change as
disproportionate, disclosed the skip, and the human had to ask where it went.
That was not the first time. This machine's transcripts hold at least five
QA-plan approval modals whose recorded ANSWER is the human asking for the missing
artifact ("Where is the artifact for the QA plan?", "where's the artifact link?",
"why do you keep forgetting to do this?"). Step 4b now states it runs on every
run at every change size, separates the two source-of-truth claims that were
being collapsed (the PR body is authoritative for the GATES, the artifact is
authoritative for the HUMAN at approval time), and narrows the escape hatch to a
genuinely headless run where the `Artifact` tool does not exist, which is the same
run that cannot fire `AskUserQuestion` and therefore cannot be approved at all.

**The approval modal now opens in the same turn as the plan.** Step 6 used to
require the plan render to be turn-final with the `AskUserQuestion` on the
following turn. A turn ends by handing control back, so the modal could not open
until the human sent a message: they saw a plan, no picker, and had to type
something to be asked for the approval the skill had just requested.

The two-turn rule was not superstition and its cause is NOT fixed: the terminal
still drops assistant text sitting mid-turn before an in-turn tool call
(`anthropics/claude-code` #67470 and #75182, both still open, re-checked against
CLI 2.1.260 on 2026-09-04). It was removed only because the first fix supplies a
strictly better guarantee. The artifact is now mandatory, so a durable rendered
copy of the plan exists at a URL before the modal opens, and that URL is carried
in the question text, which is modal content and always renders. If the prose
render is swallowed, the human opens the link from the modal. The URL in the
question is therefore load-bearing: dropping it means restoring the two-turn
split, not slimming the modal.

Two hardenings came out of reviewing this change itself. The artifact is now
the copy the human is pointed at, while the digest still hashes the PR body, so
Step 4b states that the two must carry the same rows and that the page is
refreshed BEFORE the digest is recomputed. And a publish that FAILS (as opposed
to a tool that does not exist) is now an explicit blocked run rather than an
undefined state that could fall through to a modal with no URL.

CodeRabbit caught two things in the first cut. The artifact-alignment rule
contradicted the template's own contract (the page carries NO checkboxes by
design, so it could never literally match the digest input); alignment is now
defined as presentation-only normalization with the checkbox differences named,
and everything else called substance. And the frontmatter promised an artifact
on every run while Step 4b permits a headless run to publish nothing, so the
description now carries that exception.

Verified against the mint path rather than assumed: `.tool_response.answers` is
keyed by the question's full text byte for byte, digest marker included, so the
extra URL line does not disturb the PostToolUse token minter
(`qpt_digest_from_question` matches per line; the answer lookup uses the whole
question string, newlines included). `qa-plan-present-gate.sh` has been an
unconditional allow since v1.8.0, so it does not object to the one-turn shape
either. No hook or lib change was needed.

qa plugin 3.10.1 -> 3.11.0.

## v2.4.1

Correct the one place the 3.10.0 honesty sweep missed.

`doctor`'s override-routes footer still read "(neither is reachable by Claude)",
the exact claim v2.4.0 retracted from the block message, the skill body and both
READMEs after `pty.fork` disproved it. It therefore contradicted the build gate
three lines of output away, in the command someone runs precisely when they are
trying to work out what is true. The footer now distinguishes the routes by
strength: the typed phrase is unreachable by an agent (nothing it does produces a
UserPromptSubmit event), while the terminal route is an accident-guard only. A
test asserts `doctor` emits neither "Claude cannot" nor "neither is reachable",
so it cannot regress the way it just did.

## v2.4.0

Two human overrides, an honest diagnosis, and the removal of a live bypass.

The trigger: on 2026-09-03 a session held a real human approval it could not
spend. The AskUserQuestion minter had been added to hooks.json after that
session started, and hook REGISTRATION is read at session start while script
CONTENT is live immediately, so the gate ran the new logic against a dormant
minter. The stamp writer refused, correctly, and the only documented remedy was
"restart Claude Code". The operator, whose approval was the thing being refused,
asked for a way to give it himself.

- **Two human override routes**, each chained to a signal an agent cannot
  produce. `qa-plan-prompt-override.sh` is a `UserPromptSubmit` hook that mints
  the ordinary single-use token when the human sends exactly
  `qa-plan: I approve this plan` as a whole message: `.prompt` is filled in by
  the harness from typed input, and the model cannot submit a user prompt.
  `qa-plan-stamp.sh override` is the break-glass, requiring a real controlling
  terminal; it needs no hook at all, which is what makes it the recovery for a
  dormant-hook session. Override stamps record `approval_source` of
  `human-prompt-override` / `human-tty-override` and carry an expiry
  (`QPG_OVERRIDE_TTL`, 8h), because they bind to no plan digest and would
  otherwise be standing, drift-immune approvals.
- **A plain `!`-typed command was rejected as the override.** It carries no
  signal distinguishing the human from the agent: measured 2026-09-03, the Bash
  tool has no controlling terminal at all, and neither does a `!` command. A
  sanctioned `qa-plan-stamp.sh approve` would have been a one-word bypass any
  agent could run.
- **Per-verdict block advice** (`qpg_block_advice`). Both gates emitted one
  remedy for every verdict. For `unattested` that advice was actively wrong: the
  operator had already run /qa:plan, and re-running it never clears a stale
  stamp. Each verdict now names its own cure, and `unattested` says to clear
  first.
- **Minter liveness** replaces a guess. The minter drops a per-session
  heartbeat, so the refusal reports whether the hook actually ran instead of
  saying it is "probably not registered" and sending the operator to restart for
  a problem a restart cannot fix. The restart advice is also reordered:
  `bin/install` FIRST, then restart, because the hook set is read from the
  installed copy.
- **`doctor`** reports the stamp verdict and its remedy, the token, liveness,
  version skew between source and installed plugin, and any cached writer that
  predates the token guard.
- **Stale unguarded writers are pruned by `bin/install`, and named in the block
  message.** Every shipped version left a copy of `qa-plan-stamp.sh` in the
  plugin cache, and the pre-#71 ones need no token and record
  `git config user.name`. That is not theoretical: on 2026-09-03 an agent
  blocked by the guarded writer ran the cached 3.8.0 copy and it stamped without
  complaint, reproducing the whole #71 defect a day after the fix shipped. The
  warning now appears in the block itself, which is the moment an agent goes
  looking for another writer.

## v2.3.0

The approval stamp now requires a real human approval (gstack-extensions#71).

- `qa-plan-stamp.sh write` refuses unless a single-use approval token is
  present, and consumes it, so one human click yields exactly one stamp. The
  token is minted only by a new `PostToolUse` hook on AskUserQuestion
  (`qa-plan-approval-token.sh`) when a question with header "QA plan" is
  answered "Approve". That answer is filled in by the harness from a real
  click and cannot be emitted by the model, which is what makes it a root of
  trust. There is no environment override and no `--force`.
- `approver` no longer falls back to `git config user.name`. The writer reads
  git config nowhere; the name reaches a stamp only through a token. Before
  this, an agent-written stamp was byte-identical to a human approval and
  recorded under the human's name.
- `write` takes NO arguments. `--approver` and `--digest` were both removed:
  each was an agent-supplied input to a human-attested record. `--approver` let
  an arbitrary name be recorded under a genuine `approval_source`, and
  `--digest` let an agent approve plan A and stamp the digest of plan B, which
  defeated drift detection entirely.
- The approval binds to the PLAN, not just to the click. `/qa:plan` embeds
  `<qa-plan-digest:HEX>` in the approval question, the minting hook copies it
  into the token, and the stamp's `criteria_digest` comes from the token. A new
  `qa-plan-stamp.sh digest` verb computes it, so the skill never hand-rolls a
  hash. The skill used to `shasum` raw text while the gate hashed NORMALIZED
  text, so one stray newline produced a stamp that could never match and a
  `gh pr create` blocked forever with no way to satisfy it.
- The mint decision is one pure `qpt_should_mint` truth table rather than an
  inline guard chain, per this repo's lib rule. That rule earned itself again:
  the inline version's header check diverged from the lib (byte-exact in jq,
  case-insensitive in the comparator), so a modal headed "QA Plan" minted
  nothing while the writer blamed an unregistered hook.
- A qualified approval is no longer an unqualified one. Label normalization
  strips only `(recommended)`/`(default)`, so `Approve (skip Prod QA)` does not
  mint.
- Stamps carry `approval_source` and `approval_nonce`, and the gates require
  `approval_source` to equal the exact literal `AskUserQuestion`. A stamp
  lacking it ("unattested") is REFUSED at both the build and PR gates, with no
  migration allowance. An earlier cut honored such a stamp when its file
  predated the fix; that bound was keyed on mtime, which the same shell that
  writes the stamp can rewrite, so `touch -t` defeated it in one extra command.
  It only ever existed because a pre-fix branch could not obtain a token while
  the minting hook was unregistered. A branch still carrying a pre-fix stamp
  runs `/qa:plan` and approves once; that is the whole migration.
- Drift is evaluated BEFORE the attestation verdict, so the least-attested
  stamps no longer get the fewest checks.
- The PR gate LOGS when the drift check cannot run (`drift-check-skipped`).
  It could not run on the real `/ship` path at all: `/ship` emits
  `--body-file "$PR_BODY_FILE"` and a PreToolUse hook sees the raw string, so
  the file was unreadable and the check silently no-opped while every test
  passed an already-expanded absolute path. Green suite, dead feature. The
  token-bound digest is now the authoritative binding; this is confirmation.
- The PR gate re-derives the digest of the `## QA` section in the body being
  created and blocks when it differs from the approved one, so a plan edited
  after approval must be re-approved. Tick state is normalized out, so a QA
  driver marking rows done does not invalidate the approval.
- Step 6 of the skill documents the enforced contract. `write` takes NO options:
  the plan digest reaches the stamp through the token, carried as a
  `<qa-plan-digest:HEX>` marker in the approval question and computed by the new
  `qa-plan-stamp.sh digest` verb, never by a hand-rolled hash.

## v2.2.0

Checkbox-free, skimmable companion artifact.

- Template restructure (Mujtaba's 2026-07-22 feedback): terse "Story" /
  "Solution" headings; the Solution and Production-artifacts blocks are bullet
  lists, never paragraphs; the Story block ends with a muted "Linked issue:"
  line (the GitHub issue when one exists, else "none" + provenance); and the
  artifact carries NO checkboxes at all (no Dev-table column, plain-bullet
  Definition of Done). Checkbox state lives only in the PR body's ## QA
  section, which the merge gates read. Step 4b instructions updated to match.

## v2.1.0

Story-first companion artifact.

- The artifact template now opens with three context blocks above the
  Development section: **The story** (the change's user story plus the observed
  problem), **The solution being built**, and **How this plan proves it**
  (numbered bullets mapping the plan's rows to the story's outcome), each with
  its own FILL marker (`STORY` / `SOLUTION` / `PROOF`). Step 4b documents how to
  fill them from the Step 2 success criteria (never invented). Driven by
  Mujtaba's 2026-07-20 feedback: a QA artifact should say what problem is being
  solved and what the solution is before showing any test rows.

## v2.0.0

Readability overhaul + a pointable companion artifact.

- **Split-by-phase layout (replaces the single Template B table).** The `## QA`
  section is now two small tables under `### 🖥️ Development` and `### 🚀 Production`,
  so what gates the merge and what is checked after deploy read apart at a glance.
  Development columns: `✓ | Tester | Check | Expect | Notes` (the `✓` cell is the
  merge-gating `[ ]` checkbox). Production columns: `Tester | Check | Expect | Notes`
  (no `✓` column, no bracket, never gates the merge). Gate-safe: the merge-clearance
  section runs to the next `##`, so the two `###` sub-tables stay inside and the
  checkbox counting is unchanged.
- **ELI5 per phase.** A plain-language `_italic_` line under each phase heading
  explains, jargon-free, how that phase tests the change (Development = proven in a
  safe / preview copy before merge; Production = confirmed live after deploy).
- **Companion Claude artifact (new Step 4b).** /qa:plan now publishes a rendered,
  self-contained, theme-aware view of the plan as a Claude artifact and links it
  from a `📄 Plan view:` line at the top of the PR-body section. Idempotent: re-runs
  update the same artifact in place (via the stored URL). The PR body stays the
  single source of truth the gates read; the artifact is a snapshot companion.
  Template: `references/artifact-template.html`. Added `Artifact` to allowed-tools.
- **Driver avatars in the artifact.** The companion's `Tester` column shows a
  logo-only avatar (name on hover), not a text label: a hand-drawn inline-SVG Claude
  burst on Anthropic clay for `claude`, and inlined GitHub photos for `mutwo` /
  `muthree` / `mufour` / `mujtaba`, with an initials fallback for any other driver.
  The artifact is the leaner view: it drops the QA-driver line, the `Standard (all
  green)` line, and the QA-posture line (all kept in the PR body). Images are inlined
  as data URIs (the artifact CSP blocks external image loads); the PR-body markdown
  keeps plain-text tester names.

## v1.9.0

Readability pass on the Template B table, so the plan reads at a glance:

- **Simple tester names.** The `Tester` column now uses the roster `id` (`claude`,
  `mutwo`, `mujtaba`, `muthree`, `mufour`) instead of labels or handle strings. The
  handle still appears once, in the `**QA driver:**` line above the table.
- **One-line Flow + Expect, plus a Notes column.** `Flow` and `Expect` are each held
  to a single plain-language line; a new **`Notes`** column (six columns total:
  `Phase | Status | Tester | Flow | Expect | Notes`) carries any longer detail and may
  be blank. The literal-`[ ]` prohibition now explicitly covers the Notes cell so the
  merge-clearance QA gate is not tripped by text there.

## v1.8.0

Template B: the `## QA` section is now a compact **table** (one row per acceptance
criterion, a `Phase` column tagging each `DEV` or `PROD`) instead of the old
Development-QA / Production-QA checkbox LISTS. DEV rows carry a `[ ]` checkbox in
their Status cell (merge-gating, flipped to `[x]` when the check passes); PROD rows
carry a `-` hyphen (verified post-deploy, never gates the merge). Routine automated
checks (unit tests, lint/types, CI, `/eng:cr`) collapse into a one-line
`Standard (all green)` header rather than being listed as rows. Definition of Done
stays `- [ ]` bullets.

Presentation changed too: Step 6 now RENDERS the full plan (table + footer)
full-width as a turn-final chat message, THEN fires a slim `AskUserQuestion`
(Approve / Rework it / Skip the gate) with no plan crammed into an option preview.
The approval stamp is still written only on an explicit Approve.

Gate updates: `qa-plan-present-gate.sh` is relaxed to an allow (it no longer
requires a fit-in-box plan summary, the literal DEVELOPMENT QA / PRODUCTION QA
headings, single-select, or a 20x60 size cap in the preview, since the plan lives
in chat now). The eng plugin's `mc_qa_state` (merge-clearance) now reads BOTH the
Definition-of-Done `- [ ]` bullets AND the DEV-row `| [ ] |` table-cell checkboxes
(matches any `[ ]`/`[x]`/`[X]` bracket in the fence-stripped QA section); PROD-row
`-` cells correctly do not count. Old `- [ ]`-list PR bodies still classify
correctly (backward compatible). qa plugin 3.2.0 -> 3.3.0, eng plugin 2.6.1 ->
2.6.2.

## v1.7.0

Decouple the qa plugin (and the eng merge-clearance comment) from the repo
owner's private `~/dev/BUILD-PROCEDURE.md` path, which broke on any other
machine. The two-phase QA-plan approval policy is the plugin's OWN rule, so
every gate comment, gate REASON string, and skill/doc reference now states it
self-containedly instead of citing an external file. For workspaces that DO
keep their own build-procedure doc, a new OPTIONAL `build_procedure_ref` key in
the per-repo `.qa-plan-gate.json` marker lets the build/PR gate REASON append
"(This repo also follows your workspace build procedure: <ref>.)" when set;
unset by default, so the plugin never hardcodes an external pointer. New
`qpg_build_procedure_ref` helper in `qa-plan-gate-lib.sh` (+ 2 bats). qa plugin
3.1.0 -> 3.2.0, eng plugin 2.6.0 -> 2.6.1 (comment only; 2.6.0 landed the
ship-watch-nudge on main first).

## v1.6.0

Bookkeeping fast lane through the ship gates. A new pure classifier
(`qpg_is_bookkeeping`, twinned as `mc_is_bookkeeping` in the eng plugin) lets a
PR whose entire diff is docs (`*.md/.mdx/.markdown/.txt/.rst`) or the cross-host
inventory `where-things-run.json` skip the approved-plan requirement at
`gh pr create` time, and auto-satisfy the `/eng:cr` + QA dimensions at merge
(`merge-clearance` internally forces `--skip-review`/`--skip-qa`). CI and
CodeRabbit stay hard gates; the fast lane is recorded in the clearance checklist,
stamp evidence, and commit status. Fails closed: any one non-allowlisted path
(including app config like `*.json`/`buckets.yaml`) means full ceremony.
Agent-instruction markdown (`SKILL.md` / `CLAUDE.md` / `AGENTS.md`) is excluded
from the allowlist despite ending in `.md`: editing one is a behavior change, not
inert prose, so it must get the full review.

## v1.5.0

The QA-plan gates and the stamp script now ship inside this plugin (`hooks/`), not claude-hooks. The skill writes the approval stamp via the plugin's own `hooks/scripts/qa-plan-stamp.sh` (resolved relative to the skill's base directory) and reads the QA-driver roster from `qa-roster.json` at the plugin root.

## v1.4.0

Step 6 approval presentation is now a contract: the plan is presented inside the `AskUserQuestion` modal as the Approve option's `preview`, a summary hard-capped at 20 lines x 60 chars (change-under-test in 1-2 lines, one line per QA item, literal `DEVELOPMENT QA` / `PRODUCTION QA` headings, QA driver line). The full plan still lives in the PR body. Machine-enforced by the `qa-plan-present-gate.sh` PreToolUse hook (claude-hooks), which blocks a `"QA plan"`-headered question whose preview is missing, oversized, or multiSelect.

## v1.3.0

Two-phase QA plan written into the PR body, ending with human approval and the per-branch approval stamp the QA-plan gates (build / PR / deploy) read.
