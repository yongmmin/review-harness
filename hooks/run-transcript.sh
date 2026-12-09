#!/bin/bash
# run-transcript.sh — PreToolUse(Bash) telemetry: remembers which main-session transcript belongs to the active run.
# When Claude runs `run-state.sh start|resume|tests|done|abandon`, the hook's own input names the session transcript
# (transcript_path); its path is added once to <state dir>/transcripts.txt. run-state.sh done/abandon sum that
# transcript's tokens since the run started into the run log (`main`), then delete the file. A resumed run in a new
# session adds that session's transcript too. Never blocks, prints nothing, always exits 0.
command -v jq >/dev/null 2>&1 || exit 0
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IN=$(cat)
CMD=$(printf '%s' "$IN" | jq -r '.tool_input.command // ""' 2>/dev/null)
case "$CMD" in *run-state.sh*) ;; *) exit 0 ;; esac
printf '%s\n' "$CMD" | grep -Eq 'run-state\.sh"?[[:space:]]+(start|resume|tests|done|abandon)([[:space:]]|$)' || exit 0
T=$(printf '%s' "$IN" | jq -r '.transcript_path // ""' 2>/dev/null)
D=$(printf '%s' "$IN" | jq -r '.cwd // ""' 2>/dev/null)
[ -n "$T" ] && [ -f "$T" ] || exit 0
SD=$(cd "${D:-$PWD}" 2>/dev/null && bash "$HERE/state-dir.sh" --create 2>/dev/null) || exit 0
[ -n "$SD" ] && [ -d "$SD" ] || exit 0
grep -qxF "$T" "$SD/transcripts.txt" 2>/dev/null || printf '%s\n' "$T" >> "$SD/transcripts.txt" 2>/dev/null
exit 0
