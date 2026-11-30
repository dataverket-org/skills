# dataverket-skills

Skills for coding agents. One folder per skill: `SKILL.md`, and `scripts/`,
`references/`, `evals/` where the skill needs them.

| Skill | What it does |
|---|---|
| [bash-style](bash-style/) | Bash style for scripts committed to a repo, after postmodern's ruby-install and chruby: tabs, `function` blocks, `|| return $?`, bash 5.2, shunit2. |
| [commit-style](commit-style/) | Commit messages and pull request titles: a type, a scope and a statement of what is true after the commit; a prose body with the reason and what was verified. |
| [go-ddd](go-ddd/) | Domain-driven design in Go, after the MallBots code of *Event-Driven Architecture in Golang*: which building block to use, module layout, naming, and the tests each block needs. |
| [go-style](go-style/) | Go code and test style: small packages, decisions apart from I/O, classified errors, unit tests for our own logic only, end-to-end tests for real components only. |
| [playwright](playwright/) | Browser automation in a persistent container. Screenshots, computed styles, DOM and network checks. |
| [zmx](zmx/) | Long-lived processes in detached sessions: dev servers, watchers, databases. Start, wait for ready, scan output, kill by project. |

## Install

This repo is the canonical copy of each skill. Agents read symlinks to it
from their own skill folders.

| Folder | Read by |
|---|---|
| `~/.claude/skills` | Claude Code |
| `~/.agents/skills` | Other agents. Claude Code does not load skills from it. |

```sh
git clone ssh://git@git.dataverket.org/dataverket/skills.git
cd skills
task link     # first run: symlink every skill into both folders
```

Afterwards:

```sh
task          # help: the list of tasks
task list     # skills, symlink status per folder, and drift from main
task update   # fetch, verify the fetched head, fast-forward to it, link
task link     # add missing symlinks, remove stale ones
```

`task link` leaves real folders and symlinks to other places alone. It links
the skills whose `SKILL.md` git tracks, and removes a link to one it does not
track. Needs [Task](https://taskfile.dev), git 2.34 or newer, bash 5.2 and
`ssh-keygen`, with which git verifies an SSH signature.

### The guard

`task link` and `task update` change nothing unless the checkout is on
`main`, no tracked file is changed or flagged assume-unchanged or
skip-worktree, no skill folder holds an untracked or ignored file, and git
reports the head's signature as good and by a listed key. `task update` makes the same signature check on the fetched head of
`origin/main` before it advances to it. The guard refuses a signature in
three ways, and prints what to do for each:

- No allowed signers file is configured. Git then reports every SSH
  signature as missing.
- The head is signed by a key that is not listed. The guard prints the key's
  fingerprint.
- The head is not signed, which a fast-forward to an agent's commit leaves.
  The guard names the last signed commit on `main`: move `main` back to it
  with `git reset --keep <commit>`, then merge the unsigned head with a
  signed merge, `git merge --no-ff -S <head>`. When it is the fetched head of
  `origin/main` that is not signed, the fix is on that side: review it,
  merge it locally with a signed merge and push.

The list of keys is the one in git's global configuration, set up once on a
machine, in a file outside any repository:

```sh
mkdir -p ~/.config/git
echo '<email> <public key>' >> ~/.config/git/allowed_signers
git config --global gpg.ssh.allowedSignersFile ~/.config/git/allowed_signers
```

The keys to list are the public keys of the people whose merges on `main`
you trust, one line each. The guard refuses when the checkout's own
configuration, or the environment through `GIT_CONFIG_*`, sets any `gpg.*`
key, `core.worktree` or `core.fsmonitor`, since these change what the guard
sees. It refuses an allowed signers file inside the checkout. It runs when a
task runs: the links point into the working
checkout, so `task list` says for each skill whether what is linked differs
from `main`.

## Conventions

- `SKILL.md` under 200 lines, as guidance. Longer material in `references/`, pointed to from the body.
- Skill scripts: no host dependencies beyond podman or docker. Versions pinned in the script.
- `bin/` follows [bash-style](bash-style/), in-repo layout. Verify with its
  shellcheck command for `bin/` alone, from the repo root.
- `test/` holds the shunit2 tests of `bin/`, run by `task test`. They need
  [shunit2](https://github.com/kward/shunit2) on `PATH`, or its file named in
  `SHUNIT2`. Installing from this repository does not need it.
- `Taskfile.yml` lists commands. A task that needs conditionals, loops or
  computed variables becomes a script in `bin/`.
- Comments: facts, decisions, references. No reasoning prose.
- `evals/evals.json`: test prompts for the skill-creator loop.
- Verify a skill before commit: `shellcheck scripts/*.sh`, `node --check scripts/*.js`, one real run.
