# Skills and Agents details

Detailed description moved out of the [README](../README.md). The reference documents at runtime are each `skills/*/SKILL.md` and `agents/reviewer.md`.

## `/review-harness` flow

`skills/review-harness/SKILL.md` is a block of 11 rules the session follows itself; there is no orchestration layer and no sibling file. The rtk mode needs no question: `standard` when the `rtk` binary is installed, else `off`; `/rtk-toggle` changes it.

1. **Unfinished run** — a run left open in this work tree is shown first: `Resume` or `Start new`
2. **Ask first** — up to 2 questions when what or where is unclear; an unknown API shape is asked for, never guessed
3. **Review only** — a diff to judge: the reviewer's verdict is the output
4. **Bug** — reproduce and find the `file:line` cause before any fix
5. **Change card** — `<state dir>/plan.md` with `Why`, `Changes`, `Unchanged`, `Assumptions`, `Done when` (a bug adds `Cause` and `Regression test`; a change another repo uses adds `Contract`). Approval is asked as its own last question. A change of at most 3 files with no new public interface, not a bug, goes on without waiting
6. **Start** — `run-state.sh start`, then `run-state.sh tests run` to see what already fails
7. **Implement** — developer rules (`extract-constraints.sh developer`), repo rules (`repo-rules.sh`), test first, `static-gates.sh`, `tests run` until it passes
8. **Review** — `risk-tier.sh`, then the `reviewer` agent (`opus`/`medium` below `high`)
9. **FAIL** — `patch` issues: fix and re-review the fixes only; `replan`: new card and approval; 3 FAILs stop the run
10. **Commit** — `/git-commit`, then `run-state.sh done`; branch, push and PR stay with the user
11. **Lessons** — offer `/save-knowledge`, written as the command or check to run next time

## 10 Skills

The entry point + auxiliary commands. All can be called as `/<skill-name>`. Every skill has the organisation overlay injected at load via `hooks/org-overlay.sh skills <name>` (if absent, only the generic rules apply).

### Entry point (1)

- **`/review-harness`** — the single public entry point: the rule block above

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

## 1 Agent

| Agent | Role |
|---|---|
| **reviewer** | Judges the change against the change card, the repo's own rules and three evidence scripts (static gates, change context, repo rules). The single quality gate before commit; records its verdict with `run-state.sh verdict`. After a `patch`-only FAIL it re-reviews the fixes only |

`model: fable`, `effort: high` in its frontmatter; `/review-harness` and `/code-review` spawn it with `opus` / `medium` unless `risk-tier.sh` says `high`. It receives the `extract-constraints.sh reviewer` output (its `constraints.md` and profile sections, the organisation overlay and the `ledger:` path).
