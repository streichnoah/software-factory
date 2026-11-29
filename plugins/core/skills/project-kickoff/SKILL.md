---
name: project-kickoff
description: Scaffold a freshly created, empty project from a short description and a stack. Writes CLAUDE.md, README.md, .gitignore and the initial folder layout. Use when kicking off or bootstrapping a new project, or when asked to create the initial project scaffold.
---

# Project kickoff

Input: project name, description, stack, and the current (nearly empty) repository.
Output: files on disk only. Never commit, never push, never install dependencies, never run network commands.
Do not ask questions. Where information is missing, make a sensible, conventional choice and record it under "Open decisions" in CLAUDE.md.

## Files to create

### CLAUDE.md

Short (aim for under 60 lines). It is loaded into every session, so only include facts Claude cannot infer from the code. Sections, in this order:

1. `# <project name>`: one or two sentences on what the project does and for whom.
2. `## Goals`: 3 to 6 bullets with the core features, taken from the description. No invented features.
3. `## Stack`: language, framework, key tools as chosen. One line each.
4. `## Commands`: only commands that already work in this repository. If none exist yet, write a single line saying commands are added once code exists. Never list commands for files that do not exist.
5. `## Structure`: the top-level folders you created and what belongs in each.
6. `## Rules`: project-specific rules only. Do not repeat git or commit conventions; they come from the core plugin.
7. `## Open decisions`: every assumption you made that the owner should confirm.

### README.md

For humans: project name, the description in plain words, status line `Status: early development`, and a short "Getting started" that only describes steps that work today.

### .gitignore

Idiomatic for the stack (build output, dependency folders, editor and OS files). Always include `.env`, `.env.*` (but not `.env.example`) and `.claude/settings.local.json`.

### Folder layout

Create the idiomatic top-level folders for the stack (for example `cmd/` and `internal/` for Go, `src/` and `tests/` for TypeScript). Put a `.gitkeep` in empty folders.
Do not write application code, dependency manifests with versions, CI workflows or Dockerfiles. Those come later through issues.

## Do not touch

- `.claude/settings.json`
- Anything under `.git/`

## Finish

End with a plain list of the files and folders you created, one per line, and nothing else.
