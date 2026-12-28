#!/bin/bash
# PostToolUse hook on Bash. When a `gh pr create` opens a PR in one of our repos,
# add a reminder so the main agent starts the CodeRabbit watcher instead of leaving
# the PR unwatched. Where the review chain and Danny handle a repo's PRs, the reminder
# says that instead.
#
# It NEVER blocks: the tool already ran, and nothing reads what this hook records.
# It either prints an additionalContext JSON object or prints nothing, and always
# exits 0. A hook cannot launch a foreground skill (/eng:pr-watcher runs in the main
# agent's own turn), so a reminder is the most it can do.
#
# Scope: PRs whose GitHub owner is in SHIP_WATCH_OWNERS (space-separated), so a PR to
# someone else's upstream gets no reminder. One reminder per PR URL.

set -u

OWNERS="${SHIP_WATCH_OWNERS:-mujtaba3B DxAngels Unbound-Clinicians Healthcare-Super-Connector Mu-5-Music}"
# Repos where the review chain reads the PRs and Danny lands them, and the command that waits for the review.
CHAIN_REPOS="${SHIP_WATCH_CHAIN_REPOS:-mujtaba3B/mutwo-tools}"
REVIEW_WAIT="${SHIP_WATCH_REVIEW_WAIT:-$HOME/.local/bin/mu-review-wait}"
NUDGED_FILE="${SHIP_WATCH_NUDGED_FILE:-$HOME/.claude/ship-watch-nudged}"

PAYLOAD=$(cat)
command -v jq >/dev/null 2>&1 || exit 0

[ "$(printf '%s' "$PAYLOAD" | jq -r '.tool_name // empty' 2>/dev/null)" = "Bash" ] || exit 0
CMD=$(printf '%s' "$PAYLOAD" | jq -r '.tool_input.command // empty' 2>/dev/null)
[ -n "$CMD" ] || exit 0

NLIB="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)/ship-watch-nudge-lib.sh"
[ -f "$NLIB" ] || exit 0
# shellcheck source=/dev/null
. "$NLIB"

# This runs on every Bash call, so anything but a create leaves here.
[ "$(swn_is_pr_create "$CMD")" = "yes" ] || exit 0

# gh prints the new PR's URL on stdout, which Claude Code passes under
# .tool_response.stdout. No URL means no PR was opened.
OUT=$(printf '%s' "$PAYLOAD" | jq -r '.tool_response | if type == "object" then (.stdout // "") else (. // "") end' 2>/dev/null)
PR_URL=$(swn_extract_pr_url "$OUT")
[ -n "$PR_URL" ] || exit 0
[ "$(swn_owner_in_scope "$PR_URL" "$OWNERS")" = "yes" ] || exit 0

NUDGED=$(cat "$NUDGED_FILE" 2>/dev/null || echo "")
[ "$(swn_already_nudged "$NUDGED" "$PR_URL")" = "yes" ] && exit 0

# Record it (temp file then mv), keeping the last 50 URLs.
tmp=$(mktemp "$NUDGED_FILE.XXXXXX" 2>/dev/null)
if [ -n "$tmp" ]; then
  { printf '%s\n' "$NUDGED"; printf '%s\n' "$PR_URL"; } | grep -v '^[[:space:]]*$' | tail -50 > "$tmp" 2>/dev/null \
    && mv -f "$tmp" "$NUDGED_FILE" 2>/dev/null || rm -f "$tmp" 2>/dev/null
fi

NUM=$(swn_pr_num_from_url "$PR_URL")
if [ "$(swn_in_chain_repo "$PR_URL" "$CHAIN_REPOS")" = "yes" ]; then
  TEXT=$(swn_build_chain_context "$PR_URL" "$NUM" "$REVIEW_WAIT")
else
  TEXT=$(swn_build_context "$PR_URL" "$NUM")
fi
jq -nc --arg c "$TEXT" \
  '{hookSpecificOutput:{hookEventName:"PostToolUse", additionalContext:$c}}'
exit 0
