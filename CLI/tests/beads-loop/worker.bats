#!/usr/bin/env bats

load ../helpers

# The launcher and the post-check belong to CLI/utils/spawn.sh and are tested there; here they are stubs,
# so a test exercises the context file spawnWorker writes and the failure it records, not the spawn.
SF_STUB_SPAWN_STATUS=0
SF_STUB_LOADED_STATUS=0

spawnBackgroundAgent() {
    printf '%s\n' "$*" >>"$SF_STUB_LOG/spawn.argv"
    printf 'backgrounded · abc123\n' >>"$4"
    return "$SF_STUB_SPAWN_STATUS"
}

checkBackgroundAgentLoaded() {
    printf '%s\n' "$*" >>"$SF_STUB_LOG/loaded.argv"
    return "$SF_STUB_LOADED_STATUS"
}

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    SF_STUB_SPAWN_STATUS=0
    SF_STUB_LOADED_STATUS=0
    sf_quiet_logs
    sf_load utils/console.sh
    sf_load utils/logging.sh
    sf_load src/beads-loop/logs.sh
    sf_loop_globals
    sf_load src/beads-loop/worker.sh
    logDir="$SF_SCRATCH/logs"
    logRoot="$SF_SCRATCH/log-root"
    towerDir="$SF_SCRATCH/tower"
    mkdir -p "$logDir" "$towerDir" "$SF_STUB_LOG"
    blankLogFields
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

@test "buildWorkerPrompt hands the lead the rule that merges the branch's pull request through the forge" {
    run buildWorkerPrompt "repo-epic-a7f3c9-0" "repo-epic" lead "main"
    [[ "$output" == *"Your ticket: repo-epic-a7f3c9-0."* ]]
    [[ "$output" == *"merge this branch's own pull request into"* ]]
    [[ "$output" == *"never a local"* ]]
}

@test "buildWorkerPrompt forbids a worker from touching the branch, and names its tower as a literal" {
    run buildWorkerPrompt "repo-task-a7f3c9-1.2" "feature/one" engineer "repo-epic-a7f3c9-0"
    [[ "$output" == *"never merge"* ]]
    [[ "$output" != *"merge this branch's own pull request"* ]]
    [[ "$output" == *"$towerDir"* ]]
}

@test "spawnWorker writes the context file the Stop hook and sf commit read, then spawns" {
    sf_call spawnWorker "$SF_SCRATCH/worktree" "repo-task-a7f3c9-1.2" engineer "feature/one" \
        "repo-epic-a7f3c9-0" backend-logic "$logDir/spawn-feature+one-1.2" "$logRoot/worker-context/feature+one"
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$spawnFailure" = "" ]
    [ "$(cat "$logRoot/worker-context/feature+one")" = "ticket=repo-task-a7f3c9-1.2
branch=feature/one
pr_target=repo-epic-a7f3c9-0
agent=engineer
label=backend-logic
tower=$towerDir
kind=task" ]
    grep -q "^engineer " "$(sf_stubbed spawn)"
}

@test "spawnWorker records launcher-failed when the launcher itself dies, and leaves the ticket to the caller" {
    SF_STUB_SPAWN_STATUS=1

    sf_call spawnWorker "$SF_SCRATCH/worktree" "repo-task-a7f3c9-1.2" engineer "feature/one" \
        "repo-epic-a7f3c9-0" backend-logic "$logDir/spawn-feature+one-1.2" "$logRoot/worker-context/feature+one"
    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$spawnFailure" = "launcher-failed" ]
    [ ! -f "$(sf_stubbed loaded)" ]
}

@test "spawnWorker records agent-not-loaded when the session never came up as that agent" {
    SF_STUB_LOADED_STATUS=1

    sf_call spawnWorker "$SF_SCRATCH/worktree" "repo-task-a7f3c9-1.2" engineer "feature/one" \
        "repo-epic-a7f3c9-0" backend-logic "$logDir/spawn-feature+one-1.2" "$logRoot/worker-context/feature+one"
    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$spawnFailure" = "agent-not-loaded" ]
}