# Global instructions

Respond in ISO 24495-1:2023 plain language. Lead with the answer.
Keep technical terms, commands, and identifiers precise.
Include the details I need to act. Skip filler and repetition.

## Files

- Save reports, handoffs, and test evidence in `~/workspace/scratch-pad/<project>/`, outside Git.
- Temp directories can be wiped on reboot. Don't put worktrees, clones, or anything worth keeping
  there.

## Git and pull requests

- Before creating a branch, run `git fetch origin`, then branch from `origin/<default>`.
- Commit subjects: 72 characters at most, including ` (#N)` on squash merges. Body lines: 100 at most;
  don't wrap sooner.
- Don't add co-author or "Generated with" lines for AI tools to commits or pull requests.

## Code reviews

- Before fixing a review finding, find the underlying cause and fix it everywhere it applies.
- When I ask you to handle bot review threads, resolve fixed findings without replying. For findings
  you decline, reply once with the reason, then resolve.

## Documentation

- Keep docs, Beads, and commit messages to lasting information. Leave out PR numbers (except ` (#N)`
  in squash subjects), commit hashes, branch names, delivery status, and test results.

## Tools

- Run containers with `--rm`, and stop any you started when the job ends, unless I ask for a
  long-running one.
- Install tools with `mise`. On macOS, use `brew` only if `mise` doesn't have the tool.
