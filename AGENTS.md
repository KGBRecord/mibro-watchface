# mibro-watchface

Web designer for Mibro Watch Lite 3 watch faces. Zig server, one HTML page, C face code.

## Map

- `main.zig`: web server, `POST /build`, face compile, zip
- `web/index.html`: designer page; every element becomes images or arcs; `compile()` must match the `el_t` table in `face/face.c`
- `face/face.c`, `face/face.ld`: code that runs on the watch
- `import_face.py`: emulates a stock face and turns it into an editable design (needs `../dump/tools/venv` with unicorn and pillow)
- `deploy.sh`: push a built zip to the Android phone
- `docs/abi.md`: inferred face ABI

Vendor dial files live in `../dump/` and are never committed.

## Commands

Zig 0.17.1 (`~/.zvm/bin/zig` when `zig` is not on PATH). Needs `zip` and `unzip`.

- `zig build test`
- `zig build`
- `zig build run` (http://127.0.0.1:8360; optional argument: stock zip path)

## Standing rules

Language and Git
- Commit messages, PR titles, bodies, comments and branch names are English. Only `docs/` is Vietnamese.
- `type(scope): imperative`, subject <= 72 chars, body wrapped at 72. PR body sections: Summary / Changes / Verification / Not verified.
- `lint_git_msg.py` must exit 0 before commit, push or PR. It rejects the words `claude` and `hermes` anywhere in a message.
- Author is the user's git identity. No agent attribution, no Co-Authored-By.
- No commit, push, PR or merge until the user says so. Never rewrite a merged branch. No bare `--force`.
- Fetch and branch from `origin/main`. SSH remotes. Do not change default branch, visibility or protection.

Safety
- Back up before any change and keep it reversible. Never print or commit secrets. Never delete without a backup and a list.
- Do not stop or restart processes the user runs. "Investigate" means change nothing.
- Throwaway files go to a scratch dir; tools the project needs live in the repo.

Database and deploy
- No database today. If one appears: schema only through the schema file, no hand-written migration SQL, no write SQL run by the agent.
- Every exposed port through env, identical CI/CD flow on dev, stage and main, ingress untouched unless asked.

Work and evidence
- Work autonomously within the task: no low-stakes questions, no "next turn" promises, fix every place with the same pattern.
- Evidence is runtime output (command, log, response, screenshot). No success claim without it. Always state what was NOT verified.

UI
- Inputs start empty with placeholders; sample values only from a button the user clicks. No alert or toast fallback for unbuilt features: disable the control. No demo chrome or external URLs.
- Keep mobile and desktop working.

## Never do

- Install a face on a watch without the user's approval (bootloop risk).
- Commit vendor files (`*.zip`, `*.bin`, `*.so`).
- Add a firmware call to `face/face.c` without adding it to `allowed` in `main.zig`, or use one no stock face imports.

## Adaptations

- A.base | default branch `main` | `git remote show origin`
- A.scope | scopes `face web server build deploy docs` | history has none; top-level files
- A.lint | messages avoid the words `claude` and `hermes` | line 19 of the linter; copy kept identical
- C | database rules kept as a single conditional line | no DB in the repo
- D | install procedure targets a watch through Android, no server or CI | `deploy.sh`
- I | `zig build` steps instead of `make` | `build.zig`

## Skills

Local skills live in `.agents/skills/<name>/SKILL.md`. Before the work a skill covers, open its SKILL.md and follow it:
- `commit-pr-standard`: commits, pushes, PR titles/bodies
- `verify-before-done`: tests, browser checks, evidence
- `deploy-and-env`: installing on the watch, ports, env
- `docs-standard`: docs and README updates

## Commits and PRs

Before any `git commit`, `git push` or `gh pr create`, load the `commit-pr-standard` skill (`.agents/skills/commit-pr-standard/`) and run
`python3 .agents/skills/commit-pr-standard/scripts/lint_git_msg.py --range origin/main..HEAD` (and `--title "<PR title>"` when opening a PR); the exit code must be 0.
Subject `type(scope): imperative`, at most 72 chars, English only, no agent attribution; do not commit until the user asks.
