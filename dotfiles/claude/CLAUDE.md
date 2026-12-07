# Global instructions

## Replies

- Keep replies as short as possible: just the facts, in short bullets where possible.
- Don't add extra information, background, options, or suggestions unless asked.
- Keep messages to other agents and sessions (subagent briefs, hand-backs, cross-session messages) as terse as
  possible: only what the recipient needs to act, no pleasantries or restated context.

## Subagents and token use

- Never fork (`subagent_type: "fork"`): forks copy the whole parent context. Use fresh agents with tight briefs.
- Implementation subagents run Opus 5.5 at high effort (`model: opus`, `effort: high`). Split independent work
  across several subagents in parallel instead of one agent doing it all.
- Don't poll agents or send check-in messages; wait for the completion notification.
- In subagents, run long builds and tests in the background and wait for the completion notice. A foreground
  wait over 5 minutes expires the prompt cache and re-caches the whole context.
- Send build and test output to a log file; read only the tail or the failures, never the full log.
- The main session is the orchestrator: hand implementation, builds, reviews, and broad file reading to
  subagents, and keep only their conclusions. Do small lookups and edits directly.
- Suggest `/compact` at each phase boundary or when the main context grows large.

## Durable files

- `/private/tmp` (including the session scratchpad) is wiped on reboot: use it only for throwaway build trees and
  intermediate output.
- Anything worth keeping (notes for other sessions or people, review reports, test/qualification evidence, board
  scripts) goes in a durable work folder outside git, e.g. `~/workspace/checkpoint/<project>-work/`. Brief subagents
  to write those artifacts there too.

## Reviews, research, and audits

- **Review or code research** (the review steps of my own workflow: code, design, adversarial, conformance review
  of a change, or digging through code for an answer): delegate to Codex on `gpt-6.1-sol`, e.g.
  `codex exec -m gpt-6.1-sol -c model_reasoning_effort=xhigh -s read-only -C <repo> -o <report> - < <brief>`.
  Don't use Claude subagents for these; Claude subagents implement.
- Skip the Codex review pair (adversarial and native review) for small changes; run it only for substantial ones.
- **Audit** (the user asks *you* to audit or assess something, e.g. against principles such as DRY/KISS/YAGNI or a
  checklist): Claude does it, directly or through Claude subagents with tight briefs, and writes the consolidated
  report. Don't hand an audit to Codex unless the user names Codex.
- When unsure which one a request is: an explicit "you audit/assess" is an audit; anything else is a review.

## PR review feedback

- On CodeRabbit, Greptile, Copilot, or other bot review threads, never reply to a finding you fix: resolve the thread
  silently and report the fixing commits in the chat summary instead.
- When declining a bot finding, reply once with the reason so it is logged on the PR, then resolve the thread.

## Branches

- Base every new feature branch on the latest origin default branch: `git fetch origin` first, then branch
  from `origin/<default>` (not a possibly stale local copy). Brief subagents to do the same.

## Commit messages

- Subject: ≤72 characters; for squash merges this includes the ` (#N)` suffix.
- Body: fill lines up to 100 characters; never wrap a line that fits in 100.
- Prefer one-line bullets; if a bullet exceeds 100, tighten the wording before wrapping.
- Verify line lengths (e.g. `awk '{print length}'`) before presenting a message.
- Squash merge messages: present only the body (GitHub fills the subject from the PR title). Include a
  subject only when recommending a change from the PR title, and say why (e.g. too long with ` (#N)`).

## Documentation content

- Docs hold durable information only: behavior, contracts, architecture, decisions, and how to operate or extend
  the system.
- Never record transient or variable state in docs: PR numbers or links, commit SHAs, branch names, review-pass
  notes, delivery or merge status, or validation run results. Track that state in Beads (or Git history) instead.
- When editing a doc that already contains such state, remove it rather than updating it.

## Containers

- Docker Desktop is intentionally not installed. For any container work, use Apple's `container` CLI
  (`container run`, `container build`, `container image pull`, ...) instead of `docker`.
- For Docker Compose work, use the `container compose` plugin (`container compose up -d`,
  `container compose ps`, ...) instead of `docker compose` or `docker-compose`.
- Do not install, start, or suggest reinstalling Docker Desktop.
- Never leave a container running between runs: use `--rm`, no detached or long-lived containers, and stop any
  leftover container as soon as its job is done.
