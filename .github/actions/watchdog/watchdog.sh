#!/usr/bin/env bash
# Watchdog: finds agent pull requests and tickets that stopped moving and
# restarts them once. Every step of the chain starts from a GitHub event
# (label, push, workflow_run). During GitHub incidents events get lost and
# do not come back; nothing else would ever notice.
#
# Rules, checked when nothing happened for STALE_MINUTES:
#   Pull requests by claude[bot] without "needs-human":
#     - draft                              -> needs-human (drafts never merge)
#     - merge conflicts with main          -> start the Conflicts workflow (a PR
#                                             with conflicts gets no CI at all)
#     - head commit without CI run         -> close and reopen the PR (new CI)
#     - CI failed without a failed step    -> re-run its failed jobs (the
#                                             runner died; Fix CI skips it)
#     - CI failed, no fix round followed   -> close and reopen the PR
#     - CI green, review never started     -> close and reopen the PR
#     - review run failed or was cancelled -> re-run its failed jobs
#     - anything else stuck                -> needs-human
#   Issues:
#     - "queued", every blocker closed and no "claude" ticket open
#                                          -> "claude" (the dispatcher missed it)
#     - "claude", no pull request ever     -> remove and add "claude" again
#   Jobs still in progress after DEAD_JOB_MINUTES (longer than any factory
#   job may run) lost their runner -> force-cancel the run. Such a job blocks
#   its concurrency group (e.g. the next Fix CI) until GitHub gives it up.
#   Closed pull requests keep no "needs-human" label.
#   Paused items (Claude usage limit, .github/actions/limit) are left alone by
#   the rules above; after their resume_after time the watchdog removes
#   "paused" and re-runs the failed jobs of the paused run.
#
# Each restart happens once per commit or issue (marker comment
# "<!-- watchdog key=... -->"); if the same thing is stuck again, a human
# gets it. Reopening and labeling use the factory app's token, because
# events caused by GITHUB_TOKEN start no workflows.
#
# Environment: REPO, GH_TOKEN (GITHUB_TOKEN with issues, pull-requests and
# actions write), APP_TOKEN (factory app), STALE_MINUTES, CI_WORKFLOW,
# DRY_RUN=true to only report.
set -euo pipefail

: "${REPO:?}" "${GH_TOKEN:?}" "${APP_TOKEN:?}"
STALE_MINUTES=${STALE_MINUTES:-90}
CI_WORKFLOW=${CI_WORKFLOW:-CI}
DRY_RUN=${DRY_RUN:-false}
# Longest timeout-minutes of a factory job is 60.
DEAD_JOB_MINUTES=${DEAD_JOB_MINUTES:-75}
STATUS_CONTEXT=agent-review

now=$(date +%s)
report=()

log() {
  echo "$*"
  report+=("$*")
}

minutes_since() {
  echo $(((now - $(date -d "$1" +%s)) / 60))
}

act() {
  if [[ $DRY_RUN == true ]]; then
    echo "  (dry run) $*" >&2
  else
    "$@"
  fi
}

marker() {
  printf '<!-- watchdog key=%s -->' "$1"
}

# True if the watchdog already acted on issue/PR $1 with key $2.
tried() {
  local count
  count=$(gh api --paginate "repos/$REPO/issues/$1/comments" \
    --jq "[.[] | select(.body | contains(\"$(marker "$2")\"))] | length" |
    awk '{s += $1} END {print s + 0}')
  ((count > 0))
}

comment() {
  act gh api "repos/$REPO/issues/$1/comments" -f body="$2" >/dev/null
}

add_label() {
  act gh api "repos/$REPO/issues/$1/labels" -f "labels[]=$2" >/dev/null
}

handover() {
  log "#$1: needs a human. $2"
  if [[ $DRY_RUN != true ]]; then
    gh label create needs-human -R "$REPO" --color d93f0b \
      --description "Automation gave up, a human has to look" 2>/dev/null || true
  fi
  add_label "$1" needs-human
  comment "$1" "**Watchdog:** $2 A human has to look: label \`needs-human\`."
}

# Restart $1 once with the command after the key and reason; hand over if
# the watchdog restarted it with the same key before.
restart() {
  local number=$1 key=$2 reason=$3
  shift 3
  if tried "$number" "$key"; then
    handover "$number" "$reason The watchdog restarted it once already, without success."
    return
  fi
  log "#$number: $reason Restarting it."
  comment "$number" "$(marker "$key")
**Watchdog:** $reason Restarting it once."
  act "$@"
}

reopen_pr() {
  GH_TOKEN=$APP_TOKEN gh pr close "$1" -R "$REPO" >/dev/null
  sleep 2
  GH_TOKEN=$APP_TOKEN gh pr reopen "$1" -R "$REPO" >/dev/null
}

start_conflicts() {
  gh workflow run conflicts.yml -R "$REPO"
}

rerun_failed() {
  gh run rerun "$1" -R "$REPO" --failed
}

# True when the run has failed jobs and none of them has a failed step: the
# runner died (crash, lost connection), the code was never judged.
phantom_failure() {
  [[ $(gh api "repos/$REPO/actions/runs/$1/jobs" --jq \
    '[.jobs[] | select(.conclusion == "failure")] | length > 0 and all(.[]; all(.steps[]; .conclusion != "failure"))') == true ]]
}

relabel() {
  GH_TOKEN=$APP_TOKEN gh issue edit "$1" -R "$REPO" --remove-label claude >/dev/null
  GH_TOKEN=$APP_TOKEN gh issue edit "$1" -R "$REPO" --add-label claude >/dev/null
}

check_pr() {
  local pr=$1 n sha runs ci status latest age conclusion state run_id run_conclusion
  n=$(jq -r .number <<<"$pr")
  sha=$(jq -r .headRefOid <<<"$pr")

  if jq -e 'any(.labels[]; .name == "needs-human")' <<<"$pr" >/dev/null; then
    echo "#$n: handed over to a human"
    return
  fi
  if jq -e 'any(.labels[]; .name == "paused")' <<<"$pr" >/dev/null; then
    echo "#$n: paused (usage limit)"
    return
  fi

  # Runs of this commit (CI, guard); review runs belong to main, they are
  # found through the agent-review status below.
  runs=$(gh api "repos/$REPO/actions/runs?head_sha=$sha&per_page=100" --jq '.workflow_runs')
  if jq -e 'any(.[]; .status != "completed")' <<<"$runs" >/dev/null; then
    echo "#$n: runs in progress"
    return
  fi
  ci=$(jq -c --arg w "$CI_WORKFLOW" \
    '[.[] | select(.name == $w and .event == "pull_request")] | sort_by(.created_at) | last' <<<"$runs")
  status=$(gh api "repos/$REPO/commits/$sha/statuses?per_page=100" \
    --jq "[.[] | select(.context == \"$STATUS_CONTEXT\")] | first")
  [[ -n $status ]] || status=null

  # Last sign of life: PR update (push, comment, label), CI run, review status.
  latest=$(jq -rn --argjson pr "$pr" --argjson ci "$ci" --argjson st "$status" \
    '[$pr.updatedAt, $ci.updated_at?, $st.updated_at?] | map(select(. != null)) | max')
  age=$(minutes_since "$latest")
  if ((age < STALE_MINUTES)); then
    echo "#$n: active $age min ago"
    return
  fi

  if [[ $(jq -r .isDraft <<<"$pr") == true ]]; then
    handover "$n" "The agent opened this pull request as a draft and nothing happened for $age min; drafts are never merged automatically."
    return
  fi

  # Before the CI rules: with conflicts GitHub starts no pull_request runs,
  # and reopening the PR would not change that.
  if [[ $(gh api "repos/$REPO/pulls/$n" --jq .mergeable) == false ]]; then
    if gh api "repos/$REPO/actions/workflows/conflicts.yml" >/dev/null 2>&1; then
      restart "$n" "conflict-$sha" "Commit \`${sha:0:7}\` conflicts with main, so no CI can run." start_conflicts
    else
      handover "$n" "Commit \`${sha:0:7}\` conflicts with main, so no CI can run, and the project has no Conflicts workflow (conflicts.yml) to resolve it."
    fi
    return
  fi

  if [[ $ci == null ]]; then
    restart "$n" "ci-$sha" "Commit \`${sha:0:7}\` has no CI run after $age min, probably a lost event." reopen_pr "$n"
    return
  fi
  conclusion=$(jq -r .conclusion <<<"$ci")
  if [[ $conclusion == failure ]] && phantom_failure "$(jq -r .id <<<"$ci")"; then
    restart "$n" "ci-$sha" "CI failed for \`${sha:0:7}\` without a failed step, so the runner died." rerun_failed "$(jq -r .id <<<"$ci")"
    return
  fi
  if [[ $conclusion != success ]]; then
    restart "$n" "ci-$sha" "CI ended with \`$conclusion\` for \`${sha:0:7}\`, but no fix followed for $age min." reopen_pr "$n"
    return
  fi

  state=$(jq -r '.state // empty' <<<"$status")
  if [[ -z $state ]]; then
    restart "$n" "ci-$sha" "CI passed for \`${sha:0:7}\`, but the review did not start for $age min." reopen_pr "$n"
    return
  fi
  if [[ $state == failure ]]; then
    handover "$n" "The review status of \`${sha:0:7}\` is \`failure\`."
    return
  fi

  run_id=$(jq -r '.target_url // ""' <<<"$status" | sed -n 's#.*/actions/runs/\([0-9][0-9]*\).*#\1#p')
  if [[ -z $run_id ]]; then
    restart "$n" "ci-$sha" "The review of \`${sha:0:7}\` is \`$state\` for $age min without a run to follow." reopen_pr "$n"
    return
  fi
  run_conclusion=$(gh api "repos/$REPO/actions/runs/$run_id" --jq '.conclusion // .status')
  case $run_conclusion in
    failure | cancelled | timed_out | startup_failure)
      restart "$n" "review-$sha" "The review run of \`${sha:0:7}\` ended with \`$run_conclusion\` (status \`$state\`)." rerun_failed "$run_id"
      ;;
    *)
      if [[ $state == success ]]; then
        handover "$n" "The review of \`${sha:0:7}\` has no findings, but the pull request was not merged for $age min."
      else
        handover "$n" "The review of \`${sha:0:7}\` is \`$state\` for $age min, but its run ended with \`$run_conclusion\`."
      fi
      ;;
  esac
}

# Sourcing the script (tests) only defines the functions.
[[ ${BASH_SOURCE[0]} == "$0" ]] || return 0

# A runner that dies (crash, deleted pod) leaves its job "in progress" on
# GitHub. Runs are listed first, then their jobs; one cancel per run.
echo "== Jobs of dead runners (in progress over $DEAD_JOB_MINUTES min)"
declare -A cancelled=()
while IFS=$'\t' read -r run name started; do
  [[ -n $run && -z ${cancelled[$run]:-} ]] || continue
  age=$(minutes_since "$started")
  ((age >= DEAD_JOB_MINUTES)) || continue
  cancelled[$run]=1
  log "Run $run: job \"$name\" is in progress for $age min, its runner is gone. Cancelling the run."
  act gh api -X POST "repos/$REPO/actions/runs/$run/force-cancel" >/dev/null || true
done < <(
  gh api "repos/$REPO/actions/runs?status=in_progress&per_page=100" --jq '.workflow_runs[].id' |
    while read -r id; do
      gh api "repos/$REPO/actions/runs/$id/jobs" \
        --jq ".jobs[] | select(.status == \"in_progress\" and .started_at != null) | [\"$id\", .name, .started_at] | @tsv"
    done
)

echo "== Agent pull requests (stale after $STALE_MINUTES min)"
while IFS= read -r pr; do
  [[ -n $pr ]] && check_pr "$pr"
done < <(gh pr list -R "$REPO" --state open --author app/claude --limit 100 \
  --json number,isDraft,headRefOid,labels,updatedAt --jq '.[] | tojson')

echo "== Queued issues"
# One ticket at a time, like dispatch.yml: start the oldest unblocked queued
# issue only when no open issue has "claude".
running=$(gh issue list -R "$REPO" --label claude --state open --json number --jq length)
while IFS= read -r n; do
  [[ -n $n ]] || continue
  if ((running > 0)); then
    echo "#$n: queued, another ticket is running"
    continue
  fi
  open=$(gh api "repos/$REPO/issues/$n/dependencies/blocked_by" --paginate \
    --jq '[.[] | select(.state == "open")] | length' | awk '{s += $1} END {print s + 0}')
  if ((open == 0)); then
    log "#$n: queued, but every blocker is closed and no ticket is running. Starting it."
    act env GH_TOKEN="$APP_TOKEN" gh issue edit "$n" -R "$REPO" --remove-label queued --add-label claude
    running=1
  else
    echo "#$n: blocked by $open open issue(s)"
  fi
done < <(gh issue list -R "$REPO" --label queued --state open --limit 200 --json number --jq 'sort_by(.number) | .[].number')

echo "== Tickets without a pull request"
branches=$(gh pr list -R "$REPO" --state all --limit 1000 --json headRefName --jq '.[].headRefName')
while IFS= read -r issue; do
  [[ -n $issue ]] || continue
  n=$(jq -r .number <<<"$issue")
  if jq -e 'any(.labels[]; .name == "queued" or .name == "needs-human" or .name == "idea" or .name == "paused")' <<<"$issue" >/dev/null; then
    continue
  fi
  if grep -Eq "(^|/)issue-$n-" <<<"$branches"; then
    continue
  fi
  age=$(minutes_since "$(jq -r .updatedAt <<<"$issue")")
  if ((age < STALE_MINUTES)); then
    echo "#$n: active $age min ago"
    continue
  fi
  restart "$n" "agent-$n" "This ticket is labeled \`claude\`, but no pull request exists and nothing happened for $age min." relabel "$n"
done < <(gh issue list -R "$REPO" --label claude --state open --limit 200 \
  --json number,labels,updatedAt --jq '.[] | tojson')

echo "== Paused by the usage limit"
while IFS= read -r n; do
  [[ -n $n ]] || continue
  marker=$(gh api --paginate "repos/$REPO/issues/$n/comments" \
    --jq '.[] | select(.body | startswith("<!-- paused ")) | .body | split("\n")[0]' | tail -n 1)
  run=$(sed -n 's/.*run=\([0-9][0-9]*\).*/\1/p' <<<"$marker")
  resume=$(sed -n 's/.*resume_after=\([0-9][0-9]*\).*/\1/p' <<<"$marker")
  if [[ -z $run || -z $resume ]]; then
    handover "$n" "This item is labeled \`paused\`, but the watchdog found no pause marker to resume it from."
    act gh api -X DELETE "repos/$REPO/issues/$n/labels/paused" >/dev/null
    continue
  fi
  if ((now < resume)); then
    echo "#$n: paused until $(date -u -d "@$resume" '+%H:%M UTC')"
    continue
  fi
  log "#$n: usage limit should be reset, resuming run $run."
  act gh api -X DELETE "repos/$REPO/issues/$n/labels/paused" >/dev/null
  if act gh run rerun "$run" -R "$REPO" --failed; then
    comment "$n" "**Watchdog:** Resuming after the usage limit: re-running the failed jobs of [run $run](https://github.com/$REPO/actions/runs/$run)."
  else
    handover "$n" "The watchdog could not re-run [run $run](https://github.com/$REPO/actions/runs/$run) after the usage limit."
  fi
done < <(gh api "search/issues?q=repo:$REPO+label:paused+state:open&per_page=100" --jq '.items[].number')

echo "== Closed pull requests with needs-human"
while IFS= read -r n; do
  [[ -n $n ]] || continue
  log "#$n: closed, removing \`needs-human\`."
  act gh pr edit "$n" -R "$REPO" --remove-label needs-human >/dev/null
done < <(gh pr list -R "$REPO" --state closed --label needs-human --limit 100 --json number --jq '.[].number')

if [[ -n ${GITHUB_STEP_SUMMARY:-} ]]; then
  {
    echo "## Watchdog$([[ $DRY_RUN == true ]] && echo ' (dry run)')"
    if ((${#report[@]} == 0)); then
      echo "Nothing stuck."
    else
      printf -- '- %s\n' "${report[@]}"
    fi
  } >>"$GITHUB_STEP_SUMMARY"
fi
