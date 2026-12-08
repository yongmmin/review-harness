# Skills and Agents details

Detailed description moved out of the [README](../README.md). The reference documents at runtime are each `skills/*/SKILL.md`, the situational files next to `skills/review-harness/SKILL.md`, and `agents/*.md`.

## `/review-harness` flow

1. **Unfinished Run Gate** — a run left open in this work tree is shown first: `Resume` or `Start new`. The rtk mode needs no question: `standard` when the `rtk` binary is installed, else `off`; an inline `--rtk=<mode>`, `REVIEW_HARNESS_RTK` or `/rtk-toggle` overrides it (off/standard/aggressive/git-only)
2. **Active Repo Gate** — `hooks/detect-repo.sh` matches cwd → repo. If there is no registry (`~/.review-harness/knowledge/<org>/repos.md`) it proceeds with the generic rules; for code work in a repo that is not registered (or with no registry at all) it offers `/register-repo` once per work tree; choosing to continue records `register-declined` in the state dir so it is not asked again
3. **Intent** — `review`, `bugfix`, `refactor` or `feature`. When what to change or where is unclear, up to 2 questions before planning. The organisation overlay can add items
4. **Plan Gate** — writes `plan.md` to `~/.review-harness/state/<repo-id>/`, reports the full path, and waits for user approval (skipped on the Small change path)
5. **Workflow execution** — a different chain per intent (feature/bugfix/refactor/review) or the Small change path. A bugfix reproduces the failure and records its cause before any fix, and never takes the Small change path. UI work is handled as feature
6. **`[DONE]`** — automatic up to git-commit; after that it is in the user's hands

The core `skills/review-harness/SKILL.md` keeps the gates, routing, agent spawning, handoff schema, run state and review gate. Each part only one path needs sits in a sibling file the core names in a `→ read` line, read only on that path: `register-offer.md` (step 2), `api-spec.md` (step 4: an API whose shape is unknown, or a pasted `## Contract` block), `plan-gate.md` (step 4: plan template and its rules), `small-change.md`, `direct.md`, `bugfix.md` and `retry.md` (step 5: Small change, a Feature the main session implements, Bugfix, retries after a failure).

## 10 Skills

The entry point + auxiliary commands. All can be called as `/<skill-name>`. Every skill has the organisation overlay injected at load via `hooks/org-overlay.sh skills <name>` (if absent, only the generic rules apply).

### Entry point (1)

- **`/review-harness`** — the single public entry point. Unfinished Run Gate → Active Repo Gate → Intent → Plan Gate → workflow execution

### Context / knowledge (3)

- **`/register-repo`** — registers the current repo: `hooks/scan-repo.sh` proposes the `repos.md` block from the repo's files (stack, layout, path alias, `test_cmd`, `check_cmd`, workspaces), up to 3 questions fill in role, commands and team rules (`special`), and the block is appended to the registry only after the user confirms. An already registered repo is shown, not changed

- **`/save-knowledge`** — routes organisation-specific learnings to `~/.review-harness/knowledge/<org>/*.md` and only truly cross-project ones to `~/.review-harness/wisdom/*.md`
- **`/search-knowledge`** — returns only 3 or fewer bullets per source from `~/.review-harness/knowledge/` (`index.md`, `<org>/*.md`) and global wisdom. If knowledge is empty, the call itself is skipped

### Review (1)

- **`/code-review`** — 4 general categories (correctness/performance/design/scope). Outputs PASS/FAIL. The organisation overlay can add FAIL gates

### Git (3) — **all user-driven**

- **`/git-branch`** — lists existing branches → selects a base (main/stage/production, etc.) → asks for the name → prints the `git checkout -b` command. **Never runs it**
- **`/git-commit`** — runs automatically when `run-state.sh check` passes (a reviewer PASS record for the current work tree and no failed or unconfirmed test result, or a recorded user override). Generates a Conventional Commit message, protects .npmrc/.env, forbids --no-verify
- **`/git-pr`** — generates the title + body + `gh pr create` command + prefilled GitHub compare URL. **Never runs `gh`**

### Plugin operations (2)

- **`/audit-rules`** (`/review-harness:audit-rules`) — runs `hooks/audit-rules.sh` (stale registry versions, missing paths, version-bound overlay rules, duplicate rules, constraint budget, ledger size, age and missing heading), reads only the cited lines, judges `version-rule` and `duplicate` findings, and reads the org overlay and the profiles' `#review` sections once for rules that contradict each other — also when the script finds nothing. Proposes at most 10 numbered edits (file:line, old → new, or delete) and applies only the ones you approve, only under `~/.review-harness/` — never the plugin's files, never git. Ledger GC follows the `constraints.md` header rule
- **`/rtk-toggle`** (`/review-harness:rtk-toggle`) — toggles the output compression mode of plugin-internal Bash calls (off/standard/aggressive/git-only). No effect on other projects (plugin-scoped)

## Git steps (user-triggered)

After the work is complete, the user explicitly:

```
/git-branch
```
→ The plugin lists the current branches → selects a base via AskUserQuestion (main/stage/production, etc.) → asks for the new name → prints the command (the user runs it themselves)

```
git push -u origin <branch>
```
→ The user does this themselves

```
/git-pr
```
→ The plugin prints the title + body + `gh pr create ...` command + prefilled GitHub compare URL (the user copies and runs it)

## `/git-pr` output

### Included automatically in the PR body

- **Summary** — why (up to 4 bullets)
- **Changed Areas** — where (folders/modules)
- **Test Plan** — checkboxes
- **QA** — only when the organisation overlay requires it (e.g. QA document update details)
- **Related** — Issue / Plan links

### Example output

```
## PR Ready

### Title
feat: add user-login-form with React Hook Form

### Body
<full markdown>

### Command to run (copy-paste)
gh pr create --base main --head feat/user-login-form ...

### Prefilled URL (browser fallback)
https://github.com/<owner>/<repo>/compare/main...feat/user-login-form?expand=1&title=...&body=...

### Reminders
- Push the branch first if you haven't: git push -u origin feat/user-login-form
```

## 4 Agents

Uses a model alias per role — `fable`/`opus` (YAML frontmatter `model:` + `effort:` + `color:`, including tool scoping). Each agent receives only the `constraints.md` and `profiles/<name>.md` sections it needs (the full files are not passed). Skills pass the output of `detect-profile.sh` — the profiles that match the changed files (developer / refactor-architect: the plan's Affected Files; reviewer: the review target) — and an empty selection loads no stack rules. If an organisation overlay (`~/.review-harness/org/agents/<agent>.md`, `#org` in `~/.review-harness/org/constraints.md`) exists, it is appended to the `hooks/extract-constraints.sh` output and passed along.

| Agent | Role |
|---|---|
| **developer** | TDD RED→GREEN implementation + API integration (handles types → hook/service → UI states inline). Follows the `Reuse` item of `plan.md` |
| **reviewer** | Judges the change against the plan, the repo's own rules and three evidence scripts (static gates, change context, repo rules). The single quality gate before commit. FAILs if `Reuse` in `plan.md` is empty, `[goal]` when a `Done When` item is unmet or new code is a stub or never called, `[scope]` for an `Out of Scope` edit, `[contract]` when a file in `Callers/Consumers` is neither changed nor marked `no change needed`, or a `breaking` `## Contract` lists no consumers or leaves a consumer repo with hits unaddressed. Every issue carries `route: patch \| replan \| defer`; `defer` is never a FAIL reason |
| **test-runner** | Records a baseline of already-failing tests before developer, then runs tests (only new failures count), the `Done When` command checks and one whole-project check (`check_cmd` or `tsc --noEmit`), and records the result in `run-state.json`. No fake PASS in repos without tests configured (`no_tests_configured`) |
| **refactor-architect** | Detects pattern duplication + proposes extractions (writes `plan.md` only) |
