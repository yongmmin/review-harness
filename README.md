# review-harness

[![test](https://github.com/yongmmin/review-harness/actions/workflows/test.yml/badge.svg)](https://github.com/yongmmin/review-harness/actions/workflows/test.yml)
[![version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fyongmmin%2Freview-harness%2Fmain%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version)](CHANGELOG.md)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Claude Code plugin](https://img.shields.io/badge/Claude%20Code-plugin-d97757)](https://docs.claude.com/en/docs/claude-code/plugins)

**Claude Code writes the code. A second agent has to approve it before it can be committed.**

```
/plugin marketplace add yongmmin/review-harness
/plugin install review-harness@review-harness
/review-harness add a status filter to GET /orders
```

A review-gated coding harness for Claude Code. You give it one line — `/review-harness "what you want"` — and the session writes a short change card for your approval, implements it test first, has one `reviewer` agent judge it, and is allowed to commit only after the plugin itself has run the tests and the reviewer has returned PASS. The workflow and the review gate are stack-neutral. Stack-specific rules live in profiles (`profiles/<name>.md`), and each run picks the profiles from the files the change touches; three ship today — `web-frontend` (TypeScript, React, Next.js), `web-api` (API servers such as NestJS, Express or FastAPI, with their ORM and migrations) and `web-common` (a change that touches frontend and API code together). Other stacks run on the generic rules, and you can add rules for your own stack with an overlay. The test step finds JavaScript, Python, Go and Rust test commands, or the `test_cmd` you register for a repo. Organisation-specific knowledge (repo structure, internal conventions) is not part of the plugin; each user prepares it on their own machine.

How it stays light and still honest:

- **One rule block, one agent.** The session follows about a dozen rules (ask first, card and approval, test first, one review) and does the work itself. The only subagent is the reviewer. Why: [docs/harness-diet.md](docs/harness-diet.md).
- **The checks that must hold run outside the model.** The plugin runs the test command itself and records pass or fail from its exit code; a hook refuses `git commit` until that record and a reviewer PASS match the current files. See [Rules you need to know](#rules-you-need-to-know).
- **Review strength follows risk.** `risk-tier.sh` scores each change. A risky one (auth, payment, migrations, concurrency, hooks/CI, 10+ files) gets the stronger reviewer, which runs executable probes instead of only reading code.
- **Your knowledge still reaches the work.** Profiles, the organisation overlay, your failure-pattern ledger and each repo's own rule files are loaded before the first edit and given to the reviewer.

## Install / Update

**Quick install.** Run this inside a Claude Code session; no clone is needed:

```
/plugin marketplace add yongmmin/review-harness
/plugin install review-harness@review-harness
```

Open a new session, and `/plugin` lists it. To update later, follow **Update** below. The steps below are the manual route. They also add `.env*` edit protection to your global settings.

**1. Clone and bootstrap**

```bash
git clone https://github.com/yongmmin/review-harness.git ~/claude-plugins/review-harness
cd ~/claude-plugins/review-harness
chmod +x install.sh && ./install.sh
```

`install.sh` adds `.env*` protection rules to `~/.claude/settings.json` (it writes a `.bak` backup first) and prints the commands for the next step.

**2. Register the plugin (required)** — inside a Claude Code session:

```
/plugin marketplace add ~/claude-plugins/review-harness
/plugin install review-harness@review-harness
```

Hooks and agents are only active after this step. Open a new session and check with `/plugin`.

**Update** — the marketplace is registered from a local directory, so it does not update automatically:

```bash
cd ~/claude-plugins/review-harness && git pull
claude plugin marketplace update review-harness
claude plugin update review-harness@review-harness
```

Apply it to an open session with `/reload-plugins`. `jq` is required for the review gate and the usage display; `rtk` is optional. Details: [docs/hooks.md](docs/hooks.md).

## Preparing knowledge

With only the plugin installed, it runs on generic rules. To make it aware of your organisation's repos and conventions, create the two folders below yourself. Both live outside the plugin folder, so they never end up in git.

| Location | Content |
|---|---|
| `~/.review-harness/knowledge/index.md` | Overview summarised at session start |
| `~/.review-harness/knowledge/<org>/repos.md` | Repo registry, used to match the current directory to a repo (with several org folders, each is read in sorted order; the first match wins) |
| `~/.review-harness/knowledge/<org>/*.md` | Domain knowledge (architecture, conventions, …) |
| `~/.review-harness/org/skills/<skill>.md` | Organisation rules appended to a skill |
| `~/.review-harness/org/agents/<agent>.md` | Organisation rules appended to an agent |
| `~/.review-harness/org/constraints.md` | A `## #org` section appended to agent constraints |
| `~/.review-harness/org/categories.txt` | Extra reviewer FAIL categories for the run log, one `[a-z-]+` word per line |
| `~/.review-harness/org/profiles/<profile>.md` | Organisation rules for one profile, in the same `## #tag` format; loaded only when that profile is selected, inside its block |

To register a repo, run `/register-repo` inside it: it scans the repo's manifests (stack, layout, path alias, test and check commands), asks up to 3 questions (role, commands, team rules) and appends the block to `repos.md` only after you confirm. `/review-harness` offers it once per work tree when the repo is not registered. The other files are written by hand. `repos.md` holds one block per repo in this format:

```markdown
### my-app
- **local_path**: `/absolute/path/to/my-app`
- **role**: one-line description
- **layout**: `src/`
- **test_cmd**: `make test`
- **check_cmd**: `ruff check .`
```

`test_cmd` and `check_cmd` are optional. `test_cmd` is the command the test step runs, ahead of auto-detection. `check_cmd` runs from the registered `local_path` after every edit in that repo, instead of tsc/eslint; a non-zero exit is reported back to Claude. A `check_cmd` that runs longer than the 60-second hook timeout is killed and reports nothing, so keep it fast.

Profile selection looks at file names first (`.tsx`/`.jsx`/`.vue`/`.svelte`/style files → `web-frontend`; controllers, `routes/`, `api/`, `src/server/`, SQL and migrations → `web-api`; both in one change → also `web-common`). Any other file (a `.ts` hook, a `.py` module, a changed `package.json`) counts by the dependencies of its nearest `package.json` / `pyproject.toml` / `requirements*.txt`, so in a monorepo each package is judged by its own manifest. An `api/` or `routes/` folder inside a frontend-only package is client code and gets only `web-frontend`; Next.js server routes (`app/api/`, `pages/api/`), SQL, migrations, controllers and `src/server/` there still get `web-api`. With no changed files it uses the manifest at the repo root.

Then check from the plugin folder:

```bash
bash hooks/detect-repo.sh /absolute/path/to/my-app     # an Active Repo block means the repo is registered
bash hooks/scan-repo.sh /absolute/path/to/my-app       # the block /register-repo would propose (reads only)
bash hooks/org-overlay.sh skills review-harness         # prints the overlay you wrote
bash hooks/extract-constraints.sh reviewer web-frontend   # #org section, then the web-frontend profile block, then the agent overlay
bash hooks/detect-profile.sh src/App.tsx                 # profiles for these paths (no args: the current changes)
bash hooks/detect-test-cmd.sh /absolute/path/to/my-app    # the test command the test step will run
bash hooks/find-consumers.sh userName                    # from a repo: the other registered repos that use this name (reads only)
bash hooks/static-gates.sh                               # from a repo: grep-decidable review rules on the current change (reads only)
bash hooks/risk-tier.sh                                  # from a repo: low / normal / high for the current change, with reasons (reads only)
bash hooks/review-context.sh                             # from a repo: changed files, changed symbols, their callers, changed tests (reads only)
bash hooks/audit-rules.sh                                # rule drift: stale registry versions, version-bound or duplicate rules, budget, ledger (reads only)
bash hooks/repo-rules.sh src/a.ts ../api/src/b.ts         # each touched repo's rule files and the docs they link to (reads only)
```

Knowledge gained during work can be added to the same folders with `/save-knowledge`. When the folders are empty, overlays print nothing and only the generic rules apply, with no repo matching and no organisation rules.

## Quick start

Open Claude Code in your project directory:

| Command | What it does |
|---|---|
| `/review-harness connect the payment API to the checkout screen` | Add a feature (UI included): approve the change card → implement → test → review → commit |
| `/code-review` | Review the current changes as PASS / FAIL |
| `/git-branch` | Suggest a branch name and the `git checkout -b` command (you run it) |
| `/git-pr` | Write the PR title, body and `gh pr create` command (you run it) |
| `/rtk-toggle` | Change the output-compression mode for the plugin's internal commands |
| `/audit-rules` | Find rules that drifted from your repos (stale versions, version-bound or duplicate rules, budget, ledger) and apply the fixes you approve |

Requests can be written in any language. Output compression: rtk is on by default (`standard`) when the `rtk` binary is installed, otherwise off, with no question; `/rtk-toggle` changes it.

## Workflow

```
Change     card (why, changes, unchanged, assumptions, done when) → your approval → tests run
           → test first, then code → static gates → tests run → reviewer → git-commit → DONE
Bug        reproduce + cause (file:line) → card → approval → regression test fails first → fix → … same as Change
Review     reviewer → verdict
```

- **The card** lives in the state dir, never in your repo. You approve it as its own question: answering an earlier question is not approval. A change of at most 3 files that adds no export, route, endpoint, event or store, and is not a bug, shows the card and goes on without waiting.
- **Tests**: `run-state.sh tests run` runs the repo's test command and records the result. Before the first edit it shows tests that already fail; they block the commit until fixed or until you choose an override. A repo with no test command shows you the card's `Done when` checks and asks you to confirm them.
- **Rules before code**: the session loads the developer rules (profiles, `#code-rules`, your failure-pattern ledger, the organisation overlay) and each touched repo's own rule files (`repo-rules.sh`), and fixes every `hard` hit of `static-gates.sh` before the review.
- **Review**: the reviewer judges the change against the card, the repo's rules and three evidence scripts. Each issue carries a route: `patch` (fixed, then a re-review of the fixes only), `replan` (the card changes and you approve it again) or `defer` (listed in the final report, never a FAIL). Three FAILs stop the run with the open issues.
- **Changes across repos**: when an API, event or shared type another repo uses changes, the card gets a `## Contract` (what changes, who uses it, whether their calls keep working); the reviewer FAILs a breaking one that names no user or no plan for them.
- Everything after `DONE` (branch, push, PR) is yours to do.

## Agents and models

| Agent | Role | model | effort |
|---|---|---|---|
| reviewer | Reviews the change against the card, the rules and executed evidence. The single quality gate before commit | `fable` | high |

Before each review, `hooks/risk-tier.sh` scores the change `low`, `normal` or `high`. `low` and `normal` are reviewed with `opus` at `medium` effort; `high` (auth, payment, migrations, concurrency, parsers, hooks/CI/gates, or 10+ files) keeps `fable` at `high` effort and makes the reviewer write and run at least 2 executable probes in a temp dir.

## Rules you need to know

1. **You run the git operations.** The plugin commits automatically, but for branches, pushes and PRs it only writes the commands and text.
2. **No commit without a reviewer PASS.** The verdict is stored in a file together with a hash of the work tree at review time. If you change code after the review, it must be reviewed again (`git add` does not count as a change). No test run, a failed test run, a test run older than the current code, or a repo without tests whose manual checks you have not confirmed, also blocks the commit; the plugin runs the tests itself, so a pass cannot be claimed. While a run is active, Claude's `merge`, `cherry-pick`, `revert`, `am` and `rebase --continue` are held to the same check. To commit anyway, say so explicitly; it is recorded as an override.
3. **An organisation overlay can add rules.** Example: a gate that requires QA documents to be updated when behaviour changes.
4. **Editing `package.json`, `next.config.*`, `tsconfig*.json`, lock files (`package-lock.json`, `pnpm-lock.yaml`, `poetry.lock`, `go.sum`, …) or `.env` / `.env.*` (except `.env.example`, `.env.sample`, `.env.template`) needs your approval.** After `install.sh`, `.env*` files cannot be edited, in every project (the deny rules go into your global `~/.claude/settings.json`).

## Measuring runs

Every finished run appends one line to `~/.review-harness/state/runs.jsonl`. To summarise it, run:

```bash
bash <plugin folder>/hooks/run-stats.sh [--repo <name>] [--since <days>]
```

The output covers:
- the number of runs and the **first-review PASS rate** (runs whose first verdict was PASS);
- retries before PASS, the share of runs with a FAIL, and FAIL categories;
- the override rate and how many runs hit the limit;
- median tokens and active minutes per run, and each agent's share of tokens;
- median weighted cost per run in input-equivalent tokens (cache read x0.1, cache write x1.25, output x5), since the raw total is mostly cheap cache reads. These come from the `SubagentStart`/`SubagentStop` hook and cover subagents only; they start with the first session opened after installing or updating.

Use it to check whether a rule change, a profile or an overlay actually helps.

`run-stats.sh --estimate <workflow>` prints the median and the middle half of the wall time of finished runs of that workflow (this repo's when it has 5 or more, all repos' otherwise); nothing with fewer than 5 runs.

## Where state is stored

The plugin never creates files inside the repo you are working in. Run state lives in `~/.review-harness/state/<repo-id>/`. `<repo-id>` is the work-tree name plus a hash of its absolute path, so each git worktree gets its own.

| File | Content |
|---|---|
| `run-state.json` | Current workflow, completed steps, retry count, reviewer verdict, test result |
| `agents.jsonl` | Per-subagent active time, tokens and tool calls for the current run (`agent-usage.sh`), one appended line per agent start or stop; summarised into `runs.jsonl` by `done` or `abandon` |
| `plan.md` | The change card of the current run |
| `test-run.log` | The full output of the last `run-state.sh tests run` |
| `rtk-session.flag` | Output-compression mode |
| `approved/` | Approvals for config-file edits (30-minute TTL) |
| `cache/` | tsc / eslint temporary files (cleaned after 1 hour) |

One file sits directly in `~/.review-harness/state/`, shared by all repos:

| File | Content |
|---|---|
| `runs.jsonl` | One line per finished run (appended by `run-state.sh done` / `abandon`, never rewritten): workflow, attempts, reviewer verdicts with their FAIL categories and who recorded them (`by`: `reviewer`, else `unknown`), test result, override reason, end (`done` / `abandoned` / `limit`), duration, files changed, and per agent type (spawns, active seconds, tokens, tool calls) plus run token totals when the `SubagentStart`/`SubagentStop` hook recorded them (subagents only). `bash <plugin folder>/hooks/run-stats.sh [--repo <name>] [--since <days>]` summarises it, including the first-review PASS rate and median tokens / active minutes per run |

One file sits directly in `~/.review-harness/`, also shared by all repos:

| File | Content |
|---|---|
| `failure-patterns.md` | The failure-pattern ledger: repeatable AI mistakes that no other rule catches, under a `## #failure-patterns` heading. Appended by `reviewer` (and at the attempt limit); `extract-constraints.sh` gives it to both with its path, and its entries (no path) to `developer` in the review checklist. Yours alone — a plugin update never touches it |

If a run is interrupted, the next `/review-harness` asks whether to resume it or start new.

## More documentation

- [docs/skills.md](docs/skills.md) — the 10 skills, the `/review-harness` flow, `/git-pr` output, agents
- [docs/hooks.md](docs/hooks.md) — the 22 hook scripts, git policy, config-file protection and how to remove it, constraints, RTK, overlay and knowledge layout
- [CHANGELOG.md](CHANGELOG.md) — version history
- [docs/harness-diet.md](docs/harness-diet.md) — the diet log: what was removed, why, and the numbers before and after
- [skills/review-harness/SKILL.md](skills/review-harness/SKILL.md) — the workflow definition used at runtime; the parts one path needs (plan template, bugfix, retry loop, …) sit in sibling `skills/review-harness/*.md` files it reads only on that path
- [constraints.md](constraints.md) — agent rules
- [CLAUDE.md](CLAUDE.md) — maintainer rules for working on this repo (not loaded for plugin users; runtime rules live in `skills/` and `agents/`)
- [profiles/web-frontend.md](profiles/web-frontend.md) — stack-specific agent rules (TypeScript / React / Next.js), loaded per agent by tag
- [profiles/web-api.md](profiles/web-api.md) — API server rules (error mapping, validation, data integrity, access, contracts, realtime, migrations, boot), each from a real bug fix
- [profiles/web-common.md](profiles/web-common.md) — rules for a change that spans frontend and API (consumers, CORS, env config, status codes)
- [tests/run.sh](tests/run.sh) — hook smoke tests: `bash tests/run.sh` (needs `git` and `jq`; runs in CI on Linux and macOS)

License: [MIT](LICENSE). External PRs are not accepted.
