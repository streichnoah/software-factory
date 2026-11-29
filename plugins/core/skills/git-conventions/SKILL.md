---
name: git-conventions
description: Commit message, branch naming and pull request title conventions (Conventional Commits 1.0.0, Conventional Branch 1.1.0). Use when creating a commit, writing or reviewing a commit message, creating or naming a git branch, or writing a pull request title.
---

# Git conventions

All commit messages, branch names and PR titles are in English.

## Commit messages

Format:

```
<type>(<scope>)!: <description>

<body>

<footer>
```

- `type` (required), one of:
  `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`
- `scope` (optional): lowercase noun for the affected area, e.g. `auth`, `api`, `deps`. Omit it rather than invent a vague one.
- `description`: imperative mood ("add", not "added"/"adds"), starts lowercase, no trailing period. Whole header line max 72 characters.
- `body` (optional): explain WHAT changed and WHY, not how. Separate from the header with one blank line. Wrap at 72 characters.
- Breaking change: add `!` before the colon AND a footer `BREAKING CHANGE: <what breaks and how to migrate>`.
- Issue reference: if the work belongs to a GitHub issue, add a footer `Closes #<number>`.
- Keep trailers added by tooling (e.g. `Co-Authored-By:`) at the very end.
- One logical change per commit. If the description needs "and", split the commit.

### Examples

Good:
```
feat(auth): add password reset via email
```
```
fix: prevent crash when config file is empty

The parser returned nil for empty files and the caller
dereferenced it without a check.

Closes #42
```
```
refactor(api)!: rename /users endpoint to /accounts

BREAKING CHANGE: clients must call /accounts instead of /users.
```

Bad:
- `Added login page.` (no type, past tense, capitalized, trailing period)
- `feat: Add Login Page` (description starts uppercase)
- `fix: stuff` (says nothing)
- `feat(auth): add reset and refactor session handling` (two changes in one commit)
- `update: change readme` (`update` is not an allowed type; use `docs`)

## Branch names

Format: `<type>/<description>`

- `type`, one of:
  - `feature/`: new functionality (commit type `feat`)
  - `bugfix/`: non-urgent fix (commit type `fix`)
  - `hotfix/`: urgent fix for production
  - `release/`: release preparation, e.g. `release/v1.2.0`
  - `chore/`: everything else (deps, docs, CI, refactoring)
  Use these full forms, not the aliases `feat/` or `fix/`.
- `description`: lowercase `a-z`, digits and hyphens only. Dots only in version numbers. No spaces, underscores, uppercase, or consecutive/leading/trailing hyphens.
- If a GitHub issue exists, start the description with `issue-<number>-`.
- Short: 2 to 5 words after the issue number.
- Never commit directly to `main`. Always work on a branch.

### Examples

Good: `feature/issue-12-password-reset`, `bugfix/empty-config-crash`, `hotfix/issue-40-token-leak`, `release/v1.2.0`, `chore/update-dependencies`

Bad: `Feature/Password-Reset` (uppercase), `fix/empty_config` (alias + underscore), `feature/new--login` (double hyphen), `my-branch` (no type), `feature/implement-the-new-password-reset-flow-for-users` (too long)

## Pull request titles

Use the same format as a commit header (`<type>(<scope>): <description>`), because the PR title becomes the commit message when squash-merging.
