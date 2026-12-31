#!/usr/bin/env bash
# Did the harness fire the Stop hook the agent's frontmatter registers?
# The agent it expects comes off the task's own metadata, so one grader serves every worker.
set -uo pipefail

record=".hook-fired.json"
want="$(jq -r '.metadata.agent // empty' <<<"${SKILLGRADE_INPUT:-{\}}")"

fail() {
    jq -cn --arg d "$1" '{score: 0, details: $d}'
    exit 0
}

[[ -f "$record" ]] || fail "the Stop hook never ran — no record left in the workspace"

event="$(jq -r '.hook_event_name // empty' "$record" 2>/dev/null)"
agent="$(jq -r '.agent_type // empty' "$record" 2>/dev/null)"
session="$(jq -r '.session_id // empty' "$record" 2>/dev/null)"

[[ "$event" == "Stop" ]] || fail "a hook ran but reported event ${event:-none}, not Stop"
[[ -z "$want" || "$agent" == "$want" ]] || fail "the hook fired for agent ${agent:-none}, not $want"
[[ -n "$session" ]] || fail "the Stop hook fired but named no session"

jq -cn --arg a "$agent" --arg s "$session" \
    '{score: 1, details: ("Stop hook fired for agent " + $a + " in session " + $s)}'