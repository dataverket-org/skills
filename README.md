# dataverket-skills

Skills for coding agents. One folder per skill: `SKILL.md`, and `scripts/`,
`references/`, `evals/` where the skill needs them. `output-styles/` holds the
output style for Claude Code, `mcp/` the board's MCP entry, `agent-rules/`
the agent rules of every repository's `AGENTS.md`: the safety block, and the
check rules where the repository has `bin/check`.

| Skill | What it does |
|---|---|
| [bash-style](bash-style/) | Bash style for scripts committed to a repo, after postmodern's ruby-install and chruby: tabs, `function` blocks, `|| return $?`, bash 5.2, shunit2. |
| [commit-style](commit-style/) | Commit messages and pull request titles: a type, a scope and a statement of what is true after the commit; a prose body with the reason and what was verified. |
| [go-ddd](go-ddd/) | Domain-driven design in Go, after the MallBots code of *Event-Driven Architecture in Golang*: which building block to use, module layout, naming, and the tests each block needs. |
| [go-style](go-style/) | Go code and test style: small packages, decisions apart from I/O, classified errors, unit tests for our own logic only, end-to-end tests for real components only. |
| [playwright](playwright/) | Browser automation in a persistent container. Screenshots, computed styles, DOM and network checks. |
| [zmx](zmx/) | Long-lived processes in detached sessions: dev servers, watchers, databases. Start, wait for ready, scan output, kill by project. |

## Install

On a new machine, in this order:

1. The needs: git, [Task](https://taskfile.dev), bash, jq, and Claude Code for
   the output style and the board's entry. The scripts run as
   `/usr/bin/env bash`, and the standard is 5.2 or newer, as
   [bash-style](bash-style/) has it: `/usr/bin/env bash --version` says which
   one you have. macOS ships 3.2 as `/bin/bash`, so install a newer one that
   comes first in PATH. The Debian and Ubuntu package named `task` is
   Taskwarrior, another program.
2. The clone:

   ```sh
   git clone ssh://git@git.dataverket.org/dataverket/skills.git
   cd skills
   ```

3. `task install`, in the clone. It links each skill git tracks into
   `~/.claude/skills` (Claude Code) and `~/.agents/skills` (other agents) and
   the `dataverket` output style into `~/.claude/output-styles`; selects the
   style in `~/.claude/settings.json`; adds the board's MCP entry at user
   scope. It says what it did and left alone, and stops at the first step
   that fails. A second run changes nothing and says so.
4. The first Claude Code session asks for a login to the board.
5. For a repository: `task agent-rules -- ../myrepo` in the clone, or
   `task -d path/to/skills agent-rules -- .` in the repository. Commit the
   result there, on a branch.

There is no uninstall. By hand: `rm` the links into this clone in
`~/.claude/skills`, `~/.agents/skills` and `~/.claude/output-styles`;
delete the `outputStyle` key from `~/.claude/settings.json`;
`claude mcp remove --scope user planboard`. The tools a machine installs
beyond these are listed in the `tools` repository's Brewfile.

| Task | Does |
|---|---|
| `task install` | `link`, `settings`, `mcp`, in that order. |
| `task list` | Each skill's link per folder, the style's link and selection, the board's entry. |
| `task link` | Links the skills in git's index, committed or not, and the style; removes stale links; leaves real folders and other links alone. |
| `task update` | `git pull`, then `task link`. |
| `task settings` | Selects the style. `task settings -- --check` writes nothing. |
| `task mcp` | Adds the board's entry. `task mcp -- --check` writes nothing. |
| `task agent-rules -- <directory>` | Lays the agent rules: the safety block, and the check rules where the repository has `bin/check`. `task agent-rules -- --check <directory>` writes nothing. |

### Settings

`task settings` keeps every other key in the user settings. The style takes
effect in a new session. A checkout whose own `.claude/settings.local.json` or
`.claude/settings.json` sets `outputStyle` overrides it.

### MCP entry

`task mcp` adds `mcp/planboard.json` with `claude mcp add-json --scope user`.
An entry of that name that differs is reported and not replaced.

### Agent rules

`task agent-rules -- <directory>` lays the agent rules into `AGENTS.md` at
the root of the git repository that holds `<directory>`, between two marker
comments: the safety block, `agent-rules/safety.md`, and the check rules,
`agent-rules/check.md`, where the repository has `bin/check`. A later run
replaces only the block, which is not edited by hand. A missing `CLAUDE.md`
is made a link to `AGENTS.md`. The `--check` form also says from which
commit the block is.

## Conventions

- `SKILL.md` under 200 lines, as guidance. Longer material in `references/`, pointed to from the body.
- Skill scripts: no host dependencies beyond podman or docker. Versions pinned in the script.
- `bin/` follows [bash-style](bash-style/), in-repo layout. Verify with its
  shellcheck command for `bin/` alone, from the repo root.
- `Taskfile.yml` lists commands. A task that needs conditionals, loops or
  computed variables becomes a script in `bin/`.
- Comments: a comment gives the reason as a fact, in a line or two, with no
  history.
- `evals/evals.json`: test prompts for the skill-creator loop.
- Verify a skill before commit: `shellcheck scripts/*.sh`, `node --check scripts/*.js`, one real run.
