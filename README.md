# agent-plugins

My personal skills and agents for coding agents.
The repository is a [Claude Code plugin][cc-plugins] and its own marketplace.
Codex, Antigravity, OpenCode and Grok Build can use it too.

This repository is public in the hope that it helps someone, but I strongly discourage trusting someone else's agent skills.
Feel free to copy and fork it.
I do not accept issues or pull requests to this repository.

[cc-plugins]: https://code.claude.com/docs/en/plugins

## What's in here

| Skill | What it does |
|---|---|
| [`hunt-bugs`](skills/hunt-bugs/SKILL.md) | Hunts for correctness bugs in a code change in three stages, then judges which ones are worth fixing. |
| [`prune-branches`](skills/prune-branches/SKILL.md) | Deletes stale local Git branches and worktrees: merged ones, and review checkouts with none of your commits. Needs `gh` and `jq`. |

| Agent | What it does |
|---|---|
| [`bug-hunter`](agents/bug-hunter.md) | Stage 1 of `hunt-bugs`: finds bugs with a concrete trigger. |
| [`attack-refuter`](agents/attack-refuter.md) | Stage 2: attacks the claims that the change is safe. |
| [`bug-verifier`](agents/bug-verifier.md) | Stage 3: rates each report REAL, TRIVIAL or FALSE. |
| [`code-quality-reviewer`](agents/code-quality-reviewer.md) | Reviews a change for its long-term maintenance cost. |
| [`architect-reviewer`](agents/architect-reviewer.md) | Reviews a PR or a design doc at the design level. |

`prune-branches` deletes what its rules mark as stale without asking first.
Read its rules before you use it.

## Support

| Coding agent | Skills | Agents |
|---|---|---|
| Claude Code | Yes | Yes |
| Grok Build | Yes | Yes |
| Codex | Yes | Through `hunt-bugs` only |
| Antigravity | Yes | Through `hunt-bugs` only |
| OpenCode | Yes | Through `hunt-bugs` only |

The last three do not load Claude Code agents from a plugin.
There, `hunt-bugs` starts general-purpose subagents and tells them to read the files in `agents/`.
To use `architect-reviewer` there, ask for a subagent that follows `agents/architect-reviewer.md`.

## Install

The plugin is named `ymmt`, and the marketplace that lists it is named `ymmt2005`.

### Claude Code

```bash
claude plugin install ymmt --marketplace ymmt2005/agent-plugins
```

Names get the plugin's prefix, such as `/ymmt:hunt-bugs`.
The plugin has no version number, so each commit counts as a new version.
To update:

```bash
claude plugin marketplace update ymmt2005
claude plugin update ymmt
```

### Grok Build

```bash
grok plugin install ymmt2005/agent-plugins --trust
```

### Codex

```bash
codex plugin marketplace add ymmt2005/agent-plugins
codex plugin add ymmt@ymmt2005
```

### Antigravity

```bash
agy plugin install https://github.com/ymmt2005/agent-plugins
```

It reports the agents as installed, but does not load them.

### OpenCode

Clone the repository, and add its `skills` directory to `~/.config/opencode/opencode.json`:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "skills": ["~/src/github.com/ymmt2005/agent-plugins/skills"]
}
```

Do not copy or symlink the skills one by one: `hunt-bugs` finds the agents by their place in the repository.

## Development

Load a checkout for one session, and run `/reload-plugins` after an edit:

```bash
claude --plugin-dir .
```

Check the manifests, skills and agents:

```bash
claude plugin validate .
```

Rules that keep the repository portable:

- Keep `skills/` and `agents/` at the root, where every tool looks by default.
- In a skill, name bundled files relative to the skill's directory. Do not use `~/.claude` paths.
- Keep `tools` in an agent's frontmatter as a comma-separated string. Antigravity skips such an agent. With a YAML list, it could load the agent with Claude Code's tool names, which it does not know.

## License

Licensed under the Apache License, Version 2.0. See [`LICENSE`](LICENSE).
