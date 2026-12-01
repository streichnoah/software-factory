---
name: pr-review
description: Review a pull request or diff for security, UI/UX, performance and correctness, and rate its risk (low, medium, high) for merging without a human. Use when asked to review a pull request, a branch or a diff, or to assess the risk of a change.
---

# Pull request review

Review the change as a careful senior engineer who has to decide whether it
can be merged without a human looking at it. CI and SonarQube already passed:
do not repeat what linters, type checks, tests and the quality gate cover.
Look for what they cannot see.

## How to review

1. Read the pull request title and description, and the issue it closes.
   The change must do what the issue asks, and nothing unrelated.
2. Read the full diff (`git diff <base>...HEAD`), then open the changed files
   and their callers for context. Do not judge a hunk without its context.
3. Check each area below. Report only real, specific problems with a file and
   line, not style preferences or generic advice.

## Areas

**Security**
- Input from users, URLs, headers or the database is validated (e.g. with Zod) before use.
- No injection: no string-built SQL, shell commands or HTML; no `dangerouslySetInnerHTML` with untrusted data.
- Authentication and authorization are checked on the server for every new route or action, not only in the UI.
- No secrets, tokens or personal data in code, logs, error messages or client bundles.
- New dependencies are necessary, maintained and not typo-squatted.

**UI/UX**
- Loading, empty and error states exist and make sense.
- Accessible: labels for inputs, buttons for actions, keyboard reachable, sufficient contrast, meaningful alt texts.
- Destructive actions are clearly labeled and hard to trigger by accident.
- Layout works on small screens.

**Performance**
- No N+1 queries, unbounded lists or missing pagination.
- No unnecessary client components, large client bundles or blocking work on the request path.
- Caching and revalidation are correct for data that changes.

**Correctness**
- Edge cases: empty input, missing records, concurrent changes, time zones.
- Error handling returns the right status codes and does not swallow errors.
- Tests check behavior, not implementation details, and cover the failure paths.

## Risk

Rate the whole pull request:

- **high**: always when it touches authentication or authorization,
  database migrations or schema, CI/CD workflows (`.github/`), dependencies
  (`package.json`, lockfiles), secrets handling, or deletes data. Also high
  when any finding is `critical`.
- **medium**: any `major` finding, or behavior changes that tests do not cover well.
- **low**: small, well-tested changes with only `minor` findings or none.

When unsure between two levels, pick the higher one.

## Findings

Each finding has:
- `severity`: `critical` (must not be merged), `major` (should be fixed before merging), `minor` (worth fixing, not blocking)
- `area`: `security`, `ui-ux`, `performance` or `correctness`
- `file` and `line` in the new version of the file
- `message`: what is wrong, why it matters and how to fix it, in one to three sentences

An empty list of findings is a valid result. Do not invent findings to look thorough.
