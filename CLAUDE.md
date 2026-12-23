# review-harness Maintainer Rules

Maintainer file for working on this repository. Claude Code does not load a plugin's root `CLAUDE.md` for plugin users, so nothing here reaches a consumer session. Consumer runtime rules live in `skills/` and `agents/` (hooks enforce them); a rule a consumer session needs goes into the one skill or agent that acts on it, never only here. Human docs belong in `README.md`, `docs/`, and `CHANGELOG.md`.

---

## Where Consumer Rules Live

- The whole `/review-harness` flow → `skills/review-harness/SKILL.md`, one block of numbered rules (card and approval, tests run, implement, review, re-review, commit, lessons). Keep it one file: a rule a path needs goes into that file or into `agents/reviewer.md`, not into a new sibling
- Injected session context and org overlay → each `skills/*/SKILL.md`
- rtk modes, resolution order, no global install → `skills/rtk-toggle/SKILL.md`; rtk wrapping inside the reviewer → `agents/reviewer.md`
- Reviewer rules → `agents/reviewer.md` plus the `hooks/extract-constraints.sh reviewer` output passed at spawn. Implementer rules → the same script's `developer` output, which the session loads itself before the first edit (`constraints.md` and `profiles/*.md` tagged sections, `#org`, the ledger as a checklist). Both the session and the reviewer read the touched repos' own rules via `hooks/repo-rules.sh`

---

## Repo Rules

- Files in this repository must never contain organisation-specific names, paths or URLs. Such content goes to `~/.review-harness/org/` (rules) or `~/.review-harness/knowledge/` (repo registry, domain knowledge)
- Organisation content lives outside the plugin folder: overlays in `~/.review-harness/org/`, repo registry and domain knowledge in `~/.review-harness/knowledge/` (`index.md`, `<org>/*.md` incl. `repos.md`). When absent, overlays are empty, `detect-repo.sh` prints nothing, knowledge reports empty, and the generic rules apply alone — never treat that as an error
- Session start: compact summaries only (`hooks/session-start.sh`)
- A change that removes or replaces part of the harness to cut time or tokens adds its entry to `docs/harness-diet.md` (hypothesis, change, before / after, decision) in the same PR, one concern per PR, so the diet's reasoning stays in git history
- Lessons from past review failures on this repo's shell scripts, hooks and tests live in `.claude/rules/shell-hooks.md` (auto-loaded here, and listed by `hooks/repo-rules.sh` for agents). A lesson about this repo goes there, not into the per-user failure-pattern ledger, which every repo's agents receive

---

## Hook Contract (why the hooks emit JSON)

- `PreToolUse` plain-text stdout is invisible to Claude → `pre-tool-use.sh` emits `permissionDecision: deny` + reason for protected config files; approval is recorded with `bash "${CLAUDE_PLUGIN_ROOT}/hooks/pre-tool-use.sh" --approve <path>` (30-min TTL, per project) after the user says yes
- `PostToolUse` plain-text stdout is invisible too → `post-tool-use.sh` emits `hookSpecificOutput.additionalContext` with the compact tsc/eslint errors (exit 0). An agent that sees `PostToolUse validation failed` must fix before continuing
- `PreToolUse` on `Bash` → `commit-gate.sh` denies `git commit` while a run is `active` and `run-state.sh check` fails (no verdict, FAIL, code changed after the review or the last test run, failing tests, or no tests without the user's manual confirmation). No state file or no active run → silent pass; an active run untouched for 24h → `additionalContext` advice only, no deny. It only sees Claude's Bash calls, never the user's own terminal
- `SubagentStart` / `SubagentStop` → `agent-usage.sh` records per-agent tokens and time into the active run silently: no output, always exit 0, never blocks
- `PreToolUse` on `Bash` → `run-transcript.sh` adds the session transcript to the active run's list when Claude runs `run-state.sh start|resume|tests|done|abandon`, so `done` can log the main session's tokens: no output, always exit 0, never blocks
- `SessionStart` stdout IS context → `session-start.sh` keeps printing plain text

---

## Budget Measurement

- `hooks/extract-constraints.sh` and `hooks/post-tool-use.sh` log bytes/tokens to stderr
- Warn threshold: 8192 bytes (~2K tokens), override via `REVIEW_HARNESS_BUDGET_WARN_BYTES`
- stderr never reaches agent context
- `[warn]` line → prune that `constraints.md` section or split into a tighter tag

---

## Model Routing

The one agent, `reviewer`, sets a family alias via YAML frontmatter `model:` (`opus`, `effort: high`) — an alias resolves to the newest model of that family (Claude Code docs recommend aliases over full IDs). Before each reviewer spawn, `review-harness` and `code-review` run `hooks/risk-tier.sh`: `low` and `normal` spawn it with `model: "opus"` and `effort: "medium"`; `high` keeps the frontmatter (`opus` / `high`) and makes it run at least 2 executable probes; a script failure keeps the frontmatter. A re-review after a `patch` FAIL is always spawned with `opus` / `medium`, probes optional. The file count alone never makes a change `high`. The session itself implements on whatever model the user runs. To pin a version for benchmarking, set a full ID in `agents/reviewer.md` only — skills carry no model field and the commit trailer is model-agnostic (`Co-Authored-By: Claude <noreply@anthropic.com>`).
