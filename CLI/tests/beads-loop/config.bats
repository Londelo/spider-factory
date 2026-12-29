#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    sf_quiet_logs
    sf_load utils/console.sh
    sf_load src/beads-loop/config.sh
    sf_loop_globals
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

# The knobs are read out of the environment, so each case runs in a subshell that exports them and prints
# what the function left behind — a shell prefix on a function call does not export it.
probeKnobs() {
    sf_load src/beads-loop/config.sh
    configureFromEnvironment
    printf '%s\n' "$maximumParallelWorkers" "$pollSeconds" "$maximumTicketsDone" \
        "$logRoot" "$agentCommand" "$agentHandlesFeatureGates" "$agentHandlesEpicGates"
}

@test "configureFromEnvironment takes every knob from its environment variable" {
    run env SF_MAX_PARALLEL=2 SF_POLL_S=15 SF_MAX_TICKETS=7 SF_LOG_ROOT="$SF_SCRATCH/logs" \
        SF_AGENT_COMMAND=claude SF_AGENT_FEATURE_GATES=1 SF_AGENT_EPIC_GATES=0 \
        bash -c "$(declare -f probeKnobs); sf_load() { source \"$CLI_ROOT/\$1\"; }; probeKnobs"
    [ "$status" -eq 0 ]
    read -r maximumParallelWorkers pollSeconds maximumTicketsDone logRoot agentCommand agentHandlesFeatureGates agentHandlesEpicGates <<<"${lines[*]}"
    [ "$maximumParallelWorkers" = 2 ]
    [ "$pollSeconds" = 15 ]
    [ "$maximumTicketsDone" = 7 ]
    [ "$logRoot" = "$SF_SCRATCH/logs" ]
    [ "$agentCommand" = claude ]
    [ "$agentHandlesFeatureGates" = 1 ]
    [ "$agentHandlesEpicGates" = 0 ]
}

@test "configureFromEnvironment falls back to the documented default when a knob is unset" {
    run env -u SF_MAX_PARALLEL -u SF_POLL_S -u SF_MAX_TICKETS -u SF_LOG_ROOT -u SF_AGENT_COMMAND \
        -u SF_AGENT_FEATURE_GATES -u SF_AGENT_EPIC_GATES HOME="$SF_SCRATCH/home" \
        bash -c "$(declare -f probeKnobs); sf_load() { source \"$CLI_ROOT/\$1\"; }; probeKnobs"
    [ "$status" -eq 0 ]
    read -r maximumParallelWorkers pollSeconds maximumTicketsDone logRoot agentCommand agentHandlesFeatureGates agentHandlesEpicGates <<<"${lines[*]}"
    [ "$maximumParallelWorkers" = 4 ]
    [ "$pollSeconds" = 3 ]
    [ "$maximumTicketsDone" = 0 ]
    [ "$logRoot" = "$SF_SCRATCH/home/.spider-factory/logs" ]
    [ "$agentCommand" = claude ]
}

@test "configureAllowedLabels allows the whole AGENT set when the knob is unset" {
    sf_loop_globals
    unset SF_ALLOWED_LABELS
    sf_call configureAllowedLabels
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "${#allowedLabel[@]}" -eq "${#AGENT[@]}" ]
}

@test "configureAllowedLabels allows the whole AGENT set when the knob is a star" {
    sf_loop_globals
    SF_ALLOWED_LABELS='*' sf_call configureAllowedLabels
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "${#allowedLabel[@]}" -eq "${#AGENT[@]}" ]
}

@test "configureAllowedLabels narrows to exactly the comma list it was given" {
    sf_loop_globals
    SF_ALLOWED_LABELS='backend-logic,epic-review' sf_call configureAllowedLabels
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "${#allowedLabel[@]}" -eq 2 ]
    [ -n "${allowedLabel[backend-logic]+set}" ]
    [ -n "${allowedLabel[epic-review]+set}" ]
    [ -z "${allowedLabel[unit-tests]+set}" ]
}

@test "isLabel lets a dispatching label through only when it is both known and allowed" {
    sf_loop_globals
    SF_ALLOWED_LABELS='backend-logic' sf_call configureAllowedLabels
    sf_call isLabel backend-logic
    [ "$SF_CALL_STATUS" -eq 0 ]
    sf_call isLabel unit-tests
    [ "$SF_CALL_STATUS" -eq 1 ]
    sf_call isLabel frontend-ui
    [ "$SF_CALL_STATUS" -eq 1 ]
    sf_call isLabel not-a-label
    [ "$SF_CALL_STATUS" -eq 1 ]
}

@test "configureWaitingLineCadence turns the poll interval into lines per minute" {
    sf_loop_globals
    pollSeconds=15 sf_call configureWaitingLineCadence
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$waitingLineCadence" = 4 ]
}

@test "resolveTowerPaths puts the worktrees under the tower it is standing in" {
    sf_call resolveTowerPaths
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$towerDir" = "$PWD" ]
    [ "$worktreesRoot" = "$PWD/.claude/worktrees" ]
}

@test "createRunLogDirectory makes one directory under logRoot and empties its five log files" {
    logRoot="$SF_SCRATCH/logs"
    mkdir -p "$logRoot/2026-01-01_00-00-00"
    printf 'stale\n' >"$logRoot/2026-01-01_00-00-00/claims"
    sf_call createRunLogDirectory
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ -d "$logDir" ]
    [[ "$logDir" == "$logRoot/$(date +%F_%H-%M-%S).$$" ]]
    local logFileName
    for logFileName in claims errors waiting results closes; do
        [ -f "$logDir/$logFileName" ]
        [ ! -s "$logDir/$logFileName" ]
    done
}