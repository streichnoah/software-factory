# software-factory

A [Claude Code plugin marketplace](https://code.claude.com/docs/en/plugin-marketplaces)
with the shared skills, conventions and (later) agents, hooks and reusable
GitHub workflows I use across my projects.

## Plugins

| Plugin | Description |
|---|---|
| `core` | Base plugin for every project. Skills: `git-conventions` (Conventional Commits 1.0.0, Conventional Branch 1.1.0, PR titles), `project-kickoff` (scaffolds a new project from a description), `pr-review` (security, UI/UX, performance and correctness review: blocking findings, follow-ups only for acceptance criteria that do not fit the ticket, risk rating), `issue-intake` (turns an idea into issues with acceptance criteria and dependencies), `container-image` (Dockerfile and .dockerignore conventions for the release workflow), `ready-for-review` (before a push: local checks, coverage of the new code with `scripts/new-code-coverage.mjs` against SonarQube's gate, and a self-review with `pr-review`, so CI and the review pass on the first run). Hooks: `guard-git` blocks pushes to main/master, force pushes (`--force-with-lease` allowed) and `gh pr merge`; `guard-secrets` keeps `.env` files (templates like `.env.example` allowed), private keys and the environment's tokens out of Claude's context. |
| `web` | For web apps with a user interface; `new-project.sh` enables it for web stacks (`--web`/`--no-web`). Skills: `app-design` (the shared look of all apps: Apple app style, floating Liquid Glass tab bar and sidebar, one tint per app, tokens and component recipes for Next.js + Tailwind 4), `web-design-guidelines` (Vercel's Web Interface Guidelines: accessibility, focus, forms, motion, performance; copied unchanged), `logo-design` (logos, app icons and favicons; from kaankiziltug/logo-design-skill without its library of third-party logos), `pwa` (manifest, icons, service worker, offline page; only when an issue asks for it). Each copied skill has a `SOURCE.md`. |

## Stacks

Projects use a small set of fixed stacks, so CI, skills and review rules only
have to be built once per stack and agents work with known conventions.

### Web apps

| Layer | Choice | Why |
|---|---|---|
| Language | TypeScript, `strict` | Type errors are the fastest feedback for agents |
| Framework | Next.js (App Router), `output: 'standalone'` | Most training data, settled conventions, self-hostable as a Docker image |
| UI | Tailwind CSS + shadcn/ui | Components live as code in the repo |
| Database | PostgreSQL + Drizzle ORM | Schema as TypeScript, typed queries |
| Validation | Zod | One schema for forms, API and types |
| Unit tests | Vitest, coverage as `lcov` for SonarQube | |
| E2E tests | Playwright | Agents can verify the UI themselves |
| Lint | ESLint (Next.js preset) | |
| Package manager | pnpm | Strict, fast, lockfile in CI |
| Quality gate | SonarQube Cloud ("Sonar way": no new issues, coverage on new code) | |

## Reusable workflows

| Workflow | For | Jobs |
|---|---|---|
| `ci-node.yml` | Web apps (Node, pnpm) | lint + typecheck, test with coverage, build, SonarQube Cloud quality gate (skipped without `SONAR_TOKEN`). Skips everything until `package.json` exists and does not enforce the gate on a branch's first analysis, so a fresh project's `main` stays green |
| `release-node.yml` | Web apps (Node, pnpm) | After green CI on `main`: builds `./Dockerfile` and pushes `ghcr.io/<owner>/<repo>:<commit-sha>`; skipped (and deploy with it) until the project has a Dockerfile |
| `deploy.yml` | Apps running in the cluster | After release: writes the new image tag into `<app>/kustomization.yaml` of the GitOps repository (`streichnoah/k3s-cluster`), Argo CD rolls it out |
| `guard-main.yml` | Every project (included in the template) | Reports commits pushed to `main` without a merged pull request as an issue labeled `guard` |
| `fix-ci.yml` | Every project (included in the template) | When CI fails on a PR opened by the agent, Claude fixes it on the PR branch; after 2 attempts the PR gets the label `needs-human` |
| `review.yml` | Every project (included in the template) | When CI passes on a PR opened by the agent, Claude reviews it with `core:pr-review`. Findings are fixed in a loop until a review has none (max. 2 rounds, then `needs-human`; reviewer model Sonnet by default); a follow-up is only an acceptance criterion that cannot be met within the ticket; it becomes an issue labeled `follow-up` and `claude`, so the agent implements it (input `implement-follow-ups`). A PR that implements a follow-up creates no follow-ups, so the chain ends after one step; new minor points in re-reviews are notes in the comment, not issues. With zero findings the PR is squash-merged by the factory app, unless it changes `.github/`, `.claude/` or secrets, which always go to the owner (env templates like `.env.example` merge normally) |
| `intake.yml` | Every project (included in the template) | Refines an issue labeled `idea` with `core:issue-intake`: clarifying questions as comments, then one or more issues with acceptance criteria as sub-issues of the idea, with "blocked by" dependencies. Few, large tickets; one ticket per repository runs at a time: the first free one gets `claude`, all others `queued` |
| `dispatch.yml` | Every project (included in the template) | When an issue closes and no other ticket is running, starts the oldest `queued` issue whose blockers are all closed (label `claude`) |
| `agent.yml` | Every project (included in the template) | Claude implements issues labeled `claude` (and answers `@claude` comments), following `core:git-conventions`, checks its work with `core:ready-for-review` (coverage of the new code, self-review) and opens the pull request itself |
| `conflicts.yml` | Every project (included in the template) | After CI on `main` (every merge): finds open agent PRs that now conflict with `main` (they get no CI, review or fix round) and resolves each with `resolve-conflicts.yml`: Claude merges `main` into the branch and resolves the conflicts, the push runs CI and the review again; after 2 attempts against the same `main` (or 6 in all) `needs-human`. `review.yml` uses the same workflow for PRs that conflict when they are ready to merge |
| `watchdog.yml` | Every project (included in the template) | Hourly: restarts agent PRs and tickets that stopped moving after lost GitHub events (no CI on the head commit, merge conflicts (starts `conflicts.yml`), review never started or died, `queued` ticket whose blockers are closed, `claude` ticket without a PR), once each, then hands them over with `needs-human`; agent drafts go to the owner; closed PRs lose `needs-human`; items `paused` by the Claude usage limit (`.github/actions/limit`) are resumed after the reset by re-running their failed jobs |

Call them from the project's `.github/workflows/ci.yml`. `new-project.sh`
writes this file for Node stacks (release and deploy only with `--deploy`):

```yaml
jobs:
  ci:
    uses: streichnoah/software-factory/.github/workflows/ci-node.yml@main
    secrets:
      SONAR_TOKEN: ${{ secrets.SONAR_TOKEN }}

  release:
    needs: ci
    if: github.event_name == 'push' && github.ref == 'refs/heads/main'
    permissions:
      contents: read
      packages: write
    uses: streichnoah/software-factory/.github/workflows/release-node.yml@main

  deploy:
    needs: release
    uses: streichnoah/software-factory/.github/workflows/deploy.yml@main
    with:
      image: ${{ needs.release.outputs.image }}
      tag: ${{ needs.release.outputs.tag }}
    secrets:
      K3S_CLUSTER_DEPLOY_KEY: ${{ secrets.K3S_CLUSTER_DEPLOY_KEY }}
```

The conventions a project must follow are documented at the top of each
workflow file.

The Claude workflows load the factory plugins the project enables in
`.claude/settings.json` (`enabledPlugins`), through the composite action
`.github/actions/plugins`. Locally and in CI, Claude works with the same
plugins; `core` is always loaded, plugins from other marketplaces never.

### Runners

Every job runs on `ubuntu-latest` unless the project sets repository
variables:

| Variable | Used by | Value for the cluster runners |
|---|---|---|
| `FACTORY_RUNNER` | every job except the release | `<repo>-factory` |
| `FACTORY_DOCKER_RUNNER` | `release-node.yml` (needs a Docker daemon) | `<repo>-factory-docker` |

The values are the names of runner scale sets (Actions Runner Controller) in
the k3s cluster, one pair per repository (`runs-on` must be the scale set's
name, GitHub does not match extra scale set labels), defined in `streichnoah/k3s-cluster`
under `arc-runners/`. Only the release gets Docker, so the Claude jobs never
see a Docker socket. `new-project.sh` registers private projects there and
sets both variables; public projects stay on GitHub-hosted runners, which are
free for them. Deleting the variables switches a project back.

The runner image (`runner/Dockerfile`: the official runner image plus `gh`,
build tools, `zip`, `xz`) is built by `runner-image.yml` as
`ghcr.io/streichnoah/factory-runner:<tree hash of runner/>`.

## Usage

### Create a new project

Run from the directory the project should be cloned into:

```sh
/path/to/software-factory/scripts/new-project.sh
```

It asks for name, description, stack and visibility (or takes them as
options, see `--help`), creates the repository from
[project-template](https://github.com/streichnoah/project-template),
installs the plugins, writes `.github/workflows/ci.yml` for Node stacks and
lets Claude scaffold the project (the CI contract goes into its CLAUDE.md).
Without `ci.yml` no agent PR is ever reviewed or merged, and it cannot come
through an issue, because `.github/` changes always go to the owner. Finally
it creates the labels `idea`, `claude` and `queued`, offers to set the
secrets `CLAUDE_CODE_OAUTH_TOKEN` (from `claude setup-token`) and
`SONAR_TOKEN` (optional), and with `--deploy` creates the deploy key for
the GitOps repository and pushes the app there: `<name>/` from the GitOps
repository's own template `templates/factory-app/` (placeholders `__APP__`,
`__OWNER__`, `__IMAGE__`), `apps/<name>.yaml` for Argo CD and two secrets
sealed with `kubeseal`: the pull secret `ghcr-pull` from a read-only GHCR
token (`~/.config/factory/ghcr-pull-token` or asked for) and `<name>-env`
with a random `SESSION_SECRET`. Domain and network details stay in the
GitOps repository.

Every deployed app gets the same runtime contract, also apps without data,
so a later feature never needs infrastructure work. The kickoff writes it
into the project's CLAUDE.md:

- Next.js standalone, port 3000, user 1000, read-only root filesystem
- persistent volume at `/app/data`, `DATABASE_PATH=/app/data/<name>.db`
- `SESSION_SECRET` (random) for session cookies or tokens
- exactly one instance (strategy `Recreate`), schema migrated on start

Intake, dispatch and auto-merge use a GitHub App of your own (the "factory app",
permissions: contents, issues and pull requests read/write, no webhook),
because labels set with `GITHUB_TOKEN` do not start other workflows. The
script sets its client ID as variable `FACTORY_APP_CLIENT_ID` and its key
from `~/.config/factory/factory-bot.pem` as secret `FACTORY_APP_PRIVATE_KEY`.

The agent also needs the [Claude GitHub App](https://github.com/apps/claude)
on the repository. Its token is what makes the agent's pull requests and
pushes trigger CI. The script cannot check app installations, so add the
repository to both apps yourself (or give them access to all repositories).

For projects deployed to the cluster, the script creates a deploy key with
write access to the GitOps repository (`FACTORY_GITOPS_REPO`, default
`streichnoah/k3s-cluster`) and stores its private half as secret
`K3S_CLUSTER_DEPLOY_KEY`. The deploy job uses it to write the new image tag.
One key per project, so each can be revoked on its own; the private key
never stays on disk.

### Install on your machine

```sh
claude plugin marketplace add streichnoah/software-factory
claude plugin install core@software-factory
```

### Enable for a project

Projects created from the template already contain this. For other
projects, add it to `.claude/settings.json` and commit it:

```json
{
  "extraKnownMarketplaces": {
    "software-factory": {
      "source": { "source": "github", "repo": "streichnoah/software-factory" }
    }
  },
  "enabledPlugins": {
    "core@software-factory": true
  }
}
```

Claude Code registers the marketplace on the first interactive start in a
trusted folder, but does not install plugins. Run this once per clone:

```sh
claude plugin install core@software-factory --scope project
```

## Development

Validate before committing:

```sh
claude plugin validate .
claude plugin validate plugins/core
```

## License

[MIT](LICENSE)
