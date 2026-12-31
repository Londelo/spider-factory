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
    sf_load src/beads-loop/config.sh
    sf_load src/beads-loop/beads.sh
    sf_load src/beads-loop/claim.sh
    declare -g claimJson=""
    declare -g ticketId=""
    declare -g claimExitCode=0
    declare -ga ticketLabels=()
    declare -ga matchedLabels=()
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

# The claim a tick is holding: what beads returned, and the labels off it.
holdClaim() {
    claimJson="$1"
    readTicketIdentityFromClaim
    readClaimLabels
}

@test "readClaimFromFrontier asks beads to claim the next ticket with the hold label excluded at the query" {
    sf_stub bd
    sf_seed_stub bd '[{"id":"coins_that_stack-task-a7f3c9-2.4"}]'

    sf_call readClaimFromFrontier

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$claimJson" = '[{"id":"coins_that_stack-task-a7f3c9-2.4"}]' ]
    [ "$(sf_stub_says bd)" = "ready --claim --json --exclude-label unwired" ]
}

@test "readClaimFromFrontier reports a beads failure with its exit code and the last line of its stderr" {
    sf_stub bd
    cat >"$(sf_stub_bin)/bd" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$SF_STUB_LOG/bd.argv"
printf 'bd: database is locked\n' >&2
exit 7
STUB
    chmod +x "$(sf_stub_bin)/bd"

    sf_call readClaimFromFrontier

    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$claimExitCode" -eq 7 ]
    [ "$(logTail errors)" = 'reason=bd-failure exit=7 msg="bd: database is locked"' ]
}

@test "frontierHeldNoTicket reads an empty frontier as no ticket, and a claim as one" {
    claimJson='[]'
    run frontierHeldNoTicket
    [ "$status" -eq 0 ]

    claimJson='[{"id":"coins_that_stack-task-a7f3c9-2.4"}]'
    run frontierHeldNoTicket
    [ "$status" -eq 1 ]
}

@test "readTicketIdentityFromClaim takes the ticket off the head of the claim and carries it on the log line" {
    sf_stub bd
    sf_seed_stub bd '[{"id":"coins_that_stack-task-a7f3c9-2.4","labels":["backend-logic"]}]'
    readClaimFromFrontier

    sf_call readTicketIdentityFromClaim

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$ticketId" = "coins_that_stack-task-a7f3c9-2.4" ]
    [ "${logFields[ticket]}" = "coins_that_stack-task-a7f3c9-2.4" ]
}

@test "readClaimLabels puts every label on the claim into the array the guards read" {
    claimJson='[{"id":"coins_that_stack-task-a7f3c9-2.4","labels":["backend-logic","bypass"]}]'

    readClaimLabels

    [ "${ticketLabels[0]}" = "backend-logic" ]
    [ "${ticketLabels[1]}" = "bypass" ]
    [ "${#ticketLabels[@]}" -eq 2 ]
}

@test "claimIsBypassed finds the peg label anywhere in the claim's labels" {
    ticketLabels=("backend-logic" "bypass")

    sf_call claimIsBypassed

    [ "$SF_CALL_STATUS" -eq 0 ]
}

@test "closeBypassedClaim closes the peg, counts it, and never dispatches it" {
    sf_stub bd
    holdClaim '[{"id":"coins_that_stack-task-a7f3c9-1","labels":["bypass"]}]'

    sf_call closeBypassedClaim

    [ "$(sf_stub_says bd)" = "close coins_that_stack-task-a7f3c9-1 --reason carries the bypass label: a peg holding dependencies, never worked" ]
    [ "$claimedThisRun" -eq 1 ]
    [ "$(logTail claims)" = "reason=bypassed" ]
}

@test "claimCarriesExactlyOneDispatchLabel keeps the one label the AGENT map knows" {
    configureAllowedLabels
    ticketLabels=("backend-logic" "a-note-from-the-planner")

    sf_call claimCarriesExactlyOneDispatchLabel

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "${matchedLabels[0]}" = "backend-logic" ]
    [ "${#matchedLabels[@]}" -eq 1 ]
    [ "${logFields[label]}" = "backend-logic" ]
}

@test "claimCarriesExactlyOneDispatchLabel refuses a claim wearing two dispatching labels" {
    configureAllowedLabels
    ticketLabels=("backend-logic" "unit-tests")

    sf_call claimCarriesExactlyOneDispatchLabel

    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "${#matchedLabels[@]}" -eq 2 ]
    [ "$(logTail errors)" = 'reason=label-ambiguous matched="backend-logic unit-tests" labels="backend-logic unit-tests"' ]
}


@test "atDispatchCapacity reports the stall rather than the capacity when nothing is in progress" {
    sf_stub bd
    maximumParallelWorkers=2
    waitingLineCadence=20
    numberOfBusyWorkers() { printf '2'; }
    numberOfTicketsInWork() { printf '0'; }

    sf_call atDispatchCapacity

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$(logTail waiting)" = "reason=max_parallel_stalled working=2 next=(none) in_progress=0" ]
}

@test "atDispatchCapacity names the next ready ticket on the waiting line when the tower is not stalled" {
    sf_stub bd
    sf_seed_stub bd '[{"id":"coins_that_stack-task-a7f3c9-3.1"}]'
    maximumParallelWorkers=2
    waitingLineCadence=20
    numberOfBusyWorkers() { printf '2'; }
    numberOfTicketsInWork() { printf '1'; }

    sf_call atDispatchCapacity

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$(logTail waiting)" = "reason=max_parallel working=2 next=coins_that_stack-task-a7f3c9-3.1 in_progress=1" ]
}

@test "atDispatchCapacity lets a tick through while a worker slot is free" {
    maximumParallelWorkers=4
    numberOfBusyWorkers() { printf '1'; }

    sf_call atDispatchCapacity

    [ "$SF_CALL_STATUS" -eq 1 ]
    [ ! -f "$logDir/waiting" ]
}

@test "reportEmptyFrontier calls an empty frontier stalled only when tickets are waiting on it" {
    sf_stub bd
    waitingLineCadence=20
    numberOfBusyWorkers() { printf '0'; }
    nameOfNextReadyTicket() { printf '(none)'; }
    numberOfStalledTickets() { printf '0'; }

    sf_call reportEmptyFrontier

    [ "$(logTail waiting)" = "reason=frontier_empty working=0 next=(none)" ]

    numberOfStalledTickets() { printf '4'; }

    sf_call reportEmptyFrontier

    [ "$(logTail waiting)" = "reason=tower_stalled working=0 next=(none) waiting=4" ]
}

@test "waiting says a reason once per cadence and not again until the cadence is spent" {
    sf_stub bd
    waitingLineCadence=20
    tickCount=0
    numberOfBusyWorkers() { printf '0'; }
    nameOfNextReadyTicket() { printf '(none)'; }

    sf_call waiting frontier_empty

    [ "$(logTail waiting)" = "reason=frontier_empty working=0 next=(none)" ]

    tickCount=5
    sf_call waiting frontier_empty

    [ "$(grep -c frontier_empty "$logDir/waiting")" -eq 1 ]

    tickCount=20
    sf_call waiting frontier_empty

    [ "$(grep -c frontier_empty "$logDir/waiting")" -eq 2 ]
}