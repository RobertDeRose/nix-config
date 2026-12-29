@~/.agents/AGENTS.md

- Send reviews and in-depth code research to Codex:
  `codex exec --effort xhigh -s read-only -C <repo> -o <report> - < <brief>`
- For substantial changes, run two Codex reviews: an adversarial brief through that command, and
  `codex review --effort xhigh` with `--base <branch>` or `--uncommitted`.
- Don't send audits or assessments to Codex unless I name it.
