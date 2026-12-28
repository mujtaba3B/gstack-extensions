#!/bin/bash
# Pure, side-effect-free decision logic for the after-ship CodeRabbit watcher
# nudge, extracted so it can be unit tested (tests/ship-watch-nudge-lib.bats)
# without a live repo, a session, the network, or any hook plumbing. Every
# function takes everything it needs as arguments and writes only to stdout.
#
# Consumer: scripts/ship-watch-nudge.sh, a PostToolUse Bash hook that reminds the
# main agent to watch a PR it just opened. It only adds context; it never blocks.
#
# Requires grep (present everywhere). No jq dependency here; the hook does the
# JSON parsing and passes plain strings in.

# swn_is_pr_create <cmd>
#   Echo "yes" iff <cmd> runs `gh pr create` at command position (line start or
#   after a shell separator), tolerating leading env-var assignments and an
#   absolute/relative path to gh. Not a real shell parser: a quoted body with a
#   separator right before the phrase (`--body 'done; gh pr create now'`) matches
#   too. The cost is at most one spurious reminder. Echo "no" otherwise.
swn_is_pr_create() {
  printf '%s' "$1" | grep -Eq '(^|[;&|(])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*([^[:space:];&|]*/)?gh[[:space:]]+pr[[:space:]]+create([[:space:]]|$)' \
    && { echo "yes"; return 0; }
  echo "no"; return 1
}

# swn_extract_pr_url <text>
#   Echo the first GitHub pull-request URL found in <text> (gh pr create prints it
#   on stdout), or nothing. Anchored on the `/pull/<digits>` shape so a repo URL or
#   a compare URL is not mistaken for a PR URL. Empty output => no PR URL => the
#   hook makes no nudge (fail-open).
swn_extract_pr_url() {
  printf '%s' "$1" \
    | grep -oE 'https://github\.com/[^/[:space:]]+/[^/[:space:]]+/pull/[0-9]+' \
    | head -1
}

# swn_pr_num_from_url <url>
#   Echo the trailing PR number from a GitHub PR URL, or nothing.
swn_pr_num_from_url() {
  printf '%s' "$1" | grep -oE '[0-9]+$' | head -1
}

# swn_owner_in_scope <pr_url> <owners>
#   Echo "yes" iff the PR URL's owner is one of the space-separated <owners>.
#   Case-insensitive, because GitHub owner names are.
swn_owner_in_scope() {
  local owner list
  owner=$(printf '%s' "$1" | sed -nE 's#^https://github\.com/([^/]+)/.*#\1#p' | tr '[:upper:]' '[:lower:]')
  list=$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')
  [ -n "$owner" ] || { echo "no"; return 1; }
  case " $list " in *" $owner "*) echo "yes"; return 0 ;; esac
  echo "no"; return 1
}

# swn_build_context <pr_url> <pr_num>
#   Build the reminder text given back to the model.
swn_build_context() {
  local url="$1" num="$2"
  printf '%s' "PR #${num} is open (${url}). Unless the user asked for a PR only, start the CodeRabbit watcher now by running /eng:pr-watcher ${url}, and land the PR once CI is green and CodeRabbit's comments are handled. Do NOT ask the user how to land or offer land-now / watch-first / pause options. Only stop to ask if CI is red, there is a merge conflict, CodeRabbit raises a blocker you cannot resolve, a standing rule says this PR needs the user's okay, or the user said to pause. If CodeRabbit is rate-limited, stop watching: it will not review this HEAD, and nothing else has to stand in for it."
}

# swn_in_chain_repo <pr_url> <repos>
#   Echo "yes" iff the PR is in one of the space-separated <repos> (owner/name),
#   where the review chain reads every PR and Danny lands it.
swn_in_chain_repo() {
  local repo
  repo=$(printf '%s' "$1" | sed -nE 's#^https://github\.com/([^/]+/[^/]+)/pull/.*#\1#p')
  [ -n "$repo" ] || { echo "no"; return 1; }
  case " $2 " in *" $repo "*) echo "yes"; return 0 ;; esac
  echo "no"; return 1
}

# swn_build_chain_context <pr_url> <pr_num> <command>
#   The reminder for a PR in such a repo. <command> waits for the review; where it
#   is not installed, the reminder leaves it out.
swn_build_chain_context() {
  local url="$1" num="$2" cmd="$3"
  printf '%s' "PR #${num} is open (${url}). In this repo the review chain reads the PR and Danny lands it. Do not start the CodeRabbit watcher, and do not merge it yourself. Answer each review thread and resolve it."
  [ -x "$cmd" ] || return 0
  printf '%s' " Start this now with the Bash tool and run_in_background, and again after each push: ${cmd} ${url} . It ends when the reviews of this PR are in, which wakes you, and says what is open."
}

# swn_already_nudged <nudged_file_contents> <pr_url>
#   Dedupe check: echo "yes" iff <pr_url> already appears (as a whole line) in the
#   newline-separated <nudged_file_contents>, so the same PR is never nagged twice
#   (a re-run of `gh pr create` on an existing branch prints the same URL). An
#   empty url is "no" (nothing to match). Pure: the hook reads the file and passes
#   its contents.
swn_already_nudged() {
  local nudged="$1" url="$2"
  [ -n "$url" ] || { echo "no"; return 1; }
  printf '%s\n' "$nudged" | grep -Fxq "$url" && { echo "yes"; return 0; }
  echo "no"; return 1
}
