<!-- BEGIN dataverket-skills agent-rules/safety.md: laid by task agent-rules from the skills repository at commit bd497d5; not edited in place -->
## Safety

- Never commit to `main` and never merge into it. Work on a branch cut from `main`; the user merges.
- Commit with `git commit --no-gpg-sign` and never change the signing configuration: a signature means
  the user made or merged the commit. After a rebase, check that each rebuilt commit is unsigned:
  `git log --format=%G? main..` prints only `N`.
- Add no AI attribution to a commit or a pull request: no `Co-Authored-By` for an AI and no
  "generated with" line.
- Stage files by path.
- Never push. Give the user the exact command to run.
- Never print a secret, and never put one in a command argument, a commit or a log.
- Never add a recipient to a secrets file and never re-encrypt one: who can read it is the user's
  decision. Never copy a secret from another store. Stop, and give the user the exact command.
<!-- END dataverket-skills agent-rules/safety.md -->
