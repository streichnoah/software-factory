# software-factory

A [Claude Code plugin marketplace](https://code.claude.com/docs/en/plugin-marketplaces)
with the shared skills, conventions and (later) agents, hooks and reusable
GitHub workflows I use across my projects.

## Plugins

| Plugin | Description |
|---|---|
| `core` | Base plugin for every project. Skills: `git-conventions` (Conventional Commits 1.0.0, Conventional Branch 1.1.0, PR titles), `project-kickoff` (scaffolds a new project from a description). |

## Usage

### Create a new project

Run from the directory the project should be cloned into:

```sh
/path/to/software-factory/scripts/new-project.sh
```

It asks for name, description, stack and visibility (or takes them as
options, see `--help`), creates the repository from
[project-template](https://github.com/streichnoah/project-template),
installs the plugins and lets Claude scaffold the project.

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
