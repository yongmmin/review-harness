# review-harness

[![test](https://github.com/yongmmin/review-harness/actions/workflows/test.yml/badge.svg)](https://github.com/yongmmin/review-harness/actions/workflows/test.yml)
[![version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fyongmmin%2Freview-harness%2Fmain%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version)](CHANGELOG.md)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Claude Code plugin](https://img.shields.io/badge/Claude%20Code-plugin-d97757)](https://docs.claude.com/en/docs/claude-code/plugins)

<p align="center"><b>Claude Code writes the code.<br>The plugin runs your tests itself, one independent reviewer judges the change,<br>and a hook refuses the commit until both pass.</b></p>

<p align="center"><i>4 agents and 57 KB of orchestration → <b>1 reviewer and 11 rules</b>, after measuring 53 real runs. <a href="#the-diet-why-this-harness-got-thin">Why ↓</a></i></p>

```
/plugin marketplace add yongmmin/review-harness
/plugin install review-harness@review-harness
/review-harness add a status filter to GET /orders
```

## What you get

| | |
|---|---|
| 🧾 **A change card before any code** | Why, what changes, what stays the same, what was assumed, and how "done" is checked. You approve it as its own question. |
| 🧪 **Tests the plugin runs itself** | `run-state.sh tests run` runs your test command and records pass or fail from the exit code. Claude cannot claim a pass. |
| 🔍 **One independent reviewer** | A separate agent judges the change against the card, your team's rules and executed evidence, and records PASS or FAIL. Risky changes (auth, payment, migrations, CI…) get the stronger model and executable probes. |
| 🔒 **A commit gate that is a hook, not a promise** | `git commit` is refused until a test pass and a reviewer PASS both match the current files. Change one line after the review and it is reviewed again. It sees Claude's commits only: a `git commit` you type in a terminal is not checked. |
| 🧠 **Your team's knowledge in every change** | Stack profiles, your organisation's rules, each repo's own `CLAUDE.md` / rules / `REVIEW.md` and a ledger of past review failures are loaded before the first edit and given to the reviewer. |
| 🙋 **You keep the decisions** | It asks before guessing, never pushes, never opens a PR, and writes the branch / PR commands for you to run. |

**Where it fits.** This is a pre-flight for the work Claude does in your session, not an enforcement layer: anyone can still commit and push without it. If your team needs a rule to hold for every change, keep it in CI (required checks, a review on each pull request, branch protection). A root `REVIEW.md` is read by the local review too, so rules your CI review applies are caught before the push.

```mermaid
flowchart TD
  A["/review-harness request"] --> C["change card<br/>why · changes · unchanged · assumptions · done when"]
  C --> D{{"your approval"}}
  D --> F["tests run → test first → code → static gates → tests run"]
  F --> H["reviewer agent"]
  H -->|"FAIL (patch): fix, tests run, re-review the fixes only"| H
  H -->|PASS| I[["commit gate hook<br/>test pass + reviewer PASS on the current files"]]
  I --> J["git commit · you do branch, push, PR"]
```

The workflow and the gate are stack-neutral. Stack rules live in profiles picked from the files a change touches — `web-frontend` (TypeScript, React, Next.js), `web-api` (NestJS, Express, FastAPI, ORMs, migrations) and `web-common` (both at once); other stacks run on the generic rules, and you can add your own with an overlay. The test step finds JavaScript, Python, Go and Rust test commands, or the `test_cmd` you register for a repo. Organisation-specific knowledge never ships with the plugin: each user keeps it in `~/.review-harness/`.

## The diet: why this harness got thin

This harness started heavy, on purpose: a planner template, a `developer` agent, a `test-runner` agent, a `reviewer` agent and a `refactor-architect`, with the main session only conducting. Using it day to day, it was **slow and expensive for what it returned**. So it was measured, and then cut — one step at a time, with each step's reasoning kept in git.

**What hurt**

- A feature took **37 minutes** (median of 38 runs), and a run with **no retry at all still took 31**. The pipeline itself was the cost, not the mistakes.
- Every hand-off started a fresh agent that **re-read the code the session had just read** to write the plan. The `developer` agent alone used **82%** of all subagent tokens.
- **58%** of runs got a reviewer FAIL, and each one **restarted the whole review**: +12 minutes per retry (31 → 43 → 78 → 268 minutes for 0, 1, 2, 3 retries).
- On a side-by-side task, plain Claude Code solved it **3 of 3 times for $0.21 in 33 s**; the harness took **$1.63 and 287 s** — 7.8× the cost, 8.7× the time.
- "Tests passed" was whatever the test agent reported.

**What changed it**

[*What I learned putting down a harness I had trimmed for a year*](https://edgelog.dev/ko/blog/harness-diet/) (EdgeLog, Dec 2026) measured five setups on the same tasks. Its best value for money was **a short rule block in `CLAUDE.md`** (2.4× plain, zero regressions in 6 runs), with a heavy harness at 5.4×. Its rule, adopted here:

> What the model can do goes into a prompt. What must hold even when the model misses it is checked outside the model.

**The steps** (each one PR, each one logged with its hypothesis, check and decision in [docs/harness-diet.md](docs/harness-diet.md))

| Step | Cut | Checked before merge |
|---|---|---|
| 0 | — (baseline: 53 runs, 8 repos) | — |
| 1 | The main session implements instead of a `developer` agent | not measured (a mistake the log records) |
| 2 | Reviewer on `opus`/`medium` unless the change is high risk | 27 of 27 planted bugs still caught |
| 3 | After a FAIL, re-review only the fixes, not the whole change | 14 of 14 verdicts right (wrong fixes described as fixes still failed) |
| 4 | **Lean flow**: 11 rules, 1 agent, a change card instead of a plan template | 1330 tests; an independent review found 6 gaps, all fixed |
| 5 | The file count no longer makes a change high risk; every re-review on `opus`/`medium` | measured: in the first 3 lean runs the reviewer took 57–77% of the time, all on `fable` |
| 6 | Tests stop pinning the wording of rules and docs | 85 lines removed; every hook and skill now checked for its doc entry |
| 7 | `/audit-rules` removed | never called in three weeks of sessions |
| 8 | `/git-branch` and `/git-pr` removed | called 0–1 times; the session ran `git` / `gh` itself when asked |

**Before → after**

| | Before | After |
|---|---|---|
| Agents | developer, test-runner, reviewer, refactor-architect | **reviewer** |
| Workflow text | ~57 KB over 8 files | **~7 KB, one file of 11 rules** |
| Plan | template with Design Check, callers, pattern, task split | **5-line change card** |
| Subagent calls per change | 3–4, all repeated on a FAIL | **1**, plus a re-review of the fixes |
| Test pass recorded by | the test agent's report | **the exit code of a run the plugin started** |
| A run with no test record | gated on the review alone | **blocked** |
| Skills | 10 | **7** |
| Reviewer time per run | 17–37 min (first lean runs, all on `fable`) | **0.5–3 min** on `opus` |
| Time from approval to commit | 30–48 min (first lean runs); 37 min median before the diet | **2–17 min** (4 normal-risk runs) |

**What was kept, and made stricter**: the commit gate, the static gates, a separate reviewer, the 3-FAIL stop. **What was dropped on purpose**: the test baseline, per-task plans for big changes, characterization tests before a refactor, the refactor proposal agent. **Measured so far**: the time rows above come from one repo and one person (n is small; see the log). **Not measured yet**: whether the lean flow beats plain Claude Code on outcomes — the side-by-side bench is the next entry.

## What's inside

**1 agent**

| Agent | Job |
|---|---|
| `reviewer` | The quality gate before Claude commits. Judges the change against the card, the rules and three evidence scripts, records its own verdict, re-reviews only the fixes after a `patch` FAIL. `fable`/`high` with probes for a high-risk first review, `opus`/`medium` otherwise and for every re-review. Never edits code. |

**7 skills**

| Group | Skill | Job |
|---|---|---|
| Work | `/review-harness` | The whole flow above, for a feature, bug fix, refactor or review |
| | `/code-review` | PASS / FAIL review of the current changes, before a push or PR |
| Git | `/git-commit` | Checks the gate, stages only the intended files, writes a Conventional Commit; never pushes |
| Knowledge | `/register-repo` | Scans a repo and adds it to your registry (stack, layout, test and check commands) after you confirm |
| | `/search-knowledge` | Up to 3 bullets per source from your recorded knowledge |
| | `/save-knowledge` | Records a lesson or decision, as the command or check to run next time |
| Upkeep | `/rtk-toggle` | Output-compression mode for the plugin's internal commands |

**5 automatic hooks**

| Hook | When | Job |
|---|---|---|
| `session-start` | session start | Summary of your knowledge and the current repo |
| `commit-gate` | before Claude runs a git command | Refuses `commit`, `merge`, `cherry-pick`, `revert`, `am`, `rebase --continue` until the gate passes |
| `pre-tool-use` | before a file edit | Asks you before `package.json`, configs, lock files or `.env*` are changed |
| `post-tool-use` | after a file edit | Runs tsc + eslint on a saved TS file (or your `check_cmd`) and reports errors at once |
| `agent-usage` | reviewer start / stop | Records the reviewer's tokens and time for `run-stats.sh` |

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

To register a repo, run `/register-repo` inside it: it scans the repo's manifests (stack, layout, path alias, test and check commands), asks up to 3 questions (role, commands, team rules) and appends the block to `repos.md` only after you confirm. The session start says when the current repo is not registered. The other files are written by hand. `repos.md` holds one block per repo in this format:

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
bash hooks/repo-rules.sh src/a.ts ../api/src/b.ts         # each touched repo's rule files and the docs they link to (reads only)
```

Knowledge gained during work can be added to the same folders with `/save-knowledge`. When the folders are empty, overlays print nothing and only the generic rules apply, with no repo matching and no organisation rules.

## Quick start

Open Claude Code in your project directory:

| Command | What it does |
|---|---|
| `/review-harness connect the payment API to the checkout screen` | Add a feature (UI included): approve the change card → implement → test → review → commit |
| `/code-review` | Review the current changes as PASS / FAIL |
| `/rtk-toggle` | Change the output-compression mode for the plugin's internal commands |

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
| reviewer | Reviews the change against the card, the rules and executed evidence. The quality gate before Claude commits | `opus` | high (`medium` below `high` risk) |

Before each review, `hooks/risk-tier.sh` scores the change `low`, `normal` or `high`. `low` and `normal` are reviewed with `opus` at `medium` effort; `high` (auth, payment, migrations, concurrency, parsers, hooks/CI/gates, found in code; docs, tests and stories are not scanned) runs `opus` at `high` effort and makes the reviewer write and run at least 2 executable probes in a temp dir. The number of changed files alone never makes a change `high`. A re-review after a `patch` FAIL always runs on `opus` at `medium` effort, with probes optional.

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
- **wall time** per run (start to done, waiting for your answers included), overall and per workflow;
- **main-session tokens** per run: the session's own usage since the run started, read from its transcript (`run-transcript.sh` remembers which one) — this is where most of the work happens since the lean flow;
- the reviewer's tokens and active minutes, and the **whole run's weighted cost** (main session + reviewer) in input-equivalent tokens (cache read x0.1, cache write x1.25, output x5), since the raw total is mostly cheap cache reads. Both start with the first session opened after installing or updating.

Use it to check whether a rule change, a profile or an overlay actually helps.

**Expected time at approval.** Under the change card's approval question the session shows `run-stats.sh --estimate <change|bugfix>`: the median and the middle half of the wall time of finished runs of that kind (this repo's when it has 5 or more, all repos' otherwise). With fewer than 5 it shows nothing rather than a guess; runs of the old flow (`feature`, `small-change`) never count.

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

- [docs/skills.md](docs/skills.md) — the 7 skills, the `/review-harness` flow, agents
- [docs/hooks.md](docs/hooks.md) — the 22 hook scripts, git policy, config-file protection and how to remove it, constraints, RTK, overlay and knowledge layout
- [CHANGELOG.md](CHANGELOG.md) — version history
- [docs/harness-diet.md](docs/harness-diet.md) — the diet log: what was removed, why, and the numbers before and after
- [skills/review-harness/SKILL.md](skills/review-harness/SKILL.md) — the workflow definition used at runtime; the parts one path needs (plan template, bugfix, retry loop, …) sit in sibling `skills/review-harness/*.md` files it reads only on that path
- [constraints.md](constraints.md) — agent rules
- [CLAUDE.md](CLAUDE.md) — maintainer rules for working on this repo (not loaded for plugin users; runtime rules live in `skills/` and `agents/`)
- [profiles/web-frontend.md](profiles/web-frontend.md) — stack-specific agent rules (TypeScript / React / Next.js), loaded per agent by tag
- [profiles/web-api.md](profiles/web-api.md) — API server rules (error mapping, validation, data integrity, access, contracts, realtime, migrations, boot), each from a real bug fix
- [profiles/web-common.md](profiles/web-common.md) — rules for a change that spans frontend and API (consumers, CORS, env config, status codes)
- [tests/run.sh](tests/run.sh) — hook smoke tests: `bash tests/run.sh` (needs `git` and `jq`; runs in CI on Linux; run it locally on macOS before a PR)

License: [MIT](LICENSE). External PRs are not accepted.
