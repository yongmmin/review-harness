```
search-knowledge? -> test-runner (baseline) -> main session implements
-> test-runner -> reviewer
-> git-commit -> [DONE — report ready, await user git ops] -> save-knowledge?
```

The main session implements the approved plan itself. A `developer` spawn starts with empty context and reads again what you read to write the plan; `reviewer` stays the quality gate.

Run state: `start feature baseline implement test-runner reviewer git-commit`; `run-state.sh step implement` once the self-check below is clean.

- **Rules**: run the core's Context Budget item 1 command with `developer` as the agent name and the plan's Affected Files as `<paths>`, and follow its output as your rules for this change
- **Steps**: read `agents/developer.md` under the plugin root and do its Workflow steps 2–6 yourself: the Design Check directives, repo rules before any code, the test failing first, only what the plan asks, the `static-gates.sh` self-check. Replace the plugin-root variable in that file's commands as the core's Canonical Rules say for a `→ read` file
- **Handoff**: write the handoff block for `test-runner` and `reviewer` yourself, with the `self-check:`, `repo-rules:` and `assumptions:` lines that file asks of `developer`
- **Retry**: you patch the reviewer's `patch` issues yourself; steps 7–8 of that file apply to you (`wrong:` → change no code, show the user the issue and the evidence; a repeated failure → `root cause:` before the next edit)
