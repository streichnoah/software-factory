---
name: pr-review
description: Review a pull request or diff for security, UI/UX, performance and correctness, list every finding that must be fixed in the pull request, name follow-ups only for acceptance criteria that cannot be met within the ticket, and rate its risk. Use when asked to review a pull request, a branch or a diff, or to assess the risk of a change.
---

# Pull request review

Review the change as a careful senior engineer who has to decide whether it
can be merged without a human looking at it. CI and SonarQube already passed:
do not repeat what linters, type checks, tests and the quality gate cover.
Look for what they cannot see.

## How to review

1. Read the pull request title and description, and the issue it closes.
   The change must do what the issue asks, and nothing unrelated. If the
   issue has a list of acceptance criteria, check each one against the code
   and the tests; every criterion that is not met is a finding.
2. Read the full diff (`git diff <base>...HEAD`), then open the changed files
   and their callers for context. Do not judge a hunk without its context.
3. Check each area below. Report only real, specific problems with a file and
   line, not style preferences or generic advice.

The pull request is merged automatically once a review has no findings left;
the agent fixes every finding in a loop. So:

- A **finding** is something that can and should be fixed **in this pull
  request**. Every finding blocks the merge until it is fixed, minor ones too.
- A **follow-up** exists only when an acceptance criterion of the issue
  cannot be met completely within the scope of this ticket, e.g. it needs a
  change in another system or work that another ticket has to do first. Name
  the criterion and what is missing. Follow-ups become separate issues that
  an agent implements, and they do not block the merge. Never report the
  same concern as both.
- Everything else is **neither** a finding nor a follow-up: improvements
  outside the issue's scope, nice-to-haves, project-wide gaps, manual checks
  ("verify in a production build", "check visually"), more tests than the
  criteria ask for. If such a point really matters, mention it in one
  sentence in the summary. When in doubt, no follow-up.
- Do not report again what a previous review already accepted as a follow-up.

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
- If the `app-design` and `web-design-guidelines` skills are available (web plugin), check UI changes against them: a deviation from the shared design is a `ui-ux` finding.

**Performance**
- No N+1 queries, unbounded lists or missing pagination.
- No unnecessary client components, large client bundles or blocking work on the request path.
- Caching and revalidation are correct for data that changes.

**Correctness**
- Edge cases: empty input, missing records, concurrent changes, time zones.
- Error handling returns the right status codes and does not swallow errors.
- Tests check behavior, not implementation details, and cover the failure paths.

## Risk

Rate how much damage the change could do if it had a bug the review missed.
The rating is information for the owner; it does not decide the merge.

- **high**: touches authentication or authorization, database migrations or
  schema, CI/CD workflows (`.github/`), dependencies (`package.json`,
  lockfiles), secrets handling, or deletes data.
- **medium**: changes behavior users rely on, or shared code with many callers.
- **low**: small, local, well-tested changes.

When unsure between two levels, pick the higher one.

## Findings

Each finding has:
- `severity`: how bad it would be to ship: `critical` (data loss, security hole, broken feature), `major` (bug or clear UX/performance problem), `minor` (small flaw). All of them block the merge until fixed.
- `area`: `security`, `ui-ux`, `performance` or `correctness`
- `file` and `line` in the new version of the file
- `message`: what is wrong, why it matters and how to fix it, in one to three sentences

An empty list of findings is a valid result. Do not invent findings to look thorough.

A finding is always about the code, tests or configuration in the diff, because the fix agent can only change files. The pull request description, title or commit messages are never findings: if the description is out of date, say so in the summary. On a re-review, also set `previous` (true for a finding of the last review that is not fully fixed, false for anything new).

## Follow-ups

Each follow-up has a `title` (an issue title, imperative, e.g. "Show the
due date in the iPhone widget") and a `body` (which acceptance criterion of
the issue is not met, why it cannot be met in this ticket, and what has to be
done). An empty list is the normal result.
