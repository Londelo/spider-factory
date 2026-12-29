#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    sf_quiet_logs
    sf_load utils/console.sh
    sf_load utils/logging.sh
    sf_load src/beads-loop/logs.sh
    sf_loop_globals
    logDir="$SF_SCRATCH/logs"
    mkdir -p "$logDir"
    blankLogFields
    sf_load src/beads-loop/tower-id.sh
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

@test "splitTowerId reads repo, kind, uuid and hierarchy off the right of the id" {
    sf_call splitTowerId "coins_that_stack-task-a7f3c9-2.4"
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$idRepo" = "coins_that_stack" ]
    [ "$idKind" = "task" ]
    [ "$idUuid" = "a7f3c9" ]
    [ "$idHierarchy" = "2.4" ]
}

@test "splitTowerId keeps a repo whose own name carries dashes" {
    sf_call splitTowerId "auto-job-hunter-epic-a7f3c9-0"
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$idRepo" = "auto-job-hunter" ]
    [ "$idKind" = "epic" ]
    [ "$idHierarchy" = "0" ]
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