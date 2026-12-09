#!/usr/bin/env bash
# new-project.sh - create a new project from the software-factory template.
#
# Creates a GitHub repository from the template, clones it into the current
# directory, installs the factory plugins, adds the CI workflow for the stack
# and lets Claude scaffold the project.
# Every step detects work that is already done, so after a failure you can run
# the same command again and it continues where it stopped.

set -Eeuo pipefail

TEMPLATE_REPO="${FACTORY_TEMPLATE_REPO:-streichnoah/project-template}"
MARKETPLACE_NAME="${FACTORY_MARKETPLACE_NAME:-software-factory}"
MARKETPLACE_REPO="${FACTORY_MARKETPLACE_REPO:-streichnoah/software-factory}"
# Factory GitHub App: labels set by its token start other workflows.
# The client ID is public; the private key never leaves the local file.
APP_CLIENT_ID="${FACTORY_APP_CLIENT_ID:-Iv23liaYpnmuwBN3Q3K0}"
APP_KEY_FILE="${FACTORY_APP_KEY_FILE:-$HOME/.config/factory/factory-bot.pem}"
APP_SLUG="${FACTORY_APP_SLUG:-streichnoah-factory-bot}"
# If APP_KEY_FILE does not exist: the newest key as GitHub names the download
# (<app>.<date>.private-key.pem) in this directory.
APP_KEY_DIR="${FACTORY_APP_KEY_DIR:-$HOME/.secrets}"
# GitOps repository that Argo CD syncs. The project's deploy job writes the
# new image tag there with its own deploy key. Empty: skip the deploy step.
GITOPS_REPO="${FACTORY_GITOPS_REPO-streichnoah/k3s-cluster}"
# Read-only GHCR token (classic, scope read:packages) for the cluster's pull
# secret. Read from this file if it exists, otherwise asked for (hidden).
GHCR_TOKEN_FILE="${FACTORY_GHCR_TOKEN_FILE:-$HOME/.config/factory/ghcr-pull-token}"

NAME=""
DESCRIPTION=""
STACK=""
VISIBILITY=""
WEB=""
DEPLOY=""
ASSUME_YES=0

OWNER=""
DIR=""
REPO_EXISTS=0
KEY_DIR=""
GITOPS_DIR=""

TOTAL_STEPS=16
CURRENT_STEP=0
CURRENT_LABEL="argument parsing"

# ---------------------------------------------------------------- output

if [[ -t 2 && -z "${NO_COLOR:-}" ]]; then
  BOLD=$'\e[1m' DIM=$'\e[2m' RED=$'\e[31m' GREEN=$'\e[32m' YELLOW=$'\e[33m' RESET=$'\e[0m'
else
  BOLD="" DIM="" RED="" GREEN="" YELLOW="" RESET=""
fi

info() { printf '%s\n' "$*" >&2; }
step() {
  CURRENT_STEP=$((CURRENT_STEP + 1))
  CURRENT_LABEL=$1
  printf '\n%s[%d/%d] %s%s\n' "$BOLD" "$CURRENT_STEP" "$TOTAL_STEPS" "$1" "$RESET" >&2
}
ok()     { printf '      %sdone%s     %s\n' "$GREEN" "$RESET" "${1:-}" >&2; }
skip()   { printf '      %sskipped%s  %s\n' "$DIM" "$RESET" "${1:-}" >&2; }
warn()   { printf '      %swarning%s  %s\n' "$YELLOW" "$RESET" "$*" >&2; }
detail() { printf '      %s%s%s\n' "$DIM" "$*" "$RESET" >&2; }
indent() { sed 's/^/      /' >&2; }
die()    { printf '\n%serror:%s %s\n' "$RED" "$RESET" "$*" >&2; exit 1; }

on_error() {
  local code=$?
  # The trap is inherited by subshells; report only once, from the main shell.
  [[ $BASH_SUBSHELL -gt 0 ]] && return
  printf '\n%sfailed%s in step %d/%d (%s), exit code %d.\n' \
    "$RED" "$RESET" "$CURRENT_STEP" "$TOTAL_STEPS" "$CURRENT_LABEL" "$code" >&2
  printf 'Fix the cause and run the same command again from the same directory.\n' >&2
  printf 'Finished steps are detected and skipped.\n' >&2
}
trap on_error ERR
# Never leave a generated private key or a temporary clone behind, also not
# after a failure.
cleanup() {
  [[ -n $KEY_DIR && -d $KEY_DIR ]] && rm -rf -- "$KEY_DIR"
  [[ -n $GITOPS_DIR && -d $GITOPS_DIR ]] && rm -rf -- "$GITOPS_DIR"
  return 0
}
trap cleanup EXIT

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] [name]

Create a GitHub repository from the project template, clone it into the
current directory, install the factory plugins and scaffold the project
with Claude.

Options:
  -n, --name NAME          Repository name: lowercase letters, digits, hyphens
  -d, --description TEXT   What the project should become
  -s, --stack TEXT         Language and stack, e.g. "go" or "typescript, react"
      --public             Create a public repository
      --private            Create a private repository
      --web / --no-web     Web app with a user interface: enable the plugin
                           web@software-factory (default: guessed from the stack)
      --deploy / --no-deploy
                           Release images and deploy them to the cluster through
                           the GitOps repository (default: asked, yes with -y)
  -y, --yes                Never prompt: fail on missing values, commit without asking
  -h, --help               Show this help

Missing values are asked for interactively.

Environment:
  FACTORY_TEMPLATE_REPO     template repository  (default: $TEMPLATE_REPO)
  FACTORY_MARKETPLACE_NAME  marketplace name     (default: $MARKETPLACE_NAME)
  FACTORY_MARKETPLACE_REPO  marketplace repo     (default: $MARKETPLACE_REPO)
  FACTORY_APP_CLIENT_ID     factory app client ID (default: $APP_CLIENT_ID)
  FACTORY_APP_KEY_FILE      factory app key file  (default: $APP_KEY_FILE)
  FACTORY_APP_KEY_DIR       fallback for the key: newest $APP_SLUG.*.private-key.pem
                            in this directory   (default: $APP_KEY_DIR)
  FACTORY_APP_SLUG          factory app name      (default: $APP_SLUG)
  FACTORY_GITOPS_REPO       GitOps repository     (default: $GITOPS_REPO, empty: no deploy)
  FACTORY_GHCR_TOKEN_FILE   GHCR read token file  (default: $GHCR_TOKEN_FILE, else asked)
  NO_COLOR                  disable colored output
EOF
}

# ---------------------------------------------------------------- input

interactive() { [[ $ASSUME_YES -eq 0 && -t 0 ]]; }

valid_name() { [[ $1 =~ ^[a-z0-9]+(-[a-z0-9]+)*$ && ${#1} -le 100 ]]; }

# ask VAR "Question" [default]
ask() {
  local var=$1 question=$2 default=${3:-} answer=""
  [[ -n ${!var} ]] && return 0
  if ! interactive; then
    if [[ -n $default ]]; then
      printf -v "$var" '%s' "$default"
      return 0
    fi
    die "missing value: $question. Pass it as an option, see --help."
  fi
  while [[ -z $answer ]]; do
    if [[ -n $default ]]; then
      read -rp "$question [$default]: " answer || die "input closed"
      answer=${answer:-$default}
    else
      read -rp "$question: " answer || die "input closed"
    fi
  done
  printf -v "$var" '%s' "$answer"
}

# confirm "Question" y|n  -> returns 0 for yes
confirm() {
  local question=$1 default=${2:-n} answer hint
  [[ $ASSUME_YES -eq 1 ]] && return 0
  if [[ ! -t 0 ]]; then [[ $default == y ]]; return; fi
  [[ $default == y ]] && hint="Y/n" || hint="y/N"
  read -rp "      $question [$hint]: " answer || die "input closed"
  answer=${answer:-$default}
  [[ ${answer,,} == y || ${answer,,} == yes ]]
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case $1 in
      -n|--name)        [[ $# -ge 2 ]] || die "$1 needs a value"; NAME=$2; shift 2 ;;
      -d|--description) [[ $# -ge 2 ]] || die "$1 needs a value"; DESCRIPTION=$2; shift 2 ;;
      -s|--stack)       [[ $# -ge 2 ]] || die "$1 needs a value"; STACK=$2; shift 2 ;;
      --public)         VISIBILITY=public; shift ;;
      --private)        VISIBILITY=private; shift ;;
      --web)            WEB=yes; shift ;;
      --no-web)         WEB=no; shift ;;
      --deploy)         DEPLOY=yes; shift ;;
      --no-deploy)      DEPLOY=no; shift ;;
      -y|--yes)         ASSUME_YES=1; shift ;;
      -h|--help)        usage; exit 0 ;;
      -*)               die "unknown option: $1 (see --help)" ;;
      *)                [[ -z $NAME ]] || die "unexpected argument: $1"; NAME=$1; shift ;;
    esac
  done
}

collect_input() {
  while true; do
    ask NAME "Repository name"
    valid_name "$NAME" && break
    interactive || die "invalid name '$NAME': use lowercase letters, digits and single hyphens"
    info "Invalid name. Use lowercase letters, digits and single hyphens, e.g. my-api."
    NAME=""
  done

  ask DESCRIPTION "What should the project become"
  ask STACK "Language and stack"

  while true; do
    ask VISIBILITY "Visibility (public/private)" "private"
    [[ $VISIBILITY == public || $VISIBILITY == private ]] && break
    interactive || die "invalid visibility '$VISIBILITY': use public or private"
    VISIBILITY=""
  done

  DIR="$PWD/$NAME"
}

# ---------------------------------------------------------------- helpers

origin_matches() {
  local url
  url=$(git -C "$DIR" remote get-url origin 2>/dev/null) || return 1
  url=${url%.git}
  [[ $url == */"$OWNER/$NAME" || $url == *:"$OWNER/$NAME" ]]
}

marketplace_known() {
  claude plugin marketplace list --json \
    | jq -e --arg n "$MARKETPLACE_NAME" 'any(.[]; .name == $n)' >/dev/null
}

# The factory has reusable CI, release and deploy workflows for Node.js
# (pnpm) only; other stacks need their own ci.yml.
node_stack() {
  [[ ${STACK,,} =~ (^|[^a-z.])(typescript|javascript|node|nodejs|node\.js|next|nextjs|next\.js|react|vue|svelte|astro|ts|js|pnpm)([^a-z]|$) ]]
}

# decide_deploy -> sets DEPLOY to yes or no, asks once
decide_deploy() {
  [[ -n $DEPLOY ]] && return 0
  if [[ -z $GITOPS_REPO ]]; then
    DEPLOY=no
  elif confirm "Deploy this project to the cluster? (release to GHCR, deploy key for $GITOPS_REPO)" y; then
    DEPLOY=yes
  else
    DEPLOY=no
  fi
}

plugin_installed_here() {
  claude plugin list --json \
    | jq -e --arg id "$1" --arg path "$DIR" \
        'any(.[]; .id == $id and .projectPath == $path)' >/dev/null
}

# app_key_file -> prints the factory app key to use, or nothing
app_key_file() {
  if [[ -r $APP_KEY_FILE ]]; then
    printf '%s\n' "$APP_KEY_FILE"
    return
  fi
  # Dates in the file names (YYYY-MM-DD) sort chronologically.
  local newest
  newest=$(find "$APP_KEY_DIR" -maxdepth 1 -name "$APP_SLUG.*.private-key.pem" -readable 2>/dev/null | sort | tail -n 1)
  [[ -n $newest ]] && printf '%s\n' "$newest"
  return 0
}

# ---------------------------------------------------------------- steps

preflight() {
  step "Preflight checks"

  local cmd
  for cmd in git gh claude jq; do
    command -v "$cmd" >/dev/null || die "'$cmd' not found in PATH"
  done
  gh auth status >/dev/null 2>&1 || die "gh is not logged in. Run: gh auth login"
  OWNER=$(gh api user --jq .login)

  [[ $(gh repo view "$TEMPLATE_REPO" --json isTemplate --jq .isTemplate 2>/dev/null) == true ]] \
    || die "template '$TEMPLATE_REPO' not found or not marked as template"

  if gh repo view "$OWNER/$NAME" >/dev/null 2>&1; then
    REPO_EXISTS=1
    # Only ever continue on repositories that were generated from the template,
    # never on unrelated ones (e.g. the factory itself).
    local source
    source=$(gh repo view "$OWNER/$NAME" --json templateRepository \
      --jq '.templateRepository | if . then "\(.owner.login)/\(.name)" else "" end')
    [[ $source == "$TEMPLATE_REPO" ]] \
      || die "$OWNER/$NAME already exists and was not created from $TEMPLATE_REPO"
  fi

  if [[ -e $DIR ]]; then
    [[ -d $DIR/.git ]] || die "'$DIR' exists and is not a git repository"
    origin_matches || die "'$DIR' exists but its origin is not $OWNER/$NAME"
    [[ $REPO_EXISTS -eq 1 ]] || die "'$DIR' exists but the GitHub repository does not"
    ok "resuming: $OWNER/$NAME and $DIR already exist"
    return
  fi

  if [[ $REPO_EXISTS -eq 1 ]]; then
    if [[ $ASSUME_YES -eq 1 ]]; then
      die "$OWNER/$NAME already exists. To resume, run from the directory that contains its clone."
    fi
    confirm "$OWNER/$NAME already exists. Clone it and continue?" n \
      || die "aborted, nothing changed"
  fi
  ok "$OWNER/$NAME -> $DIR"
}

create_repo() {
  step "Create repository"
  if [[ $REPO_EXISTS -eq 1 ]]; then
    skip "$OWNER/$NAME exists"
    return
  fi
  local short_desc
  short_desc=$(printf '%s' "$DESCRIPTION" | tr '\n' ' ' | cut -c1-300)
  gh repo create "$OWNER/$NAME" --template "$TEMPLATE_REPO" "--$VISIBILITY" \
    --description "$short_desc" >/dev/null
  ok "https://github.com/$OWNER/$NAME ($VISIBILITY)"
}

clone_repo() {
  step "Clone repository"
  if [[ -d $DIR/.git ]]; then
    skip "$DIR exists"
    return
  fi
  # GitHub copies the template asynchronously, so the first clones can be empty.
  local attempt
  for attempt in {1..15}; do
    if gh repo clone "$OWNER/$NAME" "$DIR" -- --quiet 2>/dev/null \
        && [[ -f $DIR/.claude/settings.json ]]; then
      ok "$DIR"
      return
    fi
    [[ -d $DIR ]] && rm -rf -- "$DIR"
    detail "repository not ready yet, retrying ($attempt/15)"
    sleep 2
  done
  die "could not clone $OWNER/$NAME with the template content"
}

ensure_marketplace() {
  step "Marketplace $MARKETPLACE_NAME"
  if marketplace_known; then
    claude plugin marketplace update "$MARKETPLACE_NAME" >/dev/null
    ok "updated to latest"
  else
    claude plugin marketplace add "$MARKETPLACE_REPO" >/dev/null
    ok "added from $MARKETPLACE_REPO"
  fi
}

# Web apps get the web plugin (interface guidelines, shared design). It is
# enabled in the project's settings, so local sessions and the CI agent
# (which reads enabledPlugins) both load it.
stack_plugins() {
  step "Stack plugins"
  local settings=$DIR/.claude/settings.json plugin="web@$MARKETPLACE_NAME" default=n

  if jq -e --arg p "$plugin" '.enabledPlugins[$p] == true' "$settings" >/dev/null; then
    skip "$plugin already enabled"
    return
  fi
  if [[ -z $WEB ]]; then
    [[ ${STACK,,} =~ (next|react|vue|svelte|astro|web|frontend|html|tailwind) ]] && default=y
    if [[ $ASSUME_YES -eq 1 || ! -t 0 ]]; then
      WEB=$([[ $default == y ]] && echo yes || echo no)
    elif confirm "Is this a web app with a user interface? (enables $plugin)" "$default"; then
      WEB=yes
    else
      WEB=no
    fi
  fi
  if [[ $WEB != yes ]]; then
    skip "not a web app"
    return
  fi
  local tmp
  tmp=$(mktemp)
  jq --arg p "$plugin" '.enabledPlugins[$p] = true' "$settings" >"$tmp" && mv "$tmp" "$settings"
  ok "$plugin enabled"
}

# The template only reaches a project when it is created. A project from an
# older template (resumed run) gets the callers that were added since, e.g.
# watchdog.yml; existing files are never changed. Part of the bootstrap
# commit, like ci.yml: changes to .github/ cannot come through the pipeline.
template_workflows() {
  step "Template workflows"
  local names name added=0
  names=$(gh api "repos/$TEMPLATE_REPO/contents/.github/workflows" \
    --jq '.[] | select(.type == "file" and (.name | test("\\.ya?ml$"))) | .name')
  mkdir -p "$DIR/.github/workflows"
  while IFS= read -r name; do
    [[ -n $name ]] || continue
    [[ -e $DIR/.github/workflows/$name ]] && continue
    gh api "repos/$TEMPLATE_REPO/contents/.github/workflows/$name" \
      -H 'Accept: application/vnd.github.raw+json' >"$DIR/.github/workflows/$name"
    ok "added .github/workflows/$name from $TEMPLATE_REPO"
    added=$((added + 1))
  done <<<"$names"
  [[ $added -gt 0 ]] || skip "all template workflows present"
}

# Without ci.yml no CI runs, so no review and no merge: the pipeline starts
# with "CI completed" (workflow_run on the workflow named CI). It cannot come
# through an issue either: changes to .github/ always go to a human and the
# factory app may not merge them. So it is part of the bootstrap commit.
ci_workflow() {
  step "CI workflow"
  local file=$DIR/.github/workflows/ci.yml

  if [[ -f $file ]]; then
    skip ".github/workflows/ci.yml exists"
    return
  fi
  if ! node_stack; then
    warn "no factory CI for the stack '$STACK'. Add .github/workflows/ci.yml named \"CI\" yourself,"
    detail "or agent PRs are never reviewed and merged (review and fix-ci start when CI completes)."
    return
  fi
  decide_deploy

  mkdir -p "$(dirname "$file")"
  cat >"$file" <<'EOF'
name: CI

on:
  pull_request:
  push:
    branches: [main]

concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: true

permissions:
  contents: read

jobs:
  # Lint, typecheck, tests with coverage, build; SonarQube Cloud if the
  # secret SONAR_TOKEN is set.
  ci:
    uses: streichnoah/software-factory/.github/workflows/ci-node.yml@main
    secrets:
      SONAR_TOKEN: ${{ secrets.SONAR_TOKEN }}
EOF
  if [[ $DEPLOY == yes ]]; then
    cat >>"$file" <<EOF

  # Green main: image to GHCR (skipped until there is a Dockerfile) ...
  release:
    needs: ci
    if: github.event_name == 'push' && github.ref == 'refs/heads/main'
    permissions:
      contents: read
      packages: write
    uses: streichnoah/software-factory/.github/workflows/release-node.yml@main

  # ... and its tag into the GitOps repository, Argo CD rolls it out.
  deploy:
    needs: release
    uses: streichnoah/software-factory/.github/workflows/deploy.yml@main
    with:
      image: \${{ needs.release.outputs.image }}
      tag: \${{ needs.release.outputs.tag }}
      gitops-repository: $GITOPS_REPO
    secrets:
      K3S_CLUSTER_DEPLOY_KEY: \${{ secrets.K3S_CLUSTER_DEPLOY_KEY }}
EOF
    ok "ci.yml with CI, release and deploy"
  else
    ok "ci.yml with CI only"
  fi
}

install_plugins() {
  step "Install plugins"
  local settings=$DIR/.claude/settings.json plugins plugin before
  before=$(<"$settings")
  plugins=$(jq -r '.enabledPlugins // {} | to_entries[] | select(.value == true) | .key' "$settings")
  if [[ -z $plugins ]]; then
    skip "no plugins enabled in .claude/settings.json"
    return
  fi
  while IFS= read -r plugin; do
    if plugin_installed_here "$plugin"; then
      skip "$plugin already installed"
      continue
    fi
    (cd "$DIR" && claude plugin install "$plugin" --scope project >/dev/null)
    ok "$plugin"
  done <<<"$plugins"

  if [[ $(<"$settings") != "$before" ]]; then
    warn ".claude/settings.json was changed by the installer, review it before committing"
  fi
}

kickoff() {
  step "Kickoff with Claude"
  if [[ -f $DIR/CLAUDE.md ]]; then
    skip "CLAUDE.md exists"
    return
  fi
  detail "Claude is scaffolding the project, this can take a few minutes"

  local prompt output contract=""
  if [[ -f $DIR/.github/workflows/ci.yml ]] && node_stack; then
    contract=$(cat <<'EOF'

CI contract: .github/workflows/ci.yml calls the factory's Node CI. Write it
into CLAUDE.md (section "CI and release") so every agent follows it:
- pnpm with the version in package.json "packageManager", Node version in .nvmrc
- package.json scripts: lint, typecheck, test:coverage (writes coverage/lcov.info), build
- tests named *.test.ts(x) or *.spec.ts(x)
- a Dockerfile in the repository root following the core:container-image
  skill; until it exists, release and deploy are skipped
EOF
)
    if [[ $DEPLOY == yes ]]; then
      contract+=$(cat <<'EOF'


Runtime contract: the app runs as a container in the cluster, which is
already set up for it. Write it into CLAUDE.md (section "Runtime"):
- Next.js standalone build, port 3000, user 1000
- read-only root filesystem; writable only /app/data (persistent volume)
  and /app/.next/cache
- DATABASE_PATH (env): file for persistent app data, e.g. SQLite; in the
  cluster /app/data/<name>.db. Locally and in tests a path of its own or
  in-memory. Never keep data that must survive only in memory.
- SESSION_SECRET (env, random, set in the cluster): key for signing session
  cookies or tokens
- exactly one instance; migrate the schema on start (versioned, idempotent)
EOF
)
    fi
  fi
  prompt=$(cat <<EOF
Use the project-kickoff skill to scaffold this repository.

Project name: $NAME
Stack: $STACK

Description:
$DESCRIPTION
$contract
EOF
)
  output=$(cd "$DIR" && claude -p "$prompt" \
    --permission-mode acceptEdits \
    --allowedTools "Skill" "Read" "Write" "Edit" "Glob" "Grep" \
      "Bash(mkdir *)" "Bash(touch *)" "Bash(ls *)" \
    --disallowedTools "Bash(git commit *)" "Bash(git push *)")

  [[ -f $DIR/CLAUDE.md ]] || {
    printf '%s\n' "$output" | indent
    die "kickoff finished without creating CLAUDE.md"
  }
  printf '%s\n' "$output" | indent
  ok "project scaffolded"
}

commit_and_push() {
  step "Commit and push"
  local status
  status=$(git -C "$DIR" status --porcelain)

  if [[ -n $status ]]; then
    git -C "$DIR" status --short | indent
    if ! confirm "Commit these changes and push them to main?" y; then
      skip "not committed. Review, then commit and push yourself:"
      detail "cd $DIR && git add -A && git commit && git push"
      return
    fi
    git -C "$DIR" add -A
    git -C "$DIR" commit --quiet -F - <<'EOF'
chore: scaffold project with project-kickoff

Generate CLAUDE.md, README.md, .gitignore and the initial folder
layout from the project description, and add the CI workflow and any
factory workflows missing from the template copy.

Factory-Bootstrap: true
Co-Authored-By: Claude <noreply@anthropic.com>
EOF
    ok "committed $(git -C "$DIR" log -1 --format=%h)"
  else
    skip "nothing to commit"
  fi

  if [[ $(git -C "$DIR" rev-list --count '@{u}..HEAD') -gt 0 ]]; then
    git -C "$DIR" push --quiet
    ok "pushed to origin/main"
  else
    skip "nothing to push"
  fi
}

branch_protection() {
  step "Branch protection"
  skip "not available for private repos on GitHub Free; the main guard workflow from the template reports direct pushes"
}

issue_automation() {
  step "Issue automation (labels, secrets, apps)"
  local repo="$OWNER/$NAME" label name color desc key

  # idea: intake input; claude: start the agent; queued: waits for blockers.
  # "bug" (bugfix/ prefix) is one of GitHub's default labels.
  for label in "idea|0e8a16|Idea to refine into issues" \
               "claude|7057ff|Implement with the Claude agent" \
               "queued|fbca04|Waiting for blocking issues"; do
    IFS='|' read -r name color desc <<<"$label"
    if gh label list -R "$repo" --json name --jq '.[].name' | grep -qxF "$name"; then
      skip "label '$name' exists"
    else
      gh label create "$name" -R "$repo" --color "$color" --description "$desc" >/dev/null
      ok "label '$name'"
    fi
  done

  local secrets
  secrets=$(gh secret list -R "$repo" --json name --jq '.[].name')

  # The token is typed into gh's hidden prompt, never passed through this script.
  if grep -qxF CLAUDE_CODE_OAUTH_TOKEN <<<"$secrets"; then
    skip "secret CLAUDE_CODE_OAUTH_TOKEN exists"
  elif interactive && confirm "Set secret CLAUDE_CODE_OAUTH_TOKEN now? (token from 'claude setup-token')" y; then
    gh secret set CLAUDE_CODE_OAUTH_TOKEN -R "$repo"
    ok "secret CLAUDE_CODE_OAUTH_TOKEN"
  else
    warn "secret CLAUDE_CODE_OAUTH_TOKEN missing, the agent cannot run. Set it with:"
    detail "gh secret set CLAUDE_CODE_OAUTH_TOKEN -R $repo"
  fi

  # SonarQube Cloud is optional: ci-node.yml skips the scan without a token.
  if grep -qxF SONAR_TOKEN <<<"$secrets"; then
    skip "secret SONAR_TOKEN exists"
  elif [[ -f $DIR/.github/workflows/ci.yml ]] && interactive && {
      detail "SonarQube Cloud: import $repo at https://sonarcloud.io/projects/create,"
      detail "choose 'With GitHub Actions' (Automatic Analysis off), then copy the token."
      confirm "Set secret SONAR_TOKEN now?" y
    }; then
    gh secret set SONAR_TOKEN -R "$repo"
    ok "secret SONAR_TOKEN"
  else
    skip "no SONAR_TOKEN, CI runs without SonarQube Cloud. Add it later with:"
    detail "gh secret set SONAR_TOKEN -R $repo"
  fi

  if gh variable list -R "$repo" --json name --jq '.[].name' | grep -qxF FACTORY_APP_CLIENT_ID; then
    skip "variable FACTORY_APP_CLIENT_ID exists"
  else
    gh variable set FACTORY_APP_CLIENT_ID -R "$repo" --body "$APP_CLIENT_ID"
    ok "variable FACTORY_APP_CLIENT_ID"
  fi

  if grep -qxF FACTORY_APP_PRIVATE_KEY <<<"$secrets"; then
    skip "secret FACTORY_APP_PRIVATE_KEY exists"
  elif key=$(app_key_file) && [[ -n $key ]]; then
    gh secret set FACTORY_APP_PRIVATE_KEY -R "$repo" <"$key"
    ok "secret FACTORY_APP_PRIVATE_KEY from $key"
  else
    warn "factory app key not found at $APP_KEY_FILE or $APP_KEY_DIR/$APP_SLUG.*.private-key.pem,"
    detail "intake, dispatch, merge and the watchdog cannot run. Set it with:"
    detail "gh secret set FACTORY_APP_PRIVATE_KEY -R $repo < /path/to/key.pem"
  fi

  # A user token cannot see app installations, so these are only reminders.
  warn "add $repo to both GitHub App installations:"
  detail "Claude (agent PRs trigger CI):     https://github.com/apps/claude/installations/new"
  detail "$APP_SLUG (intake, dispatch): https://github.com/apps/$APP_SLUG/installations/new"
}

deploy_access() {
  step "Deploy access (GitOps repository)"
  local repo="$OWNER/$NAME" title="$NAME deploy (write)" old_ids id

  if [[ -z $GITOPS_REPO ]]; then
    skip "FACTORY_GITOPS_REPO is empty"
    return
  fi
  if gh secret list -R "$repo" --json name --jq '.[].name' | grep -qxF K3S_CLUSTER_DEPLOY_KEY; then
    skip "secret K3S_CLUSTER_DEPLOY_KEY exists"
    return
  fi
  decide_deploy
  if [[ $DEPLOY != yes ]]; then
    skip "not deployed. Run the script again with --deploy to add the key later."
    return
  fi
  command -v ssh-keygen >/dev/null || die "'ssh-keygen' not found in PATH"
  gh repo view "$GITOPS_REPO" >/dev/null 2>&1 || die "GitOps repository '$GITOPS_REPO' not found"

  # A key with this title but no secret is left over from an aborted run.
  # Its private half is gone, so it is useless: replace it.
  old_ids=$(gh repo deploy-key list -R "$GITOPS_REPO" --json id,title \
    | jq -r --arg t "$title" '.[] | select(.title == $t) | .id')
  for id in $old_ids; do
    gh repo deploy-key delete "$id" -R "$GITOPS_REPO"
    detail "removed stale deploy key '$title' ($id)"
  done

  # The private key goes straight from a temporary file into the secret;
  # the EXIT trap deletes it in every case.
  KEY_DIR=$(mktemp -d)
  ssh-keygen -q -t ed25519 -N "" -C "$title" -f "$KEY_DIR/key"
  gh repo deploy-key add "$KEY_DIR/key.pub" --allow-write --title "$title" -R "$GITOPS_REPO" >/dev/null
  gh secret set K3S_CLUSTER_DEPLOY_KEY -R "$repo" <"$KEY_DIR/key"
  rm -rf -- "$KEY_DIR"
  KEY_DIR=""
  ok "deploy key '$title' on $GITOPS_REPO, secret K3S_CLUSTER_DEPLOY_KEY in $repo"
}

# The app folder in the GitOps repository, from its template
# templates/factory-app/ (placeholders __APP__, __OWNER__, __IMAGE__), plus
# apps/<name>.yaml for Argo CD and two sealed secrets: the pull secret
# ghcr-pull and <name>-env with a random SESSION_SECRET. The template gives
# every app the same runtime contract (volume /app/data, DATABASE_PATH,
# SESSION_SECRET), so a later feature with data needs no infrastructure work. The
# template lives in the GitOps repository, so domain and network details stay
# out of the factory. Pushed straight to its main branch; Argo CD syncs it.
cluster_app() {
  step "Cluster app (GitOps repository)"
  local app=$NAME image tpl token="" f base attempt

  if [[ $DEPLOY != yes ]]; then
    skip "not deployed"
    return
  fi
  for f in kubectl kubeseal; do
    if ! command -v "$f" >/dev/null; then
      warn "'$f' not found: create $NAME/ in $GITOPS_REPO by hand, then run the script again"
      return
    fi
  done
  if ! kubeseal --fetch-cert >/dev/null 2>&1; then
    warn "kubeseal cannot reach the cluster (kubectl context '$(kubectl config current-context 2>/dev/null)')."
    detail "Fix the connection and run the script again; this step is resumed."
    return
  fi

  GITOPS_DIR=$(mktemp -d)
  gh repo clone "$GITOPS_REPO" "$GITOPS_DIR/repo" -- --quiet --depth 1
  if [[ -e $GITOPS_DIR/repo/$app ]]; then
    skip "$app/ exists in $GITOPS_REPO"
    return
  fi
  tpl=$GITOPS_DIR/repo/templates/factory-app
  if [[ ! -f $tpl/_application.yaml ]]; then
    warn "$GITOPS_REPO has no templates/factory-app/: create $app/ by hand"
    return
  fi

  if [[ -r $GHCR_TOKEN_FILE ]]; then
    token=$(<"$GHCR_TOKEN_FILE")
  elif interactive; then
    detail "The cluster pulls the private image with a classic token, scope read:packages only:"
    detail "https://github.com/settings/tokens/new?scopes=read:packages&description=ghcr-pull"
    detail "(save it in $GHCR_TOKEN_FILE to skip this question next time)"
    read -rsp "      GHCR read token (hidden): " token || die "input closed"
    printf '\n' >&2
  fi
  if [[ -z $token ]]; then
    warn "no GHCR read token: put it in $GHCR_TOKEN_FILE and run the script again"
    return
  fi

  image="ghcr.io/${OWNER,,}/${NAME,,}"
  mkdir "$GITOPS_DIR/repo/$app"
  for f in "$tpl"/*.yaml; do
    base=${f##*/}
    [[ $base == _application.yaml ]] && continue
    sed -e "s|__APP__|$app|g" -e "s|__OWNER__|$OWNER|g" -e "s|__IMAGE__|$image|g" \
      "$f" >"$GITOPS_DIR/repo/$app/$base"
  done
  sed -e "s|__APP__|$app|g" -e "s|__OWNER__|$OWNER|g" -e "s|__IMAGE__|$image|g" \
    "$tpl/_application.yaml" >"$GITOPS_DIR/repo/apps/$app.yaml"

  # The token goes through the environment and pipes only, never argv.
  GHCR_USER=$OWNER GHCR_TOKEN=$token jq -n '{auths: {"ghcr.io": {
      username: env.GHCR_USER, password: env.GHCR_TOKEN,
      auth: ("\(env.GHCR_USER):\(env.GHCR_TOKEN)" | @base64)}}}' \
    | kubectl create secret generic ghcr-pull -n "$app" --dry-run=client -o yaml \
        --type=kubernetes.io/dockerconfigjson --from-file=.dockerconfigjson=/dev/stdin \
    | kubeseal --format yaml >"$GITOPS_DIR/repo/$app/ghcr-pull.sealed.yaml"
  token=""

  # Random session key; it never appears anywhere unsealed.
  head -c 48 /dev/urandom | base64 -w0 \
    | kubectl create secret generic "$app-env" -n "$app" --dry-run=client -o yaml \
        --from-file=SESSION_SECRET=/dev/stdin \
    | kubeseal --format yaml >"$GITOPS_DIR/repo/$app/$app-env.sealed.yaml"

  # Fail here, not in Argo CD, if the result does not render.
  kubectl kustomize "$GITOPS_DIR/repo/$app" >/dev/null

  git -C "$GITOPS_DIR/repo" add -A
  git -C "$GITOPS_DIR/repo" commit --quiet -m "$app: add app from the software factory" \
    -m "Source: https://github.com/$OWNER/$NAME"
  for attempt in 1 2 3; do
    if git -C "$GITOPS_DIR/repo" pull --quiet --rebase && git -C "$GITOPS_DIR/repo" push --quiet; then
      ok "$app/ and apps/$app.yaml in $GITOPS_REPO (volume, secrets), Argo CD syncs it; the pod waits for the first image"
      return
    fi
    detail "push failed (attempt $attempt/3), retrying"
    sleep 3
  done
  die "could not push to $GITOPS_REPO"
}

# Private projects run their jobs on the self-hosted runners in the cluster:
# GitHub-hosted minutes of private repositories are limited, public
# repositories get them free. Adds arc-runners/repos/<name>.json to the GitOps
# repository (an Argo CD ApplicationSet creates the runner scale sets
# "<name>-factory" and "<name>-factory-docker" for every file there) and points
# the project's jobs at them with the repository variables FACTORY_RUNNER and
# FACTORY_DOCKER_RUNNER (runs-on must be the scale set's name). Without them
# every job runs on ubuntu-latest.
self_hosted_runners() {
  step "Self-hosted runners"
  local repo="$OWNER/$NAME" dir file attempt visibility

  if [[ -z $GITOPS_REPO ]]; then
    skip "no GitOps repository"
    return
  fi
  visibility=$(gh repo view "$repo" --json visibility --jq '.visibility | ascii_downcase')
  if [[ $visibility == public ]]; then
    skip "public repository: GitHub-hosted runners are free"
    return
  fi
  if gh variable list -R "$repo" --json name --jq '.[].name' | grep -qxF FACTORY_RUNNER; then
    skip "FACTORY_RUNNER is set"
    return
  fi

  [[ -n $GITOPS_DIR ]] || GITOPS_DIR=$(mktemp -d)
  dir=$GITOPS_DIR/runners
  gh repo clone "$GITOPS_REPO" "$dir" -- --quiet --depth 1
  if [[ ! -d $dir/arc-runners/repos ]]; then
    warn "$GITOPS_REPO has no arc-runners/repos/: the project keeps GitHub-hosted runners"
    return
  fi
  file=arc-runners/repos/$NAME.json
  if [[ ! -f $dir/$file ]]; then
    jq -n --arg owner "$OWNER" --arg repo "$NAME" '{owner: $owner, repo: $repo}' >"$dir/$file"
    git -C "$dir" add "$file"
    git -C "$dir" commit --quiet -m "arc-runners: add runner scale sets for $NAME" \
      -m "Source: https://github.com/$repo"
    for attempt in 1 2 3; do
      if git -C "$dir" pull --quiet --rebase && git -C "$dir" push --quiet; then
        break
      fi
      [[ $attempt -eq 3 ]] && die "could not push to $GITOPS_REPO"
      detail "push failed (attempt $attempt/3), retrying"
      sleep 3
    done
  fi

  gh variable set FACTORY_RUNNER -R "$repo" --body "$NAME-factory"
  gh variable set FACTORY_DOCKER_RUNNER -R "$repo" --body "$NAME-factory-docker"
  ok "$file in $GITOPS_REPO, jobs run on the scale sets $NAME-factory and $NAME-factory-docker"
  detail "The runner app must be installed on $repo (all repositories), see arc-runners/README.md in $GITOPS_REPO."
  detail "Back to GitHub-hosted runners: gh variable delete FACTORY_RUNNER -R $repo (and FACTORY_DOCKER_RUNNER)"
}

# A dry run of the watchdog needs the factory app's key, its client ID and
# its installation on the repository, the same as intake, dispatch and merge.
# A user token cannot see app installations, so this run is the check.
verify_factory_app() {
  step "Check the factory app (watchdog dry run)"
  local repo="$OWNER/$NAME" started id conclusion attempt

  if [[ ! -f $DIR/.github/workflows/watchdog.yml ]]; then
    skip "no watchdog workflow in the project"
    return
  fi
  if ! gh secret list -R "$repo" --json name --jq '.[].name' | grep -qxF FACTORY_APP_PRIVATE_KEY; then
    warn "secret FACTORY_APP_PRIVATE_KEY missing, nothing to check yet"
    return
  fi
  if interactive && ! confirm "Is $APP_SLUG installed on $repo? Check with a watchdog dry run now?" y; then
    skip "not checked. Later: gh workflow run watchdog.yml -R $repo -f dry-run=true"
    return
  fi

  started=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  # Right after the push GitHub may not know the workflow yet.
  for attempt in {1..10}; do
    gh workflow run watchdog.yml -R "$repo" -f dry-run=true >/dev/null 2>&1 && break
    [[ $attempt -eq 10 ]] && { warn "could not start the watchdog workflow"; return; }
    sleep 3
  done
  for attempt in {1..20}; do
    id=$(gh run list -R "$repo" --workflow watchdog.yml --event workflow_dispatch --limit 5 \
      --json databaseId,createdAt --jq "[.[] | select(.createdAt >= \"$started\")][0].databaseId // empty")
    [[ -n $id ]] && break
    sleep 3
  done
  [[ -n $id ]] || { warn "watchdog run did not show up; check the Actions tab of $repo"; return; }

  detail "https://github.com/$repo/actions/runs/$id"
  gh run watch "$id" -R "$repo" --interval 5 >/dev/null 2>&1 || true
  conclusion=$(gh run view "$id" -R "$repo" --json conclusion --jq .conclusion)
  if [[ $conclusion == success ]]; then
    ok "factory app works on $repo"
  else
    warn "watchdog dry run ended with '$conclusion'. Usually $APP_SLUG is not installed on $repo:"
    detail "https://github.com/apps/$APP_SLUG/installations/new"
    detail "then: gh workflow run watchdog.yml -R $repo -f dry-run=true"
  fi
}

summary() {
  printf '\n%sProject ready%s\n' "$BOLD" "$RESET" >&2
  printf '  Repository  https://github.com/%s/%s\n' "$OWNER" "$NAME" >&2
  printf '  Local       %s\n' "$DIR" >&2
  printf '\n  Next: cd %s && claude\n' "$NAME" >&2
}

# ---------------------------------------------------------------- main

main() {
  parse_args "$@"
  collect_input
  preflight
  create_repo
  clone_repo
  ensure_marketplace
  stack_plugins
  template_workflows
  ci_workflow
  install_plugins
  kickoff
  commit_and_push
  branch_protection
  issue_automation
  deploy_access
  cluster_app
  verify_factory_app
  self_hosted_runners
  summary
}

main "$@"
