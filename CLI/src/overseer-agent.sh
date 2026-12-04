#!/usr/bin/env bash
# overseer-agent.sh — runs the overseer agent, in the foreground, through SF_AGENT_COMMAND.
#   overseer-agent.sh [prompt]
#   SF_AGENT_COMMAND (claude) the command that runs an agent — it may live in CLI/spider-factory.env
#   sf overseer is this file; the contract is agents/overseer.md.
#   What the overseer may and may not do is the frontmatter of that file, not a flag here: it carries no
#   Write and no Edit, it spawns agents, and it declines sf loop, sf plan:* and every mutation of its own
#   accord.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../utils/console.sh"
source "$here/../utils/user-env.sh"
source "$here/../utils/spawn.sh"
loadSpiderFactoryEnv
nameTheSpeaker overseer

agentCommand="${SF_AGENT_COMMAND:-claude}"

usage() {
    cat <<'USAGE'
overseer — debug a tower and set it back to normal

  overseer-agent.sh [prompt]   the debugger, foreground, talking back to you

Run it from inside the tower you want read. Anything after the command is handed to
it as the prompt:

  overseer-agent.sh is this tower making progress

It reads the beads database of this directory and the run logs under SF_LOG_ROOT,
reports on the loop, and debugs what is wrong with the tower or its tickets. It can
comment on a ticket, mint a ticket that is missing, and spawn the agent that owns a
fix. It writes no files — no Write, no Edit — and the claim, the close, the status,
the commit, the push and the loop stay yours: where the fix is one of those it hands
you the command to run.

SF_AGENT_COMMAND (claude) — the command that runs an agent; it is split on spaces,
so it may carry its own arguments. Set it in CLI/spider-factory.env, or export it for one run.

Run it from inside a tower project (one with a beads DB).
USAGE
}

requireAgentCommand() {
    local commandWord="${agentCommand%% *}"
    command -v "$commandWord" >/dev/null 2>&1 || reportAgentCommandNotOnPath "$commandWord"
}

runOverseer() {
    requireBeadsProject
    requireAgentCommand
    tell "reading $PWD through '$agentCommand'"
    runForegroundAgent overseer "$@"
}

case "${1:-}" in
    -h|--help|help)
        usage
        exit 0
        ;;
    *)
        runOverseer "$@"
        ;;
esac
