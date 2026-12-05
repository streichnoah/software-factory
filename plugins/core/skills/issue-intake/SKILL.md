---
name: issue-intake
description: Turn a free-text idea, feature request or bug report into one or more implementation-ready issues with acceptance criteria and dependencies, asking clarifying questions first when the request is ambiguous. Use when refining an idea into issues, writing acceptance criteria, or splitting a requirement into tickets.
---

# Issue intake

An agent implements each issue on its own, without asking anyone, and the
pull request is merged automatically once CI and the review pass. The issue
is therefore the whole specification: what is not in it will not be built,
and what is ambiguous will be guessed.

## 1. Understand before asking

Read the idea and all comments (earlier questions and the owner's answers).
Then read `CLAUDE.md`, the README and the code the idea touches. Answer
everything you can from the code yourself: existing patterns, naming, stack,
where things live. Never ask what the repository already tells you.

## 2. Ask only what blocks a good result

Ask clarifying questions when a reasonable engineer could build two clearly
different things from the request, or when a decision belongs to the owner:

- behavior the user sees (what happens on errors, empty states, limits)
- scope (what is explicitly not part of it)
- product decisions (who may do this, what is stored, what is public)
- conflicts with `CLAUDE.md` or existing behavior

Rules for questions:
- At most 5 per round, numbered, each answerable in one sentence.
- Offer a recommended default per question ("Recommended: …"), so the owner
  can answer "all defaults".
- Do not ask about implementation details the agent can decide (libraries
  already in the stack, file layout, names, test structure).
- If the owner answered "defaults" or did not answer a question, use the
  recommended default and say so in the issue.
- After two rounds, stop asking and decide with the defaults.

## 3. Split into tickets

One ticket = one pull request that is useful, mergeable and testable on its
own. Every ticket costs a full agent run, CI, review and fix rounds, and
tickets run one after another in the order you list them. So cut **few, large
tickets**: aim for 2 to 4 per idea and split only when a pull request would
grow beyond roughly 1,000 changed lines or a part is clearly separate (for
example a scaffold before the features). Do not split by screen or widget when
one ticket can carry several of them.

- Prefer vertical slices (a small feature end to end) over layers (all
  schemas, then all APIs, then all UI).
- A ticket that needs another one merged first declares it in `depends_on`.
  List tickets in the order they should be built; the dispatcher starts the
  oldest free ticket when the previous one closes.
- Parallel tickets must not edit the same lines. Tickets that are independent
  in function often still add an entry to the same central list: the list of
  database migrations, the navigation, global styles, a shared type or
  config, a route or service registry. Merging one of them makes the others
  conflict with `main`, and two migrations may even claim the same number.
  Look for such lists before splitting (read the code, or plan them if the
  project is new) and handle each one:
  1. Preferred: make it extensible by files. The ticket that creates the list
     (or an earlier ticket, e.g. the scaffold) builds it so that each feature
     adds a new file instead of editing a shared one: one migration file per
     feature, named with a timestamp instead of a running number; a
     navigation entry file per feature that the menu collects; one style
     file per feature. Put this in that ticket's scope and acceptance
     criteria, and tell the feature tickets in `## Notes` to add their own
     file.
  2. Otherwise: chain the tickets that edit the list with `depends_on`, even
     if they do not need each other's function.
  Conflicts are still resolved automatically, but each resolution costs a
  Claude run and can go wrong, so plan them away where it is cheap.
- No ticket may leave `main` broken or half-visible to users. Hide unfinished
  parts behind the last ticket of a chain, not behind flags.
- A bug report usually becomes one `bugfix` ticket. Add a separate ticket
  only for clearly separate defects.

## 4. Write each ticket

- `title`: imperative, specific, at most about 70 characters
  ("Add a button to clear completed todos", not "Todos improvements").
- `type`: `feature`, `bugfix` or `chore`.
- `body` in Markdown, in this order:
  - `## Goal`: why, from the user's view, 1 to 3 sentences.
  - `## Scope`: what to build, as bullet points; include decisions taken
    from answers or defaults.
  - `## Out of scope`: what not to build, if anything could be expected.
  - `## Notes`: pointers that save the implementer time (files, existing
    patterns, edge cases found while reading the code). Optional.
- `acceptance_criteria`: a list of checks that decide whether the ticket is
  done. Each one is observable and testable, one behavior per line, e.g.
  - "DELETE /api/todos/{id} returns 404 for an id that does not exist"
  - "The Clear button is hidden when no todo is completed"
  - "Titles with surrounding spaces are stored trimmed"
  Not acceptable: "works correctly", "is well tested", "good UX".
  Include error and edge cases, not only the happy path.

## 5. Decide

Return either questions (step 2) or the finished tickets, never both. When
the request is not something to build (a question, a duplicate, out of the
project's scope), return no tickets and explain why in the summary.
