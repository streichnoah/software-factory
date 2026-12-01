#!/usr/bin/env bash
# PreToolUse hook: keeps secrets away from Claude.
#
# Blocked:
#   - reading, editing or searching secret files: .env and .env.* (templates
#     like .env.example stay allowed), private keys (*.pem, *.key, id_rsa,
#     id_ed25519, ...), .netrc, credentials.json
#   - shell commands that name such a file (cat .env, source .env.local, ...)
#   - shell commands that dump the environment (env, printenv, export -p,
#     set) or expand secret-looking variables ($GH_TOKEN, ${API_KEY}, ...).
#     In CI the agent's environment holds GitHub and Claude tokens.
#
# This is a guard rail against mistakes and prompt injection, not a security
# boundary: shell commands can always be written in ways a pattern check
# does not see.
#
# Exit code 2 blocks the tool call; stderr is shown to Claude as the reason.

set -uo pipefail

input=$(cat)
command -v jq >/dev/null 2>&1 || exit 0

tool=$(jq -r '.tool_name // empty' <<<"$input")

block() {
  printf 'Blocked by the software-factory core plugin: %s\n' "$1" >&2
  printf 'Secrets stay out of the agent'"'"'s context. Use .env.example for documentation, and ask the owner if a secret is really needed.\n' >&2
  exit 2
}

# secret_name NAME -> 0 if the file name (no directory) looks like a secret.
secret_name() {
  local name=${1##*/}
  case $name in
    .env.example*|.env.sample*|.env.template*|.env.dist*) return 1 ;;
    .env|.env.*) return 0 ;;
    *.pem|*.key|*.p12|*.pfx) return 0 ;;
    id_rsa|id_dsa|id_ecdsa|id_ed25519) return 0 ;;
    .netrc|_netrc|credentials.json) return 0 ;;
  esac
  return 1
}

check_path() {
  [[ -n $1 ]] && secret_name "$1" && block "access to secret file '${1##*/}' is not allowed"
}

case $tool in
  Read|Edit|Write|MultiEdit)
    check_path "$(jq -r '.tool_input.file_path // empty' <<<"$input")"
    ;;
  NotebookEdit)
    check_path "$(jq -r '.tool_input.notebook_path // empty' <<<"$input")"
    ;;
  Grep|Glob)
    check_path "$(jq -r '.tool_input.path // empty' <<<"$input")"
    check_path "$(jq -r '.tool_input.glob // empty' <<<"$input")"
    check_path "$(jq -r '.tool_input.pattern // empty' <<<"$input" | sed 's#^\*\*/##')"
    ;;
  Bash)
    cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
    [[ -n $cmd ]] || exit 0

    # Secret-looking variable expansions: $GH_TOKEN, ${API_KEY}, $DB_PASSWORD ...
    if [[ $cmd =~ \$\{?[A-Za-z0-9_]*(TOKEN|SECRET|PASSWORD|PASSWD|API_KEY|PRIVATE_KEY|CREDENTIALS)[A-Za-z0-9_]*\}? ]]; then
      block "expanding ${BASH_REMATCH[0]} would expose a secret"
    fi

    # Split into simple commands at ; & | and newlines, then check each word.
    segments=$(printf '%s\n' "$cmd" | sed -E 's/(\|\||&&|[;&|()])/\n/g')
    while IFS= read -r segment; do
      read -ra words <<<"$segment"
      [[ ${#words[@]} -gt 0 ]] || continue

      # Skip leading variable assignments and wrappers to find the command.
      i=0
      while [[ $i -lt ${#words[@]} && ( ${words[i]} == *=* || ${words[i]} =~ ^(sudo|command|exec|time|nohup)$ ) ]]; do
        i=$((i + 1))
      done
      first=${words[i]:-}
      case $first in
        env|printenv) [[ $((i + 1)) -ge ${#words[@]} || $first == printenv ]] && block "'$first' would print the environment, which holds tokens" ;;
        set) [[ $((i + 1)) -ge ${#words[@]} ]] && block "'set' without arguments would print the environment, which holds tokens" ;;
        export|declare) [[ ${words[i + 1]:-} == -p || $((i + 1)) -ge ${#words[@]} ]] && block "'$first' would print the environment, which holds tokens" ;;
      esac

      for word in "${words[@]}"; do
        word=${word#[<>]}      # redirections like <.env
        word=${word//[\"\']/}  # quotes
        secret_name "$word" && block "access to secret file '${word##*/}' is not allowed"
      done
    done <<<"$segments"

    # /proc/*/environ holds the same tokens as env.
    [[ $cmd == */proc/*environ* ]] && block "reading a process environment would expose tokens"
    ;;
esac

exit 0
