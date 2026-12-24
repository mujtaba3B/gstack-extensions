#!/usr/bin/env bats
# Wiring-drift guard for the eng plugin's hooks.json: catches a wired script that is
# missing and a script added without wiring. The golden set also pins that no hook
# sits in front of a tool call, so nothing here can block a commit, PR or deploy.

setup() {
  HOOKS_DIR="$BATS_TEST_DIRNAME/.."
  HOOKS_JSON="$HOOKS_DIR/hooks.json"
}

tuples() {
  jq -r '
    .hooks | to_entries[] as $e
    | $e.value[] as $entry
    | $entry.hooks[]
    | [$e.key, ($entry.matcher // ""), (.command | split("/") | last)]
    | join("|")
  ' "$HOOKS_JSON" | sort
}

@test "hooks.json is valid JSON with a top-level hooks object" {
  run jq -e '.hooks | type == "object"' "$HOOKS_JSON"
  [ "$status" -eq 0 ]
}

@test "wiring matches the golden tuple set exactly" {
  expected='PostToolUse|Bash|ship-watch-nudge.sh'
  run tuples
  [ "$status" -eq 0 ]
  [ "$output" = "$expected" ]
}

@test "every wired command uses the quoted CLAUDE_PLUGIN_ROOT prefix" {
  run jq -r '.hooks[][].hooks[].command' "$HOOKS_JSON"
  [ "$status" -eq 0 ]
  while IFS= read -r cmd; do
    # case/esac, not `[[ ]]`: this sits inside a while loop, so a failing `[[ ]]`
    # here is a silent no-op under bats-core 1.13 and every command would pass.
    # Stays a GLOB match on the quoted prefix; assert_contains would accept the
    # prefix anywhere in the command, including after an injected `;`.
    case "$cmd" in "\"\${CLAUDE_PLUGIN_ROOT}\""/hooks/scripts/*) ;; *)
      echo "command does not start with the quoted plugin root: $cmd" >&2; false ;;
    esac
  done <<< "$output"
}

@test "every wired script exists in hooks/scripts and is executable" {
  run jq -r '.hooks[][].hooks[].command | split("/") | last' "$HOOKS_JSON"
  [ "$status" -eq 0 ]
  while IFS= read -r script; do
    [ -x "$HOOKS_DIR/scripts/$script" ]
  done <<< "$output"
}

@test "every event-shaped script in hooks/scripts is wired (no orphans)" {
  # Sourced libs (*-lib.sh) are exempt: they are not event hooks.
  wired=$(jq -r '.hooks[][].hooks[].command | split("/") | last' "$HOOKS_JSON")
  for f in "$HOOKS_DIR"/scripts/*.sh; do
    base=$(basename "$f")
    case "$base" in *-lib.sh) continue ;; esac
    grep -qx "$base" <<< "$wired"
  done
}
