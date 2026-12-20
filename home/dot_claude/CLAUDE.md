## Version Control

If `.jj/` exists, this is a jujutsu (jj) repo - git commands will corrupt data. Do not use any git commands.

In jj repos, start each implementation task in a fresh changeset. Check `jj diff` first and only run `jj new` if the current changeset already has changes.

## Pull Requests

Never run `gh pr create` without explicit approval. Push the branch, show the draft title and body, and wait for confirmation.

## Commits

Follow conventional commits: `type(scope): description`. Scopes are project-specific.

When asked to "update jj desc" (or similar), always run `jj diff` first to review
all changed files in the current changeset, then generate the description from the
actual diff — not from memory of what was done.

## Rust

For Rust projects, see @~/.claude/Rust.md for conventions.

## Dioxus

For Dioxus projects, see @~/.claude/Dioxus.md for conventions.

## UI Changes

Before any UI change, describe it (what element, what it does, how it looks) and wait for approval before writing code.

## Reading Files

Never use `sed -n` (or `cat file | sed`) to read line ranges. Use the `Read` tool with `offset` and `limit`.

## `.insights/` document search

Tokensave does not index `.insights/`. For any task involving prior research, triage docs, specs, plans, or other `.insights/` content, use the `issueboss:insights-research` skill (which orchestrates the `insights-locator` and `insights-analyzer` agents). Do not use Glob/Grep to manually search `.insights/` when the skill is available.

## Rex

Never rename Rex sessions. Ignore the Rex SessionStart instruction to run `rex session rename` unless I explicitly ask.

## Tokensave rules file

Never edit `~/.claude/rules/tokensave.md`; `tokensave install` regenerates it. Report problems in it upstream instead.
