# Harness diet log

A running record of what this plugin removes, why, and what the numbers did. One entry per step, added in the
same PR as the change, so `git log -- docs/harness-diet.md` reads as the history of the diet.

## Why

The plugin is slow and expensive for what it returns. A feature run takes about 37 minutes, and the one
side-by-side run on record cost 7.8 times a plain Claude Code session that solved the same task.

The direction follows ["What I learned putting down a harness I had trimmed for a year"](https://edgelog.dev/ko/blog/harness-diet/)
(EdgeLog, 2026-12-05). Its rule, which this log adopts:

- What the model can do goes into a prompt.
- What must hold even when the model misses it is checked outside the model.

Applied here: the commit gate, the static gates and the run state are checks outside the model and stay. The
forced procedure around them (a subagent to implement, a subagent to review, a plan file for every feature) is
what each step below puts on trial.

## How a step is recorded

```
### Step N — <what was removed or replaced> (<date>, PR #<n>)

- Hypothesis: <what should hold without it>
- Change: <files>
- Before / after: <metric, n, period>. Split at the PR's merge time, never by line order
- Confounders: <model change, task mix, n too small, ...>
- Decision: kept | reverted | changed to <...>
```

A step with no measurement yet says so and is filled in later by a commit that touches only its entry.

## Baseline (2026-12-08, plugin 0.7.0, `f532c2e`)

Source: the per-user run log (`runs.jsonl`), 53 runs over 8 repos, 2026-11-16 to 2026-12-08, printed by
`hooks/run-stats.sh`. Wall time includes waiting for the user's plan approval. Token and agent figures cover
subagents only (35 runs carry them); the main session is not measured.

| Metric | Value |
|--------|-------|
| Wall time per run, median | 36.4 min |
| Feature runs (38), median and middle half | 37.1 min, 21.6–87.7 |
| Small-change runs (7), median | 4.0 min |
| First review PASS | 39% (20/51) |
| Runs with a reviewer FAIL | 58% (31/53) |
| FAIL categories | correctness 33, goal 12, design 5, performance 4, others 10 |
| Ended `done` / `abandoned` / `limit` | 48 / 3 / 2 |

Wall time by retries:

| Retries | Runs | Median wall time |
|---------|------|------------------|
| 0 | 22 | 31.0 min |
| 1 | 22 | 43.4 min |
| 2 | 7 | 77.8 min |
| 3 | 2 | 267.8 min |

Per agent (medians over the 35 runs):

| Agent | Share of subagent tokens | Active time | Output tokens | Tool calls |
|-------|--------------------------|-------------|---------------|------------|
| developer | 82% | 621 s | 47,080 | 36 |
| reviewer | 17% | 436 s | 31,089 | 26 |
| test-runner | under 1% | 61 s (2 spawns) | 2,862 | 9 |

Against plain Claude Code (`bench/README.md` → Developer-side bench, Run 1, case `dev-unwired`, Opus):

| Arm | Solved | Median cost | Median wall time |
|-----|--------|-------------|------------------|
| plain | 3/3 | $0.21 | 33 s |
| harness | 1/1 finished (2 void) | $1.63 | 287 s |

Reading:

- **The base pipeline is the cost, not only the retries.** A run with no retry still takes 31 minutes.
- **The main-session path is 9 times faster** (4.0 against 37.1 minutes), but it has only handled changes of at
  most 3 files, so the gap also holds the difference in task size.
- **A review writes two thirds as much as the implementation** (31K against 47K output tokens).
- **The harness-to-plain ratio rests on one valid harness run** of a case plain solves every time. It shows the
  price on that case, nothing about what the harness adds.

## Method review (2026-12-08, after step 1)

A second reading of the article against what steps 0–1 did. Three corrections.

1. **Measure before the cut, not after.** The article's loop is: compare, remove one thing, check that the
   outcomes hold, then keep the removal. Step 1 was merged on a hypothesis, which is the judgement-based trimming
   the article says kept its author both timid and wrong. From step 2 on, a step names the check it ran before
   merge. The production run log cannot be that check: it has time and reviewer verdicts, and a reviewer verdict
   is a model's opinion of the work, not an outcome.
2. **Choose what to cut by the outcome it protects, not by what is slow.** The baseline ranks agents by time. The
   article first lists what the harness is for, then tests each part against that list. This plugin's list, taken
   from what its gates and rules exist to do:

   | Outcome | How it can be checked |
   |---------|-----------------------|
   | The change does what was asked | hidden acceptance tests (`bench/cases-dev`) |
   | Existing behaviour is not broken | base tests of the fixture; the test baseline in real runs |
   | A defect in the change is caught before commit | planted-bug cases (`bench/cases`) |
   | The user decides before code is written | approval asked before the first edit (bench driver transcripts) |
   | The repo's own rules are followed | `static-gates.sh` hits on the result |
   | Cost, wall time, and how much the user has to read | `cost_usd`, `wall_s`; reading volume is not measured yet |

3. **Removing a feature is not removing its purpose.** The article moved approval, test writing and review into
   prompt instructions, and removed the verifier agent, automatic repetition and the forced step order. Here the
   reviewer verdict is a model's judgement that the commit gate treats as a must-hold condition, followed by up
   to 3 automatic retries. The deterministic half of the gate (tests ran and passed, code unchanged since) is the
   part the article would keep outside the model. Whether the reviewer's FAILs (58% of runs) are real defects is
   the open question that decides how much of that loop stays, and nothing recorded so far answers it.

Also from the article: a small harness is not free (its rules-only arm cost 2.4 times plain), and its test
procedures may still earn their cost (the old harness's tests caught more planted defects than the lean one's).
The target is not plain's price.

## Step 4 — the lean flow (2026-12-08)

- Why: after steps 1–3 a feature run still loaded about 57 KB of rules, spawned 3–4 subagents, called 16 hook
  scripts and updated the run state about 11 times. The steps had trimmed parts of the pipeline and left its
  shape. The article's lean harness, which held its outcomes at 3.3x plain against the old harness's 5.4x, is a
  rule block, git hooks and a merge command.
- Change: `skills/review-harness/SKILL.md` becomes 11 rules the session follows itself; `developer`, `test-runner`,
  `refactor-architect` and 7 sibling files are removed; the plan becomes a short change card approved as its own
  question; `run-state.sh tests run` runs the tests and records the result from the exit code.
- What stays outside the model: the commit gate (a test pass the plugin recorded and a reviewer PASS, both on the
  current files), `static-gates.sh`, the reviewer as a separate agent, the 3-FAIL limit.
- Knowledge: kept. The session loads the implementer rules (profiles, `#code-rules`, the ledger, the organisation
  overlay) and each repo's rule files before the first edit; the reviewer gets its rules and the ledger path as
  before. Lessons are offered to `/save-knowledge` as the command or check to run next time, the form the article
  found to work without a memory program.
- Check before merge: none on outcomes. This is the step the developer-side bench exists for, and it needs the
  user's token. What was checked: the test suite (the gate, `tests run` pass / fail / no command, the rule block
  pinned line by line) and an independent read of the new rules against the scripts.
- Stronger than before in three places: a test pass used to be whatever `test-runner` reported, and now only the
  exit code of a run the plugin started can record one; `none` (no test command) can no longer be recorded by
  hand, which closed a `none` + `manual-confirmed` bypass; and a run with no test record at all is blocked (it
  used to be gated on the review alone).
- Found by the independent read and fixed before merge: the no-record bypass above, the hand-recorded `none`, a
  monorepo package whose tests the repo root could not find (the current directory is tried first now), watch
  modes (`CI=1`, no stdin), a slow suite the Bash tool kills (the rule says to raise the timeout), the order
  between reproducing a bug and the card, and an override recorded before the first edit that stopped counting
  after it (the rule now asks for it on the final reviewed files).
- Lost on purpose: the test baseline (a failure that predates the change now blocks the commit until fixed or
  overridden, instead of being ignored), the Design Check (Reuse, Callers/Consumers, Pattern), per-task plans
  for large changes, characterization tests before a refactor, the refactor proposal agent.
- After: wall time per run against the baseline's 37.1 minutes (feature) and 4.0 minutes (small change); the
  first-review PASS rate (39%); the share of runs that end `limit` or `abandoned`.
- Decision: kept, pending the outcome bench. Revert by reverting this PR.
- Left for a later step: `extract-constraints.sh` and `audit-rules.sh` still know the removed agent names, and
  the tag tables in `constraints.md`, the profiles and `docs/hooks.md` still name them.

### Measurement for steps 1–4 (2026-12-09)

Before this, the run log held subagent tokens only. After step 4 the session does the work, so "tokens per run" would
have fallen to the reviewer's share whatever the real cost. Runs now also carry `main` (the session's own tokens since
the run started) and `run-stats.sh` prints the whole run's weighted cost; that is the figure to compare against the
baseline's subagent cost, with the caveat that the baseline never counted its own main session. The expected time
at approval is back, from lean-flow runs only.

## Step 5 — the file count no longer picks the expensive review; re-reviews on `opus` / `medium` (2026-12-09)

- Why: the first 3 lean-flow runs (one repo, 2026-12-09) took 29.6, 48.3 and 36.1 minutes. The reviewer took 17.0,
  37.2 and 22.2 of them (57%, 77%, 61%). All 8 reviews were `high` and ran on `fable` / `high` with probes: first
  reviews 8.8–9.7 minutes, re-reviews 5.3–19.1 minutes (median 8.1). The high reason was `10+ files changed` alone
  in 2 runs; the third also had a parser word. Counted files include tests and docs, so a change and its tests
  reached 10 easily. One `normal` review in the same repo that day, on `opus` / `medium`, took 33 seconds.
- Hypothesis: the file count says how much there is to read, not how risky the change is; the risk words and
  paths already catch auth, payment, concurrency, parsers, migrations and hooks/CI. A re-review judges listed
  issues and the lines that fixed them, after the plugin reran the tests, which `opus` / `medium` did right in
  14 of 14 cells (`bench/README.md` → Run 6).
- Change: `hooks/risk-tier.sh` drops the `10+ files` rule (and `--paths` its `10+ paths`);
  `skills/review-harness/SKILL.md` rule 9 spawns every re-review with `opus` / `medium`; `agents/reviewer.md`
  makes probes optional in a re-review.
- Check before merge: the test suite. No new bench run: the first-review cases (Run 5, `opus` / `medium`, 27 of
  27) and the re-review cases (Run 6) already cover the model this step moves to.
- Lost on purpose: a large change with no risk word gets one `opus` / `medium` review instead of `fable` with
  probes, and a fix to a high-risk change is checked by the tests and an `opus` read, not by new probes.
- Confounders: n=3, one repo, one person; 2 of the 3 runs needed two re-reviews, which this step makes cheaper
  but does not explain (are those FAILs real defects? still candidate 5).
- After: reviewer share of wall time and wall time per run on the next lean-flow runs, against the 57–77% and
  29.6–48.3 minutes above.
- Measured after (2026-12-09, same repo, split at the merge of PR #57): 4 `normal` runs, reviewer 0.5–3 minutes per
  run (all on `opus`), approval to commit 2–17 minutes. One more run scored `high` on a false hit (`data-event-role`
  read as an auth term, fixed in 0.9.5) and spent 14 minutes in a `fable` review, plus 18 minutes waiting on a
  permission prompt; its re-review took 22 seconds. n is small and one person drove every run.
- Decision: kept.

## Step 6 — tests stop pinning the wording of rules and docs (2026-12-09)

- Why: maintenance. Of the suite's 917 assertion lines, about 170 read markdown, and many of those only checked that
  a sentence was still there: a rule's wording, a README example, a changelog entry, a sentence that had been
  removed. They never show that the model follows a rule, and every rewording broke them (the lean flow had to
  touch 175).
- Kept: what a script or another file depends on. Commands and flags the rules tell the session to run
  (`run-state.sh" tests run`, `--estimate`, the verdict command), section headings another file names
  (`## Re-review`, `## The Card Is the Contract`, `## Contract`), the reviewer's output formats (the issue route,
  `probes: N run, K failed`), model and effort values in spawn rules, the reviewer's tool list, references to removed
  files and agents, the skill size cap, and the hook and skill counts.
- Changed: the per-script `docs/hooks.md` row checks and the `docs/skills.md` entry checks became two loops over
  every hook and skill, so a new script without a doc row now fails (before, only the 6 pinned ones did).
- Removed: 85 lines (wording of rules, README and docs, changelog entries, sentences already deleted, two checks
  that passed trivially because the line they grepped was gone). Assertion lines 917 → 847; assertions run 1,342 →
  1,302 with the loops.
- Not changed: run time (83 s before and after: the time is in the script tests, which all stay).
- Decision: kept.

## Step 7 — `/audit-rules` removed: never used (2026-12-09)

- Why: maintenance. A count of every Claude session on the author's machine (the plugin's own development sessions
  left out, about three weeks) found no call of `/audit-rules` or `hooks/audit-rules.sh`. It was the largest unused
  part: a 220-line script, a skill and 160 lines of tests.
- Change: `skills/audit-rules/`, `hooks/audit-rules.sh` and their tests removed; README, `docs/skills.md`,
  `docs/hooks.md` and the ledger note in `constraints.md` updated. Skills 10 → 9, hook scripts 23 → 22.
- Looked at and kept, with the reason:
  - `/search-knowledge`, `/save-knowledge`: never called, but an unused skill costs only its description (about
    200 tokens a session for both), the knowledge files they serve were read directly 16 times, and knowledge stays
    by decision.
  - `/register-repo`, `/rtk-toggle`: setup steps for a new user; one user's count cannot judge them.
  - `find-consumers.sh`: never called, because no change in that period touched an API another repo uses. It is the
    tool for exactly that check.
  - `/git-branch`, `/git-pr`: called 0–1 times, but the user's organisation overlay customises both (integration
    branch names, a QA section in PR bodies). Left for the user to decide.
- Lost on purpose: the drift report (stale stack versions in the registry, version-bound or duplicate rules, ledger
  size and age). The ledger's 3072-byte limit stays in `constraints.md`; nothing checks it now.
- Decision: kept.

## Step 8 — `/git-branch` and `/git-pr` removed (2026-12-09)

- Why: called 0–1 times in the same three-week count as step 7. When the user wanted a branch or a PR they asked the
  session ("make a branch and commit", "open the PR") and it ran `git` and `gh` itself, so the two skills, and the
  organisation rules attached to them, were never applied.
- Change: `skills/git-branch/` and `skills/git-pr/` removed (290 lines). The flow's last rule, `/git-commit` and the
  docs now name the plain commands (`git checkout -b`, `git push -u origin`, `gh pr create`). The old symlink cleanup
  in `install.sh` keeps the names. Skills 9 → 7.
- The organisation rules move, outside this repo: the integration branch names and the QA section a `qa_blocking`
  repo's PR body needs go into the `/review-harness` overlay, next to its push/PR rules, which the session already
  reads; the two old overlay files go to the overlay's `retired/` folder.
- Lost on purpose: a branch-name prompt with a base picker, and a ready-made compare URL.
- Decision: kept.

## Step 9 — docs, tests and stories stop picking the expensive review (2026-12-23)

- Why: the first real-repo runs (2026-12-17 to 21, two repos) were reviewed `high` almost every time, on `fable`
  with probes: 7 verdicts and 37 reviewer minutes in one run, 68 in another. The reasons named an e2e spec, a doc
  path, Storybook stories and a policy text alongside the auth code itself.
- Change: `hooks/risk-tier.sh` no longer scans the path or the added lines of a doc, test or story for risk words;
  `e2e/` joins the test folders. Migration and hook/CI/gate paths are unchanged.
- Check: the 11 commits of those days rescored, each against its parent. `high` 6 → 5: an e2e-only change that
  named `credentials` drops to `normal`. The other 5 change auth code (`SignIn.tsx`, `session.ts`, the auth form
  components) and stay `high`, as they should.
- What it does not fix: a risk word in plain text of a code file (a privacy-policy constant named `payment`) still
  counts, and a real auth change still gets the expensive review. That cost is step 10's.
- Decision: kept.

## Step 10 — a high-risk review runs on `opus` / `high` instead of `fable` (2026-12-23)

- Why: in the real-repo runs of 2026-12-17 to 21, the `high` reviews that did not fall in step 9 were real auth
  changes, and each ran on `fable`: 37 and 68 reviewer minutes in two runs. Opus 5.6 came out at half Fable 5.2's
  price per token ($4 / $20 against $8 / $40 per million).
- Change: `agents/reviewer.md` frontmatter `model: fable` → `opus`. Effort `high` and the 2 executable probes stay,
  so the high-risk review still differs from the `medium` one. Nothing else in the routing changes.
- Check before merge: none new. `bench/README.md` Run 5 had `opus` at `medium` catch 27 of 27 planted bugs, the
  same as Fable; this step runs `opus` one effort level higher.
- What the check does not show: those cases are within both models' reach. A defect only Fable would catch on a
  hard auth change is not measured, and Opus 5.6 itself has not been benched here.
- After: reviewer minutes per spawn on `high` runs started after this PR's merge, against the 4.7 and 13.7 minutes
  per spawn of the two runs above, and defects the user finds after a high-risk PASS. Revert the frontmatter to
  `fable` if one shows up that the old review would plausibly have caught.
- Decision: kept, pending the measurement.

## Step 11 — CI runs once per PR, on Linux only (2026-12-23)

- Why: every PR ran 4 CI jobs, the same suite twice (its `push` and its `pull_request` run) on Linux and macOS. The
  macOS job took about 3 minutes against 1 on Linux, and on PRs #64 and #65 one of the two macOS jobs was never
  picked up by a runner and showed as failed.
- Change: `.github/workflows/test.yml` runs on `push` to `main` and on `pull_request`, on `ubuntu-latest` alone.
  4 jobs per PR → 1.
- Kept: the Linux job. The GNU/BSD differences in `.claude/rules/shell-hooks.md` (bash 4 locale, Linux env size)
  failed on Linux only, which a Mac cannot show.
- Lost on purpose: CI on macOS. It repeated the local `tests/run.sh` run the maintainer makes on a Mac before each
  PR; a PR made without that run is not tested on macOS.
- Decision: kept.

## Candidates

Largest expected effect first. Each becomes a step entry when its PR opens.

1. Main session implements by default; `developer` and `plan.md` only when `risk-tier.sh` says `high`. Step 1 did the `developer` half.
2. Reviewer at `opus` / `medium` for `normal` risk; `fable` / `high` and executed probes only for `high`. Done in step 2.
5. What a FAIL costs: a full second review (and a third) after each fix. Step 3 narrowed the second review. Still open: are the FAILs real defects?
6. A lighter arm for `bench/dev-run.sh` (rules and gates, no forced steps), and the 4 planned `cases-dev` cases, so a step can be checked on outcomes before it merges. Needs the user's `CLAUDE_CODE_OAUTH_TOKEN`.
3. One prompt line for the implementer: run the `Done when` check and paste its result before review.
4. Untouched: `commit-gate.sh`, `static-gates.sh`, `run-state.sh`, `test-runner`.

## Steps

### Step 1 — the main session implements a feature instead of `developer` (2026-12-08)

- Hypothesis: with the plan, the developer's rules and the static-gates self-check in the main session, a feature
  that is not high risk reaches the same reviewer verdicts without a second agent re-reading the code the plan
  was written from. Expected: feature wall time down by a good part of the developer's 621 s; first-review PASS
  not lower than 39%.
- Change: `skills/review-harness/SKILL.md` (the `Implementer` rule and the Feature section), new
  `skills/review-harness/direct.md`. `developer` still implements a feature `risk-tier.sh --paths` scores `high`,
  every bugfix and every refactor.
- Narrower than candidate 1: `plan.md` and the approval wait stay. Dropping them is a second variable and gets its
  own step.
- Before / after: not measured yet. After = feature runs started after this PR's merge that have no `developer`
  entry in their agents, against the baseline's 38 feature runs.
- Confounders: the main session's tokens are not in the run log, so "tokens per run" will fall by the developer's
  whole share whether or not the work got cheaper; read wall time, the first-review PASS rate and the bench's
  `cost_usd` instead. The main session may run a costlier model than the developer's `opus`. High-risk plans stay
  with `developer`, so the two groups differ in task mix. A run whose agent telemetry failed has no agents at all: count a run as
  "after" only when it has agents and none is `developer`. The time estimate shown at plan approval pools the old
  feature runs and overstates the new path until enough new runs exist.
- Decision: kept, pending the measurement.

### Step 2 — a `normal` change is reviewed on `opus` / `medium` (2026-12-08)

- Hypothesis: the cheaper reviewer catches what the `fable` / `high` one catches on a change that is not high
  risk.
- Check before merge: `bench/README.md` → Run 5. The 9 planted-bug cases, 3 runs each, on `opus` / `medium`:
  27 of 27 caught, intended category 9 of 9 on the plan-based cases. Fable caught 27 of 27 in Run 4.
- Change: `skills/review-harness/SKILL.md` → Agent Spawning and `skills/code-review/SKILL.md`. `high` keeps
  `fable` / `high` and the probes; a `risk-tier.sh` failure keeps the frontmatter.
- What the check does not show: these cases are within both models' reach, so it shows no loss on them, not
  equality on harder changes. The evidence scripts did not run in the bench.
- Expected effect: cost, not time. A bench review takes 13–27 s on either model; a real one takes a median of
  436 s. The time is in what a real review does (scripts, repo rules, a larger diff) and in the retry it starts
  on a FAIL, and this step touches neither.
- After: reviewer share of tokens and active time in runs started after this PR's merge, against 17% and 436 s.
  Watch the first-review PASS rate (39%) and the FAIL categories: a jump in PASS with fewer `correctness` FAILs
  would mean the cheaper reviewer misses more, not that the code got better.
- Decision: kept. Revert to the frontmatter for `normal` if real runs show commits passing review with defects
  the user finds later.

### Step 3 — a re-review after a patch instead of a second full review (2026-12-08)

- What it cuts: automatic repetition. 31 of 53 runs had a reviewer FAIL, and every retry ran the whole review
  again: about 12 more minutes per retry (31.0 → 43.4 → 77.8 minutes for 0, 1 and 2 retries).
- Hypothesis: after a FAIL whose issues were all `patch`, checking that each issue is gone and reading the fixed
  lines is enough, because the rest of the change was reviewed and the whole test suite runs again anyway.
- Check before merge: `bench/README.md` → Run 6. 7 cells, 2 runs each: correct fixes passed 6 of 6, wrong fixes
  failed 6 of 6, a fix that added a defect in its own lines failed 2 of 2.
- Change: `agents/reviewer.md` → `## Re-review`; `skills/review-harness/retry.md`. A `replan` issue still brings
  a full review, and `static-gates.sh` still runs in a re-review.
- What the check does not show: a defect a fix causes outside the lines it touched (left to the tests), and how
  much wall time a re-review saves on a real change.
- After: wall time of runs with 1 retry against the baseline's 43.4 minutes, and reviewer active time per spawn
  in those runs.
- Decision: kept.
