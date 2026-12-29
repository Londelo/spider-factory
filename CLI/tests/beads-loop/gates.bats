#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export PATH="$(sf_stub_bin):$PATH"
    sf_quiet_logs
    sf_load utils/console.sh
    sf_load utils/logging.sh
    declare -gA logFields=()
    sf_load src/beads-loop/logs.sh
    sf_loop_globals
    logDir="$SF_SCRATCH/logs"
    mkdir -p "$logDir"
    blankLogFields
    sf_load src/beads-loop/preflight.sh
    sf_load src/beads-loop/tower-id.sh
    sf_load src/beads-loop/beads.sh
    sf_load src/beads-loop/claim.sh
    sf_load src/beads-loop/gates.sh
    towerDir="$SF_SCRATCH/tower"
    branch=""
    prTarget=""
    branchResolveFailure=""
    worktreePath=""
    spawnFailure=""
    agentLoadFailure=""
    maximumParallelWorkers=4
    waitingLineCadence=20
    tickCount=0
    # the machinery under the gate's decisions: no worktree, no session, no beads
    moveGateTo() { printf '%s -> %s (from %s)\n' "$1" "$2" "$3" >>"$SF_SCRATCH/gate-moves"; }
    ensureWorktree() { worktreePath="$SF_SCRATCH/worktree"; return 0; }
    spawnWorker() { return 0; }
    spawnFileFor() { printf '%s' "$SF_SCRATCH/spawn.log"; }
    contextFileFor() { printf '%s' "$SF_SCRATCH/context"; }
    getSpawnedAgent() { printf 'abc123'; }
    numberOfBusyWorkers() { printf '0'; }
    nameOfNextReadyTicket() { printf '(none)'; }
    resolveTicketBranches() {
        branch="feature-branch"
        prTarget="main"
        return 0
    }
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

# writeLog's line is <tag> <time>\t<the nine run fields> <detail>. The fields belong to the run, so a test
# reads the detail — the reason and the counts — and not the nine keys in front of it.
logTail() {
    local line detail
    line="$(tail -1 "$logDir/$1")"
    detail="${line#*$'\t'}"
    printf '%s' "${detail#*worktree=* }"
}

gateMoves() {
    [[ -f "$SF_SCRATCH/gate-moves" ]] && cat "$SF_SCRATCH/gate-moves"
}

@test "readyGates lists the ready gates of the tower with the hold label excluded" {
    sf_stub bd
    sf_seed_stub bd '[{"id":"coins_that_stack-epic-a7f3c9-0"},{"id":"coins_that_stack-feature-a7f3c9-2"}]'

    run readyGates

    [ "$status" -eq 0 ]
    [ "$output" = "coins_that_stack-epic-a7f3c9-0
coins_that_stack-feature-a7f3c9-2" ]
    [ "$(sf_stub_says bd)" = "-C $SF_SCRATCH/tower list --include-gates --ready --type gate --limit 0 --json --exclude-label unwired" ]
}

@test "moveGateTo writes the status through the guard that keeps two loops off one gate" {
    sf_load src/beads-loop/gates.sh
    sf_stub bd

    moveGateTo "coins_that_stack-feature-a7f3c9-2" in_progress open

    [ "$(sf_stub_says bd)" = "-C $SF_SCRATCH/tower update coins_that_stack-feature-a7f3c9-2 --status in_progress --if-status open" ]
}

@test "dispatchOneGate claims the gate by status, spawns the lead in its worktree, and counts the claim" {
    resolveTicketBranches() {
        branch="coins_that_stack-feature-a7f3c9-2"
        prTarget="coins_that_stack-epic-a7f3c9-0"
        return 0
    }

    sf_call dispatchOneGate "coins_that_stack-feature-a7f3c9-2" feature

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$(gateMoves)" = "coins_that_stack-feature-a7f3c9-2 -> in_progress (from open)" ]
    [ "$claimedThisRun" -eq 1 ]
    [ "${logFields[ticket]}" = "coins_that_stack-feature-a7f3c9-2" ]
    [ "${logFields[agent]}" = "lead" ]
    [ "${logFields[label]}" = "gate:feature" ]
    [ "${logFields[branch]}" = "coins_that_stack-feature-a7f3c9-2" ]
    [ "${logFields[target]}" = "coins_that_stack-epic-a7f3c9-0" ]
    [ "${logFields[session]}" = "abc123" ]
    [ "$(logTail claims)" = "reason=dispatched kind=gate gate=coins_that_stack-feature-a7f3c9-2 gateKind=feature" ]
}

@test "dispatchOneGate hands the gate back when another loop took it first" {
    moveGateTo() { return 1; }

    sf_call dispatchOneGate "coins_that_stack-feature-a7f3c9-2" feature

    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$claimedThisRun" -eq 0 ]
    [ "$(logTail errors)" = "reason=gate-claim-lost gate=coins_that_stack-feature-a7f3c9-2 msg=\"the gate was no longer open the moment the loop reached for it — another loop or a human has it, so no lead agent was spawned\"" ]
}

@test "dispatchOneGate hands the gate back when its branch folder could not be made" {
    ensureWorktree() { return 1; }

    sf_call dispatchOneGate "coins_that_stack-feature-a7f3c9-2" feature

    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$(gateMoves)" = "coins_that_stack-feature-a7f3c9-2 -> in_progress (from open)
coins_that_stack-feature-a7f3c9-2 -> open (from in_progress)" ]
    [ "$(logTail errors)" = "reason=worktree-failed step=gate gate=coins_that_stack-feature-a7f3c9-2 msg=\"the gate's branch folder could not be made from origin/feature-branch or from its target main\"" ]
}

@test "dispatchOneGate stops the whole run when the lead agent never loaded" {
    spawnWorker() {
        spawnFailure="agent-not-loaded"
        agentLoadFailure="no agent named lead, starting with the default template"
        return 1
    }

    run dispatchOneGate "coins_that_stack-feature-a7f3c9-2" feature

    [ "$status" -eq 1 ]
    [ "$(logTail errors)" = "reason=agent-not-loaded gate=coins_that_stack-feature-a7f3c9-2 msg=\"no agent named lead, starting with the default template\"" ]
    [ "$(gateMoves)" = "coins_that_stack-feature-a7f3c9-2 -> in_progress (from open)
coins_that_stack-feature-a7f3c9-2 -> open (from in_progress)" ]
}

@test "dispatchOneGate leaves the gate claimed when the spawn was dispatched but not proved" {
    spawnWorker() {
        spawnFailure="dispatched"
        printf 'the launcher said nothing\n' >"$SF_SCRATCH/spawn.log"
        return 1
    }

    sf_call dispatchOneGate "coins_that_stack-feature-a7f3c9-2" feature

    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$(logTail errors)" = "reason=worker-not-dispatched gate=coins_that_stack-feature-a7f3c9-2 msg=\"the launcher said nothing\"" ]
}

@test "dispatchReadyGates spawns nothing while neither gate flag is on" {
    readyGates() { printf 'coins_that_stack-feature-a7f3c9-2\n'; }
    dispatchOneGate() { printf 'dispatched\n' >>"$SF_SCRATCH/spawned"; }

    sf_call dispatchReadyGates

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ ! -f "$SF_SCRATCH/spawned" ]
}

@test "dispatchReadyGates skips a gate whose own level flag is off" {
    agentHandlesFeatureGates=1
    agentHandlesEpicGates=0
    readyGates() { printf 'coins_that_stack-epic-a7f3c9-0\n'; }
    dispatchOneGate() { printf 'dispatched\n' >>"$SF_SCRATCH/spawned"; }

    sf_call dispatchReadyGates

    [ ! -f "$SF_SCRATCH/spawned" ]
}

@test "dispatchReadyGates stops at the first gate once the workers are full" {
    agentHandlesFeatureGates=1
    readyGates() { printf 'coins_that_stack-feature-a7f3c9-2\ncoins_that_stack-feature-a7f3c9-3\n'; }
    dispatchOneGate() { printf 'dispatched %s\n' "$1" >>"$SF_SCRATCH/spawned"; }
    atDispatchCapacity() { return 0; }

    sf_call dispatchReadyGates

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ ! -f "$SF_SCRATCH/spawned" ]
}

@test "dispatchReadyGates dispatches every ready gate whose flag is on" {
    agentHandlesFeatureGates=1
    readyGates() { printf 'coins_that_stack-feature-a7f3c9-2\ncoins_that_stack-feature-a7f3c9-3\n'; }
    dispatchOneGate() { printf 'dispatched %s\n' "$1" >>"$SF_SCRATCH/spawned"; }

    sf_call dispatchReadyGates

    [ "$(cat "$SF_SCRATCH/spawned")" = "dispatched coins_that_stack-feature-a7f3c9-2
dispatched coins_that_stack-feature-a7f3c9-3" ]
}

@test "dispatchReadyGates passes a row that is no gate of any tower and moves on" {
    agentHandlesFeatureGates=1
    readyGates() { printf 'not-an-id\ncoins_that_stack-feature-a7f3c9-2\n'; }
    dispatchOneGate() { printf 'dispatched %s\n' "$1" >>"$SF_SCRATCH/spawned"; }

    sf_call dispatchReadyGates

    [ "$(cat "$SF_SCRATCH/spawned")" = "dispatched coins_that_stack-feature-a7f3c9-2" ]
    [ "$(logTail errors)" = "reason=gate-unworkable gate=not-an-id msg=\"the id does not read <repo>-<epic|-feature>-<uuid>-<number>, so this row is no gate of any tower — no lead agent was spawned for it\"" ]
}