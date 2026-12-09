---
name: review-harness
description: Single entry point for code work in a repo — feature, bug fix, refactor, or review. A short change card and the user's approval, test first, one reviewer pass, and a commit the gate allows only after a passing test run and a reviewer PASS. Use for requests (in any language) like "build this", "add this", "fix this", "why does this fail", "refactor", "review this". Not for git branch/PR creation (use /git-branch, /git-pr).
argument-hint: "[request]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/hooks/*) Bash(git status *) Bash(git diff *) Bash(git branch *) Bash(git log *)
---

# Skill: review-harness

## Session Context (injected at load — do not re-run these commands)

```!
bash "${CLAUDE_PLUGIN_ROOT}/hooks/detect-repo.sh" "$PWD" 2>/dev/null || echo "detect-repo unavailable"
```

- state dir: !`bash "${CLAUDE_PLUGIN_ROOT}/hooks/state-dir.sh" --create 2>/dev/null || echo unavailable`
- run state: !`bash "${CLAUDE_PLUGIN_ROOT}/hooks/run-state.sh" status 2>/dev/null || echo none`
- knowledge: !`bash "${CLAUDE_PLUGIN_ROOT}/hooks/knowledge-has-content.sh" 2>/dev/null && echo "has content — /review-harness:search-knowledge <topic> when the request touches a recorded area" || echo empty`
- git: branch !`git branch --show-current 2>/dev/null || echo "(no git)"` · uncommitted paths: !`git status --porcelain 2>/dev/null | wc -l | tr -d " "`

The plugin writes nothing into the repo: the card, the run state and the test log live in the state dir above.

## Org Overlay

```!
bash "${CLAUDE_PLUGIN_ROOT}/hooks/org-overlay.sh" skills review-harness 2>/dev/null || true
```

Anything printed above is organisation-specific and part of this skill; it wins where it conflicts with the rules below.

---

## Rules

You implement, test and commit yourself. Two things are checked outside you: the `reviewer` subagent judges the change, and a hook refuses `git commit` until the run state holds a passing test run and a reviewer PASS, both on the current files. Present questions and reports in the user's language.

1. **Unfinished run**: the `run state` line is not `none` → show it and ask `Resume` | `Start new`. Resume → `bash "${CLAUDE_PLUGIN_ROOT}/hooks/run-state.sh" resume` and carry on; Start new → `bash "${CLAUDE_PLUGIN_ROOT}/hooks/run-state.sh" abandon`.
2. **Ask first**: what to change or where is unclear → ask, at most 2 questions. An API whose request/response shape you do not have → ask for it; never guess a shape.
3. **Review only** (a diff to judge, no failure described): `run-state.sh start review`, rule 8, report the verdict, `run-state.sh done`. Nothing else.
4. **Bug** (a failure or symptom): reproduce it first — an existing test that fails, or a command and its output (a throwaway script outside the repo is fine; the regression test is written in rule 7) — and find the cause as `file:line`. Cannot reproduce → ask for the symptom and environment. Fix nothing before that.
5. **Change card**: before any edit, write `<state dir>/plan.md`:
   - `## Why` — the request, in one or two lines
   - `## Changes` — each file and what it gets
   - `## Unchanged` — what this deliberately leaves alone
   - `## Assumptions` — what you decided where the request was silent
   - `## Done when` — 1–4 observable outcomes, each with its check (a test name or a command)
   - a bug adds `## Cause` (`file:line` and why) and `## Regression test`
   - an API, event or shared type another repo uses changes → `## Contract`: what changes, which repos use it (`bash "${CLAUDE_PLUGIN_ROOT}/hooks/find-consumers.sh" <renamed or removed names>` searches the registered repos), whether their current calls keep working

   Show it, then ask for approval as its own last question and wait; an answer to an earlier question is not approval. Under that question put the line `bash "${CLAUDE_PLUGIN_ROOT}/hooks/run-stats.sh" --estimate <change|bugfix>` prints, as it is; it prints nothing until 5 runs of that kind have finished, and then say nothing about time — never estimate from your own judgement. Exception: at most 3 files, no new export, route, endpoint, event or store, and not a bug → show the card and go on.
6. **Start**: `bash "${CLAUDE_PLUGIN_ROOT}/hooks/run-state.sh" start <change|bugfix>`, then `bash "${CLAUDE_PLUGIN_ROOT}/hooks/run-state.sh" tests run` once before the first edit, from the package directory you will change in a monorepo. A slow suite: raise the Bash tool's timeout (up to 600000 ms); a run the tool kills records nothing. Failures there predate the change: name them and ask the user to choose — fix them first, or go on and, once the reviewer has passed the final files, let the user waive them with `run-state.sh override "<their reason>"` (only on their word: an override passes the gate for the files it was recorded on).
7. **Implement**: first the rules — run `bash "${CLAUDE_PLUGIN_ROOT}/hooks/extract-constraints.sh" developer "$(bash "${CLAUDE_PLUGIN_ROOT}/hooks/detect-profile.sh" <Changes files>)"` and follow its output; run `bash "${CLAUDE_PLUGIN_ROOT}/hooks/repo-rules.sh" <Changes files>` from the directory you started in, before any `cd`, and read each rule file it lists that is not marked `auto-loaded`. Then the test (a bug: the regression test, which must fail for the `Cause` before the fix), then the code — only what the card says. Then `bash "${CLAUDE_PLUGIN_ROOT}/hooks/static-gates.sh"` and fix every `hard` hit. Then `run-state.sh tests run` until it passes. No test command (`tests: none`) → show the user the `Done when` checks and their results, and record `run-state.sh tests manual-confirmed` only after they say yes. Never edit the test script or `test_cmd` to make a run pass.
8. **Review**: run `bash "${CLAUDE_PLUGIN_ROOT}/hooks/risk-tier.sh"` and spawn `review-harness:reviewer` (bare `reviewer` if the namespaced type is not listed). Its prompt: the output of `bash "${CLAUDE_PLUGIN_ROOT}/hooks/extract-constraints.sh" reviewer "$(bash "${CLAUDE_PLUGIN_ROOT}/hooks/detect-profile.sh")"` as it is, `plan_path: <state dir>/plan.md` (none for a review-only run), `risk: <tier>` and its `reason:` lines, the command `bash "${CLAUDE_PLUGIN_ROOT}/hooks/run-state.sh" verdict <PASS|FAIL> [FAIL issue categories...] --by reviewer`, and a handoff of `changed_files`, `test_status` and `assumptions`. Risk `low` or `normal` → spawn it with `model: "opus"` and `effort: "medium"`; `high` or a script failure → no override. Its reply has no `review: … recorded` line → spawn it once more; still none → stop and tell the user the review was not recorded. Never record a verdict yourself.
9. **FAIL**: every issue `patch` → fix them, `run-state.sh tests run`, and spawn `reviewer` again with `model: "opus"` and `effort: "medium"` whatever the risk tier, the same prompt plus a `## Re-review` block: each issue line as it wrote it, followed by `fix: <issue id> -> <file:line> <what changed>`. A `replan` issue → update the card, get approval again, then a full review. An issue you can show is wrong (file:line, test output) → change nothing, show the user the issue and your evidence, and let them decide. `run-state.sh` prints `LIMIT REACHED` → stop and report the open issues; if the same issue failed every time, ask whether the card is wrong.
10. **Commit**: `/review-harness:git-commit`, then `run-state.sh done`. Never push, never create a branch or PR: name the user's next step (`/git-branch`, `/git-pr`, `git push -u origin <branch>`). List the reviewer's `defer` issues in the report.
11. **Lessons**: a mistake worth not repeating → offer `/review-harness:save-knowledge`, with the lesson written as the exact command or check to run next time.
