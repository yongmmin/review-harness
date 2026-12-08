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

## Candidates

Largest expected effect first. Each becomes a step entry when its PR opens.

1. Main session implements by default; `developer` and `plan.md` only when `risk-tier.sh` says `high`. Step 1 did the `developer` half.
2. Reviewer at `opus` / `medium` for `normal` risk; `fable` / `high` and executed probes only for `high`.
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
