#!/usr/bin/env bats

load ../helpers

# The launcher and the post-check belong to CLI/utils/spawn.sh and are tested there; here they are stubs,
# so a test exercises the context file spawnWorker writes and the failure it records, not the spawn.
SF_STUB_SPAWN_STATUS=0
SF_STUB_LOADED_STATUS=0
SF_STUB_LOAD_FAILURE=""
SF_STUB_WORKTREE_STATUS=0
SF_STUB_WORKTREE_FAILURE=""

spawnBackgroundAgent() {
    printf '%s\n' "$*" >>"$SF_STUB_LOG/spawn.argv"
    printf 'backgrounded · abc123\n' >>"$4"
    return "$SF_STUB_SPAWN_STATUS"
}

checkBackgroundAgentLoaded() {
    printf '%s\n' "$*" >>"$SF_STUB_LOG/loaded.argv"
    agentLoadFailure="$SF_STUB_LOAD_FAILURE"
    return "$SF_STUB_LOADED_STATUS"
}

# The worktree belongs to git.sh and is tested there; dispatchWorker reads three globals off it and nothing else.
ensureWorktree() {
    worktreePath=""
    worktreeAside=""
    worktreeFailure="$SF_STUB_WORKTREE_FAILURE"
    (( SF_STUB_WORKTREE_STATUS == 0 )) || return 1
    worktreePath="$SF_SCRATCH/worktree"
}

worktreePathFor() { printf '%s' "$SF_SCRATCH/worktrees/${1//\//+}"; }

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export PATH="$(sf_stub_bin):$PATH"
    SF_STUB_SPAWN_STATUS=0
    SF_STUB_LOADED_STATUS=0
    SF_STUB_LOAD_FAILURE=""
    SF_STUB_WORKTREE_STATUS=0
    SF_STUB_WORKTREE_FAILURE=""
    sf_quiet_logs
    sf_load utils/console.sh
    sf_load utils/logging.sh
    declare -gA logFields=()
    sf_load src/beads-loop/logs.sh
    sf_loop_globals
    sf_load src/beads-loop/claim.sh
    sf_load src/beads-loop/worker.sh
    logDir="$SF_SCRATCH/logs"
    logRoot="$SF_SCRATCH/log-root"
    towerDir="$SF_SCRATCH/tower"
    mkdir -p "$logDir" "$towerDir" "$SF_STUB_LOG"
    blankLogFields
    sf_stub bd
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

@test "dispatchWorker counts the ticket, carries the session on the log line, and writes the dispatched claim" {
    sf_call dispatchWorker "repo-task-a7f3c9-1.2" engineer "feature/one" "repo-epic-a7f3c9-0" backend-logic

    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$claimedThisRun" -eq 1 ]
    [ "${logFields[session]}" = "abc123" ]
    [ "$(logTail claims)" = "reason=dispatched" ]
}

@test "dispatchWorker refuses a branch holding commits origin has never seen, and leaves the ticket claimed" {
    SF_STUB_WORKTREE_STATUS=1
    SF_STUB_WORKTREE_FAILURE="unpushed-commits"

    sf_call dispatchWorker "repo-task-a7f3c9-1.2" engineer "feature/one" "repo-epic-a7f3c9-0" backend-logic

    [ "$SF_CALL_STATUS" -eq 1 ]
    [[ "$(logTail errors)" == *"reason=branch-has-unpushed-commits"* ]]
    [[ "$(logTail errors)" == *"recover them with git reflog"* ]]
    [ ! -f "$(sf_stubbed spawn)" ]
    [ ! -f "$(sf_stubbed bd)" ]
}

@test "dispatchWorker hands the ticket back and stops the run when the agent never loaded" {
    SF_STUB_LOADED_STATUS=1
    SF_STUB_LOAD_FAILURE="the launcher fell back to the default template"

    run dispatchWorker "repo-task-a7f3c9-1.2" engineer "feature/one" "repo-epic-a7f3c9-0" backend-logic

    [ "$status" -eq 1 ]
    [[ "$output" == *"the engineer agent never loaded for repo-task-a7f3c9-1.2"* ]]
    [ "$(sf_stub_says bd)" = "unclaim repo-task-a7f3c9-1.2" ]
    [[ "$(logTail errors)" == 'reason=agent-not-loaded msg="the launcher fell back to the default template"'* ]]
}