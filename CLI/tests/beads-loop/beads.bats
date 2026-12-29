#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export PATH="$SF_SCRATCH/bin:$PATH"
    sf_quiet_logs
    sf_load utils/console.sh
    sf_load utils/logging.sh
    sf_load src/beads-loop/beads.sh
    sf_loop_globals
    logDir="$SF_SCRATCH/logs"
    mkdir -p "$logDir"
    blankLogFields
    agentCommand=claude
    sf_stub claude
    sf_stub bd
    towerDir="$SF_SCRATCH/tower"
    worktreesRoot="$towerDir/.claude/worktrees"
    mkdir -p "$towerDir" "$worktreesRoot"
    : >"$logDir/closes"
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

@test "lastLineOf reads the last line of a file" {
    printf 'first\nsecond\n' >"$SF_SCRATCH/file"
    run lastLineOf "$SF_SCRATCH/file"
    [ "$status" -eq 0 ]
    [ "$output" = second ]
}

@test "lastLineOf says nothing when the file is not there" {
    run lastLineOf "$SF_SCRATCH/nothing"
    [ -z "$output" ]
}

@test "countOf keeps the digits out of a count and falls back to zero" {
    run countOf " 2 "
    [ "$status" -eq 0 ]
    [ "$output" = 2 ]
    run countOf ""
    [ "$status" -eq 0 ]
    [ "$output" = 0 ]
}

@test "numberOfBusyWorkers counts only the busy background sessions inside this tower" {
    sf_seed_stub claude '[
      {"kind":"background","status":"busy","cwd":"'"$worktreesRoot"'/feature-a"},
      {"kind":"background","status":"busy","cwd":"'"$worktreesRoot"'/feature-b"},
      {"kind":"background","status":"idle","cwd":"'"$worktreesRoot"'/feature-c"},
      {"kind":"foreground","status":"busy","cwd":"'"$worktreesRoot"'/feature-d"},
      {"kind":"background","status":"busy","cwd":"/somewhere/else"}
    ]'
    run numberOfBusyWorkers
    [ "$status" -eq 0 ]
    [ "$output" = 2 ]
    [ "$(sf_stub_says claude)" = "agents --json" ]
}

@test "numberOfBusyWorkers hands back nothing when the agent command has nothing to say" {
    sf_seed_stub claude 'not json at all'
    run numberOfBusyWorkers
    [ -z "$output" ]
}

@test "numberOfTicketsInWork counts the tickets beads reports in progress" {
    sf_seed_stub bd '[{"id":"a-task-1"},{"id":"a-task-2"}]'
    run numberOfTicketsInWork
    [ "$status" -eq 0 ]
    [ "$output" = 2 ]
    [ "$(sf_stub_says bd)" = "list --status in_progress --limit 50 --json" ]
}

@test "numberOfStalledTickets counts open and blocked tickets with no row limit" {
    sf_seed_stub bd '[{"id":"a-task-1"},{"id":"a-task-2"},{"id":"a-task-3"}]'
    run numberOfStalledTickets
    [ "$status" -eq 0 ]
    [ "$output" = 3 ]
    [ "$(sf_stub_says bd)" = "list --status open,blocked --limit 0 --json" ]
}

@test "numberOfTicketsDoneThisRun counts the lines in the closes file" {
    printf 'a\nb\nc\n' >"$logDir/closes"
    run numberOfTicketsDoneThisRun
    [ "$status" -eq 0 ]
    [ "$output" = 3 ]
}

@test "numberOfTicketsDoneThisRun reads zero when the run has closed nothing" {
    run numberOfTicketsDoneThisRun
    [ "$status" -eq 0 ]
    [ "$output" = 0 ]
}

@test "nameOfNextReadyTicket names the first ready ticket that is not held back" {
    sf_seed_stub bd '[{"id":"coins_that_stack-task-a7f3c9-2.1"}]'
    run nameOfNextReadyTicket
    [ "$status" -eq 0 ]
    [ "$output" = "coins_that_stack-task-a7f3c9-2.1" ]
    [ "$(sf_stub_says bd)" = "ready --json --exclude-label unwired" ]
}

@test "nameOfNextReadyTicket says none when the frontier is empty" {
    sf_seed_stub bd '[]'
    run nameOfNextReadyTicket
    [ "$status" -eq 0 ]
    [ "$output" = "(none)" ]
}