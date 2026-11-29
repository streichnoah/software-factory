#!/usr/bin/env bash
# PreToolUse hook for Bash: blocks git operations that would bypass pull requests.
#
# Blocked:
#   - git push to main/master (explicit refspec, --all, --mirror, or a bare
#     push while the current branch is main/master)
#   - force pushes (--force, -f, +refspec); --force-with-lease stays allowed
#   - gh pr merge (merging happens through the owner or the review gate)
#
# This is a guard rail against mistakes, not a security boundary: shell
# commands can always be written in ways a pattern check does not see.
#
# Exit code 2 blocks the tool call; stderr is shown to Claude as the reason.

set -uo pipefail

input=$(cat)

if command -v jq >/dev/null 2>&1; then
  cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
  cwd=$(jq -r '.cwd // empty' <<<"$input")
else
  # Without jq, check the raw JSON; good enough to find the patterns below.
  cmd=$input
  cwd=""
fi

[[ -n $cmd ]] || exit 0

block() {
  printf 'Blocked by the software-factory core plugin: %s\n' "$1" >&2
  printf 'Work on a feature branch, push it, and open a pull request instead.\n' >&2
  exit 2
}

protected_ref() { [[ $1 =~ ^(refs/heads/)?(main|master)$ ]]; }

current_branch() {
  if [[ -n $cwd ]]; then
    git -C "$cwd" symbolic-ref --quiet --short HEAD 2>/dev/null
  else
    git symbolic-ref --quiet --short HEAD 2>/dev/null
  fi
}

check_push() {
  local -a words=("$@")
  local i=0 seen_push=0 word
  local -a positional=()

  # Skip everything up to and including "push" (handles "git -C dir push").
  for ((i = 0; i < ${#words[@]}; i++)); do
    if [[ ${words[i]} == push ]]; then
      seen_push=1
      i=$((i + 1))
      break
    fi
  done
  [[ $seen_push -eq 1 ]] || return 0

  for ((; i < ${#words[@]}; i++)); do
    word=${words[i]}
    case $word in
      --force-with-lease|--force-with-lease=*|--force-if-includes) ;;
      --force) block "force push is not allowed (use --force-with-lease on feature branches)" ;;
      --all|--mirror) block "git push $word would push main" ;;
      --*) ;;
      -*)
        # Short option cluster such as -f or -uf.
        [[ $word == *f* ]] && block "force push is not allowed (use --force-with-lease on feature branches)"
        ;;
      *) positional+=("$word") ;;
    esac
  done

  # positional[0] is the remote, the rest are refspecs.
  local refspec src dst
  for refspec in "${positional[@]:1}"; do
    [[ $refspec == +* ]] && block "force push via +refspec is not allowed"
    src=${refspec%%:*}
    dst=${refspec##*:}
    if protected_ref "$dst"; then
      block "pushing to ${dst#refs/heads/} is not allowed"
    fi
    if [[ $refspec != *:* && $src == HEAD ]] && protected_ref "$(current_branch)"; then
      block "pushing to $(current_branch) is not allowed"
    fi
  done

  if [[ ${#positional[@]} -le 1 ]]; then
    local branch
    branch=$(current_branch) || true
    if [[ -n $branch ]] && protected_ref "$branch"; then
      block "pushing while on $branch is not allowed"
    fi
  fi
}

# Split the command line into simple commands at ; & | and newlines.
segments=$(printf '%s\n' "$cmd" | sed -E 's/(\|\||&&|[;&|])/\n/g')

while IFS= read -r segment; do
  read -ra words <<<"$segment"
  [[ ${#words[@]} -gt 0 ]] || continue
  line=" ${words[*]} "

  if [[ $line =~ [[:space:]]gh[[:space:]](.*[[:space:]])?pr[[:space:]]+merge[[:space:]] ]]; then
    block "gh pr merge is not allowed; merging is done by the owner or the review gate"
  fi
  if [[ $line =~ [[:space:]]git[[:space:]] && $line =~ [[:space:]]push[[:space:]] ]]; then
    check_push "${words[@]}"
  fi
done <<<"$segments"

exit 0
