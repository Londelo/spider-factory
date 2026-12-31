#!/usr/bin/env bats

load ../helpers

# bats evaluates a test file's top-level code inside a function, so the `declare -A` maps
# logging.sh declares at its top level are locals of that function and die when it returns.
# Source the real file with those five declarations forced global — same file, same data,
# one word changed. Without this every map reads empty and the renderers fall through to
# their fallbacks, which is a different code path from the one production takes.
sf_load_logging() {
    eval "$(sed 's/^declare -A /declare -gA /' "$CLI_ROOT/utils/logging.sh")"
}

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    sf_quiet_logs
    sf_load_logging
    logDir="$SF_SCRATCH/logs"
    mkdir -p "$logDir"
    blankLogFields
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

@test "writeLog appends the nine fields and the detail to the file the tag names" {
    seedStartingLogFields "$SF_SCRATCH/run-20260101" "coins_that_stack"
    setLogField ticket "coins_that_stack-task-a7f3c9-2.4"
    sf_call writeLog claims "reason=dispatched"
    [ "$SF_CALL_STATUS" -eq 0 ]
    run cat "$logDir/claims"
    [ "$status" -eq 0 ]
    [[ "$output" == claims*"run=run-20260101 repo=coins_that_stack ticket=coins_that_stack-task-a7f3c9-2.4 label=- agent=- branch=- target=- session=- worktree=- reason=dispatched" ]]
    [[ "$output" == *$'\t'* ]]
}

@test "writeLog paints the block on stdout when the run is not quiet" {
    unset SF_LOG_QUIET
    seedStartingLogFields "$SF_SCRATCH/run-20260101" "coins_that_stack"
    run writeLog claims "reason=dispatched"
    [ "$status" -eq 0 ]
    [[ "$output" == *"DISPATCHED"* ]]
    [ -f "$logDir/claims" ]
}

@test "setLogField refuses a key that is not one of the nine" {
    sf_call setLogField bogus "value"
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ -z "${logFields[bogus]+set}" ]
}

@test "setLogField turns an empty value into a dash" {
    sf_call setLogField ticket ""
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "${logFields[ticket]}" = "-" ]
}

@test "clearLogFields keeps the run and the repo and dashes the rest" {
    seedStartingLogFields "$SF_SCRATCH/run-20260101" "coins_that_stack"
    setLogField ticket "coins_that_stack-task-a7f3c9-2.4"
    sf_call clearLogFields
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "${logFields[run]}" = "run-20260101" ]
    [ "${logFields[repo]}" = "coins_that_stack" ]
    [ "${logFields[ticket]}" = "-" ]
}

@test "takeLogFieldsFromEnvironment fills the fields from a one-shot caller's environment" {
    export SF_LOG_RUN="run-7" SF_TICKET="coins_that_stack-task-a7f3c9-2.4" SF_SESSION="a1b2c3"
    sf_call takeLogFieldsFromEnvironment
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "${logFields[run]}" = "run-7" ]
    [ "${logFields[ticket]}" = "coins_that_stack-task-a7f3c9-2.4" ]
    [ "${logFields[session]}" = "a1b2c3" ]
    [ "${logFields[repo]}" = "-" ]
}

@test "takeLogFieldsFromEnvironment falls back to the log directory for the run" {
    export SF_PROJECT_DIR="coins_that_stack"
    sf_call takeLogFieldsFromEnvironment
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "${logFields[run]}" = "logs" ]
    [ "${logFields[repo]}" = "coins_that_stack" ]
}

@test "logSentence reads the agent and the ticket off a dispatch" {
    seedStartingLogFields "$SF_SCRATCH/run-20260101" "coins_that_stack"
    setLogField agent "engineer"
    setLogField ticket "coins_that_stack-task-a7f3c9-2.4"
    run logSentence claims "reason=dispatched"
    [ "$status" -eq 0 ]
    [ "$output" = "engineer dispatched on coins_that_stack-task-a7f3c9-2.4" ]
}

@test "logSentence says what a bypass peg is for instead of naming a worker" {
    run logSentence claims "reason=bypassed"
    [ "$status" -eq 0 ]
    [ "$output" = "closed a bypass peg — it holds dependencies and is never worked" ]
}

@test "logSentence prefers the message over the reason" {
    run logSentence errors 'reason=bd-failure msg="bd refused the claim"'
    [ "$status" -eq 0 ]
    [ "$output" = "bd refused the claim" ]
}

@test "logSentence turns a reason nobody wrote a phrase for into readable words" {
    run logSentence waiting "reason=gate-unworkable"
    [ "$status" -eq 0 ]
    [ "$output" = "gate unworkable" ]
}

@test "logSentence refuses a detail that carries neither a message nor a reason" {
    run logSentence waiting "ticks=3"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "renderLogBlockForTerminal names the repo, the status word, the sentence and the pr target" {
    seedStartingLogFields "$SF_SCRATCH/run-20260101" "coins_that_stack"
    setLogField agent "engineer"
    setLogField ticket "coins_that_stack-task-a7f3c9-2.4"
    setLogField target "main"
    run renderLogBlockForTerminal claims "reason=dispatched"
    [ "$status" -eq 0 ]
    [[ "$output" == *$'\n  coins_that_stack  ·  '* ]]
    [[ "$output" == *"  ✓ DISPATCHED"* ]]
    [[ "$output" == *"  engineer dispatched on coins_that_stack-task-a7f3c9-2.4"* ]]
    [[ "$output" == *"  ticket coins_that_stack-task-a7f3c9-2.4   agent engineer   → main"* ]]
}

@test "renderLogBlockForTerminal falls back to the working directory when no repo is named" {
    run renderLogBlockForTerminal waiting "reason=frontier_empty"
    [ "$status" -eq 0 ]
    [[ "$output" == *"  ·  $PWD"* ]]
    [[ "$output" == *"  ◆ WAITING"* ]]
    [[ "$output" == *"  the frontier is empty — nothing is ready"* ]]
}

@test "logDetailPairs pairs the detail and skips the keys the block already says" {
    run logDetailPairs 'reason=bd-failure exit=3 gate=coins_that_stack-feature-a7f3c9-2 msg="bd refused"'
    [ "$status" -eq 0 ]
    [ "$output" = "exit 3   gate coins_that_stack-feature-a7f3c9-2   " ]
}

@test "getSpawnedAgent reads the agent off the last backgrounded line of the spawn log" {
    printf 'backgrounded · a1b2c3d4\nbackgrounded · e5f6g7h8\n' >"$SF_SCRATCH/spawn.log"
    run getSpawnedAgent "$SF_SCRATCH/spawn.log"
    [ "$status" -eq 0 ]
    [ "$output" = "e5f6g7h8" ]
}