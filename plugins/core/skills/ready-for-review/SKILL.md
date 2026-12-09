---
name: ready-for-review
description: Final checks before pushing work for a pull request - local CI checks, coverage of the new code (the SonarQube quality gate) and a self-review with the pr-review rules, so CI, SonarQube and the automatic review pass on the first run. Use before opening a pull request, and before pushing a fix to one.
---

# Ready for review

Every failed check after the push costs a full round: a new agent run, a new
CI run and often a new review. In the factory 72 % of pull requests needed at
least one such round, mostly for missing test coverage (SonarQube) and review
findings. Catch both here, before you push.

Work through the steps in order. Repeat a step after every change you make
because of a later one.

## 1. Local checks

If the project has a `package.json`, run what CI runs and fix every failure:

```sh
pnpm lint && pnpm typecheck && pnpm test:coverage && pnpm build
```

## 2. Coverage of the new code

SonarQube fails the pull request when less than 80 % of the new and changed
lines and branches are covered by tests. Check it yourself (after
`pnpm test:coverage`), with the script in this skill's directory:

```sh
node <this skill's base directory>/scripts/new-code-coverage.mjs
```

It compares your branch (including uncommitted and untracked files) with
`origin/main`, prints the coverage of the new code and every changed file with
uncovered lines, and exits with 1 below 85 % (a margin over SonarQube's 80 %).
If it says there is no merge base, run it with `--base <commit your branch
started from>`.

Below 85 %: write tests for the listed lines until it passes.

- Test behavior, through the module's public functions or the rendered
  component, including error and empty cases. Never test private details just
  to color lines.
- "no test loads this file" means no test imports the file at all; SonarQube
  then counts all of its code as uncovered. Add a test for it, or move its
  logic into a tested module and keep the file thin.
- Never lower thresholds, add coverage exclusions or `istanbul ignore`
  comments to pass.

## 3. Self-review (before opening a pull request)

Load the `core:pr-review` skill and review your own change with it, exactly
as the automatic reviewer will: read the issue and its acceptance criteria,
then `git diff origin/main...HEAD` plus uncommitted changes, with the changed
files' context. Check every area of the skill.

- Fix every finding now, minor ones too: each one would cost a review round.
- An acceptance criterion that is not met is a finding: implement it.
- Do not write the review's JSON or post it anywhere; this review is only for
  you. Follow-ups are for the automatic review, not here.

Then commit, push and open (or update) the pull request as usual.

When you push a fix to an existing pull request (a CI fix or a review finding),
steps 1 and 2 are enough.
