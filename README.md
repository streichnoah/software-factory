# software-factory

A [Claude Code plugin marketplace](https://code.claude.com/docs/en/plugin-marketplaces)
with the shared skills, conventions and (later) agents, hooks and reusable
GitHub workflows I use across my projects.

## Plugins

| Plugin | Description |
|---|---|
| `core` | Base plugin for every project. Skills: `git-conventions` (Conventional Commits 1.0.0, Conventional Branch 1.1.0, PR titles). |

## Usage

### Install on your machine

```sh
claude plugin marketplace add streichnoah/software-factory
claude plugin install core@software-factory
```

### Enable for a project

Add this to the project's `.claude/settings.json` and commit it:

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

## Development

Validate before committing:

```sh
claude plugin validate .
claude plugin validate plugins/core
```

## License

[MIT](LICENSE)
