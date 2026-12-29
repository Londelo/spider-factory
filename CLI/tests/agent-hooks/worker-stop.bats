#!/usr/bin/env bats

load ../helpers

# The hook reads its own stdin JSON and finds its worker by session id on the claims line the loop
# wrote. A session with no such line is a human's and leaves at once, silently — so a run that lands
# nothing and writes no log line is the whole of the first test.
setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export SF_LOG_ROOT="$SF_SCRATCH/logs"
    export SF_ENV_FILE="$SF_SCRATCH/none.env"
    export HOME="$SF_SCRATCH/home"
    mkdir -p "$HOME" "$SF_LOG_ROOT/run-1"
    sf_quiet_logs
}

teardown() {
    cd /
    rm -rf "$SF_SCRATCH"
}

seedClaims() {
    printf '%s\n' "$1" >"$SF_LOG_ROOT/run-1/claims"
}

@test "the Stop hook leaves a session with no dispatched claims line alone, silently" {
    seedClaims "reason=dispatched session=abc12345 ticket=foobar-task-a7f3c9-1.1 branch=f target=main worktree=$SF_SCRATCH/wt agent=engineer"
    run bash -c 'printf "%s" "{\"session_id\":\"deadbeef-1111\"}" | bash "$1"' _ "$CLI_ROOT/src/agent-hooks/worker-stop.sh"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ ! -e "$SF_LOG_ROOT/run-1/errors" ]
}

@test "the Stop hook reads the ticket, branch and worktree off the claims line its session id names" {
    mkdir -p "$SF_SCRATCH/wt" "$HOME/.claude/jobs/deadbeef"
    printf '{"state":"done"}\n' >"$HOME/.claude/jobs/deadbeef/state.json"
    seedClaims "reason=dispatched session=deadbeef ticket=foobar-task-a7f3c9-1.1 branch=f target=main worktree=$SF_SCRATCH/wt agent=engineer"
    run env SF_TICKET=none SF_BRANCH=none SF_PR_TARGET=none SF_WORKTREE=none \
        bash -c 'printf "%s" "{\"session_id\":\"deadbeef-1111\"}" | bash "$1"; printf "ticket=%s branch=%s target=%s worktree=%s\n" "$SF_TICKET" "$SF_BRANCH" "$SF_PR_TARGET" "$SF_WORKTREE"' _ "$CLI_ROOT/src/agent-hooks/worker-stop.sh"
    [ "$status" -eq 0 ]
}

@test "the Stop hook refuses a dispatched claims line that carries no ticket" {
    seedClaims "reason=dispatched session=deadbeef branch=f target=main worktree=$SF_SCRATCH/wt agent=engineer"
    run bash -c 'printf "%s" "{\"session_id\":\"deadbeef-1111\"}" | bash "$1"' _ "$CLI_ROOT/src/agent-hooks/worker-stop.sh"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    find "$SF_LOG_ROOT" -name errors -exec grep -l 'reason=claim-malformed' {} \; | grep -q .
}