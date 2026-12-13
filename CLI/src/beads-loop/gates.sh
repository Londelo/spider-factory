#!/usr/bin/env bash
# gates.sh — the gate side of the tick, sourced by beads-loop/index.sh.
#   A gate is claimed by status and never by bd ready --claim, and the lead agent is the one worker no
#   label reaches: it is spawned for a ready gate whose flag is on, and it merges through the forge.

readyGates() {
    bd -C "$towerDir" list --include-gates --ready --type gate --limit 0 --json \
        --exclude-label "$unwiredLabel" 2>/dev/null | jq -r '.[].id' 2>/dev/null
}

moveGateTo() { bd -C "$towerDir" update "$1" --status "$2" --if-status "$3" >/dev/null 2>&1; }

dispatchOneGate() {
    local gateId="$1" gateKind="$2"
    local gateBranch gatePrTarget worktreePath worktreeAside worktreeFailure spawnFailure spawnFile contextFile

    resolveTicketBranches "$gateId" || { waiting gate_unworkable "gate=$gateId step=$branchResolveFailure"; return 1; }
    gateBranch="$branch"
    gatePrTarget="$prTarget"
    moveGateTo "$gateId" in_progress open || {
        writeLog errors "reason=gate-claim-lost gate=$gateId msg=\"$msgGateClaimLost\""
        return 1
    }
    clearLogFields
    setLogField ticket "$gateId"
    setLogField agent "$leadAgentName"
    setLogField label "gate:$gateKind"
    setLogField branch "$gateBranch"
    setLogField target "$gatePrTarget"
    if ! ensureWorktree "$gateBranch" "$gatePrTarget" || [[ -z "$worktreePath" ]]; then
        moveGateTo "$gateId" open in_progress
        writeLog errors "reason=worktree-failed step=gate gate=$gateId msg=\"$(formatMessage "$msgGateWorktreeCouldNotBeMadeTemplate" "$gateBranch" "$gatePrTarget")\""
        return 1
    fi
    setLogField worktree "$worktreePath"
    spawnFile="$(spawnFileFor "$gateId")"
    contextFile="$(contextFileFor "$gateBranch")"
    if ! spawnWorker "$worktreePath" "$gateId" "$leadAgentName" "$gateBranch" "$gatePrTarget" \
            "gate:$gateKind" "$spawnFile" "$contextFile" gate; then
        moveGateTo "$gateId" open in_progress
        if [[ "$spawnFailure" == "agent-not-loaded" ]]; then
            writeLog errors "reason=agent-not-loaded gate=$gateId msg=\"$agentLoadFailure\""
            die "the $leadAgentName agent never loaded for gate $gateId — $agentLoadFailure. The run stops here: every gate left in it would be the same gate without an agent."
        fi
        writeLog errors "reason=worker-not-dispatched gate=$gateId msg=\"$(lastLineOf "$spawnFile")\""
        return 1
    fi
    setLogField session "$(getSpawnedAgent "$spawnFile")"
    claimedThisRun=$((claimedThisRun + 1))
    writeLog claims "reason=dispatched kind=gate gate=$gateId gateKind=$gateKind"
}

dispatchReadyGates() {
    local gateId gateKind
    [[ "$agentHandlesFeatureGates" == "1" || "$agentHandlesEpicGates" == "1" ]] || return 0
    while IFS= read -r gateId; do
        [[ -n "$gateId" ]] || continue
        gateKind="$(gateKindOf "$gateId")"
        if [[ -z "$gateKind" ]]; then
            writeLog errors "reason=gate-unworkable gate=$gateId msg=\"$msgGateIdIsNoGateOfAnyTower\""
            continue
        fi
        gateKindIsSwitchedOn "$gateKind" || continue
        atDispatchCapacity && return
        dispatchOneGate "$gateId" "$gateKind"
    done < <(readyGates)
}
