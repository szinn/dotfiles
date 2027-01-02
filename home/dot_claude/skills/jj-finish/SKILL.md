---
name: jj-finish
description: Squash all Jujutsu (jj) changesets after main into a single, release-ready changeset with a clean Conventional Commits message. Use when completing a feature or task in jj before advancing the main bookmark or cutting a release.
disable-model-invocation: true
---

Finish Feature & Squash Changesets (jj)

Collapse all intermediate changesets in main..@ into a single, well-described changeset ready for CHANGELOG.md generation.

Instructions

1. Inspect the changeset history and net diff:
	• Run jj log -r 'main..@' to review the intermediate commits.
	• Run jj diff -r 'main..@' to inspect the full net code change.
	• Verify there are changes to squash (main..@ is non-empty) and check whether main has diverged (jj log -r 'main..'). If main has moved forward or conflicts exist, stop and report the state instead of squashing blindly.
2. Synthesize a changelog-ready commit message:
	• Subject line: Use Conventional Commits format (feat:, fix:, refactor:, chore:, docs:) in 72 characters or fewer, describing the end-user or system capability added rather than intermediate implementation steps.
	• Body: Add a blank line followed by 2–4 concise bullet points summarizing what the feature does, key behaviors added, and any notable configuration or API changes. Omit intermediate debugging steps, dead ends, or internal refactoring noise.
3. Squash main..@ into a single changeset:
	• Run jj squash --from 'main..@' --into @ -m "<drafted commit message>" (using a heredoc or -m flag so multi-line formatting is preserved).
	• If @ was an empty working-copy commit on top of the final step, jj squash --from 'main..@' --into @ will fold all preceding work into @ cleanly.
4. Verify and report:
	• Run jj log -r 'main..@' and jj show @ --stat to confirm only a single, non-empty changeset remains on top of main with the clean description.
	• Do not move the main bookmark unless the user explicitly passed an argument like advance or merge ($ARGUMENTS). If requested, run jj bookmark set main -r @ && jj new.
	• Present the final commit message and jj show @ --stat output to the user.
