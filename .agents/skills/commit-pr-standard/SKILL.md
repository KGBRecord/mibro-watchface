---
name: commit-pr-standard
description: Use when committing or opening a PR. Enforces rules.
---

# Commit and PR standard

Full rules: `references/commit-and-pr-standard.md`.

1. Wait until the user asks for a commit, push, PR or merge.
2. `git fetch`; branch `type/short-kebab` from `origin/main`.
3. Stage named files only.
4. Commit as `type(scope): imperative`, at most 72 chars, body wrapped at 72, English, the user's git identity, no agent attribution, no Co-Authored-By.
5. Run `python3 .agents/skills/commit-pr-standard/scripts/lint_git_msg.py --range origin/main..HEAD`. Exit must be 0.
6. PR body from `templates/pr-body-standard.md` (Summary / Changes / Verification / Not verified), passed with `--body-file`.
7. `python3 .agents/skills/commit-pr-standard/scripts/lint_git_msg.py --title "<title>"` before, `--pr <n>` after `gh pr create`. Exit must be 0.
8. Never rewrite a merged branch; no bare `--force`.
