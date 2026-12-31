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
    sf_load src/beads-loop/logs.sh
    declare -gA logFields=()
    sf_loop_globals
    logDir="$SF_SCRATCH/logs"
    mkdir -p "$logDir"
    blankLogFields
    sf_load src/beads-loop/tower-id.sh
    towerDir="$SF_SCRATCH/tower"
    branch=""
    prTarget=""
    branchResolveFailure=""
    resolvedEpicGate=""
    ticketId=""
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

# One row file per ticket id, so `bd show` answers a different question for each id it is asked about.
towerRow() {
    mkdir -p "$SF_SCRATCH/rows"
    printf '%s' "$2" >"$SF_SCRATCH/rows/$1"
}

stubBd() {
    mkdir -p "$SF_SCRATCH/bin" "$SF_STUB_LOG"
    export SF_TOWER_ROWS="$SF_SCRATCH/rows"
    cat >"$SF_SCRATCH/bin/bd" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$SF_STUB_LOG/bd.argv"
[[ -f "$SF_TOWER_ROWS/${@: -1}" ]] && cat "$SF_TOWER_ROWS/${@: -1}"
exit 0
STUB
    chmod +x "$SF_SCRATCH/bin/bd"
}

gateRow() { towerRow "$1" "{\"issue_type\":\"gate\",\"metadata\":{\"branch\":\"$2\"}}"; }

@test "splitTowerId reads repo, kind, uuid and hierarchy off the right of the id" {
    sf_call splitTowerId "coins_that_stack-task-a7f3c9-2.4"
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$idRepo" = "coins_that_stack" ]
    [ "$idKind" = "task" ]
    [ "$idUuid" = "a7f3c9" ]
    [ "$idHierarchy" = "2.4" ]
}

@test "splitTowerId refuses an id that names no tower" {
    sf_call splitTowerId "not-an-id"
    [ "$SF_CALL_STATUS" -eq 1 ]
}

@test "epicGateOf swaps the kind word and cuts the hierarchy to zero" {
    run epicGateOf "coins_that_stack-task-a7f3c9-2.4"
    [ "$status" -eq 0 ]
    [ "$output" = "coins_that_stack-epic-a7f3c9-0" ]
}

@test "featureGateOf names the feature gate off the head of a task's hierarchy" {
    run featureGateOf "coins_that_stack-task-a7f3c9-2.4"
    [ "$status" -eq 0 ]
    [ "$output" = "coins_that_stack-feature-a7f3c9-2" ]
}

@test "featureGateOf refuses a task that sits below no gate" {
    run featureGateOf "coins_that_stack-task-a7f3c9-0"
    [ "$status" -eq 1 ]
}

@test "gateKindOf reads the kind word off a gate id alone" {
    run gateKindOf "coins_that_stack-feature-a7f3c9-2"
    [ "$status" -eq 0 ]
    [ "$output" = "feature" ]
}

@test "gateKindOf refuses a task id, which is no gate of any tower" {
    run gateKindOf "coins_that_stack-task-a7f3c9-2.4"
    [ "$status" -eq 1 ]
}

@test "resolveTicketBranches puts a task on its feature gate's branch, aiming at the epic gate's" {
    stubBd
    gateRow "coins_that_stack-epic-a7f3c9-0" "coins_that_stack-epic-a7f3c9-0"
    gateRow "coins_that_stack-feature-a7f3c9-2" "coins_that_stack-feature-a7f3c9-2"
    towerRow "coins_that_stack-task-a7f3c9-2.4" '{"issue_type":"task"}'

    sf_call resolveTicketBranches "coins_that_stack-task-a7f3c9-2.4"

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$branch" = "coins_that_stack-feature-a7f3c9-2" ]
    [ "$prTarget" = "coins_that_stack-epic-a7f3c9-0" ]
    [ "$resolvedEpicGate" = "coins_that_stack-epic-a7f3c9-0" ]
}

@test "resolveTicketBranches puts a feature gate on its own branch, aiming at the epic gate's" {
    stubBd
    gateRow "coins_that_stack-epic-a7f3c9-0" "coins_that_stack-epic-a7f3c9-0"
    gateRow "coins_that_stack-feature-a7f3c9-2" "coins_that_stack-feature-a7f3c9-2"

    sf_call resolveTicketBranches "coins_that_stack-feature-a7f3c9-2"

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$branch" = "coins_that_stack-feature-a7f3c9-2" ]
    [ "$prTarget" = "coins_that_stack-epic-a7f3c9-0" ]
}

@test "resolveTicketBranches puts the epic gate on its own branch and aims at main" {
    stubBd
    gateRow "coins_that_stack-epic-a7f3c9-0" "coins_that_stack-epic-a7f3c9-0"

    sf_call resolveTicketBranches "coins_that_stack-epic-a7f3c9-0"

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$branch" = "coins_that_stack-epic-a7f3c9-0" ]
    [ "$prTarget" = "main" ]
}

@test "resolveTicketBranches refuses an id whose epic gate is no gate, so it belongs to no tower" {
    stubBd
    towerRow "coins_that_stack-epic-a7f3c9-0" '{"issue_type":"task"}'

    sf_call resolveTicketBranches "coins_that_stack-task-a7f3c9-2.4"

    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$branchResolveFailure" = "not-a-gate" ]
    [ -z "$branch" ]
    [ -z "$prTarget" ]
}

@test "resolveTicketBranches refuses an owner gate that carries no branch, leaving the work nowhere to land" {
    stubBd
    gateRow "coins_that_stack-epic-a7f3c9-0" "coins_that_stack-epic-a7f3c9-0"
    towerRow "coins_that_stack-feature-a7f3c9-2" '{"issue_type":"gate"}'

    sf_call resolveTicketBranches "coins_that_stack-task-a7f3c9-2.4"

    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$branchResolveFailure" = "owner-carries-no-branch" ]
    [ -z "$branch" ]
}

@test "claimBelongsToATower carries a resolved claim's branch and target onto the run's log fields" {
    resolveTicketBranches() {
        branch="coins_that_stack-feature-a7f3c9-2"
        prTarget="coins_that_stack-epic-a7f3c9-0"
        return 0
    }
    ticketId="coins_that_stack-task-a7f3c9-2.4"

    sf_call claimBelongsToATower

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "${logFields[branch]}" = "coins_that_stack-feature-a7f3c9-2" ]
    [ "${logFields[target]}" = "coins_that_stack-epic-a7f3c9-0" ]
}

@test "claimBelongsToATower logs a claim that reaches no gate as no-epic-gate, naming the gate it reached for" {
    resolveTicketBranches() {
        branchResolveFailure="not-a-gate"
        resolvedEpicGate="coins_that_stack-epic-a7f3c9-0"
        return 1
    }
    ticketId="coins_that_stack-task-a7f3c9-2.4"

    sf_call claimBelongsToATower

    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$(logTail errors)" = "reason=no-epic-gate ticket=coins_that_stack-task-a7f3c9-2.4 gate=coins_that_stack-epic-a7f3c9-0 msg=\"the epic gate this id names is not a gate, so this ticket belongs to no tower — nothing was dispatched and the ticket stays claimed until a human puts it in one\"" ]
}