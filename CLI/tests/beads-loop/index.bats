#!/usr/bin/env bats

load ../helpers

# index.sh has no main guard: sourcing it starts the run. Stand up a folder that looks like the real one —
# every file it sources copied, its startup block cut — so a test holds the real claimAndDispatchOneTicket
# and the real AGENT map without one tick running. The copies force `declare -gA`, because bats runs setup
# inside a function and a map declared there dies with it, leaving every lookup reading empty.
sf_load_index() {
    local piece target
    for piece in "$CLI_ROOT"/utils/*.sh "$CLI_ROOT"/src/beads-loop/*.sh; do
        target="$SF_SCRATCH/${piece#"$CLI_ROOT"/}"
        mkdir -p "$(dirname "$target")"
        awk -v entry="${piece##*/}" '
            entry == "index.sh" && /^configureFromEnvironment$/ { exit }
            { gsub(/^declare -A/, "declare -gA"); print }
        ' "$piece" >"$target"
    done
    source "$SF_SCRATCH/src/beads-loop/index.sh"
}

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export SF_ENV_FILE="$SF_SCRATCH/none.env"
    sf_quiet_logs
    sf_load_index
    logDir="$SF_SCRATCH/logs"
    logRoot="$SF_SCRATCH/log-root"
    towerDir="$SF_SCRATCH/tower"
    mkdir -p "$logDir" "$logRoot" "$towerDir"
    blankLogFields
    configureAllowedLabels
    declare -g claimJson=""
    declare -g resolvedEpicGate=""
    declare -ga ticketLabels=()
    declare -ga matchedLabels=()
    SF_EPIC_PR_STATUS=0
    # Every piece the tick composes is proved in its own file. Here each one only records that the tick
    # asked it, so a test reads the tick's decision and never the piece's work.
    readClaimFromFrontier() { return 0; }
    closeBypassedClaim() { printf 'closeBypassedClaim\n' >>"$SF_SCRATCH/calls"; }
    claimBelongsToATower() {
        resolvedEpicGate="coins_that_stack-epic-a7f3c9-0"
        branch="coins_that_stack-feature-a7f3c9-2"
        prTarget="coins_that_stack-epic-a7f3c9-0"
        return 0
    }
    ensureEpicGatePr() {
        printf 'ensureEpicGatePr %s\n' "$1" >>"$SF_SCRATCH/calls"
        return "$SF_EPIC_PR_STATUS"
    }
    releaseClaim() { printf 'releaseClaim %s\n' "$1" >>"$SF_SCRATCH/calls"; }
    dispatchWorker() { printf 'dispatchWorker %s %s\n' "$1" "$2" >>"$SF_SCRATCH/calls"; }
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

calls() {
    [[ -f "$SF_SCRATCH/calls" ]] || return 0
    cat "$SF_SCRATCH/calls"
}

@test "a claim wearing bypass is closed on the spot, and the tick returns without dispatching" {
    claimJson='[{"id":"coins_that_stack-task-a7f3c9-0.1","labels":["bypass"]}]'

    sf_call claimAndDispatchOneTicket

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$(calls)" = "closeBypassedClaim" ]
}

@test "a gate whose epic pull request could not be made hands the claim back, and dispatches nothing" {
    claimJson='[{"id":"coins_that_stack-task-a7f3c9-2.4","labels":["backend-logic"]}]'
    SF_EPIC_PR_STATUS=1

    sf_call claimAndDispatchOneTicket

    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$(calls)" = "ensureEpicGatePr coins_that_stack-epic-a7f3c9-0
releaseClaim coins_that_stack-task-a7f3c9-2.4" ]
}

@test "the claim's dispatching label picks the worker out of the AGENT map, and that worker is the one spawned" {
    claimJson='[{"id":"coins_that_stack-task-a7f3c9-2.4","labels":["unit-tests"]}]'

    sf_call claimAndDispatchOneTicket

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$(calls)" = "ensureEpicGatePr coins_that_stack-epic-a7f3c9-0
dispatchWorker coins_that_stack-task-a7f3c9-2.4 tester-unit" ]
}