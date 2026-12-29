#!/usr/bin/env bash
# helpers.bash — the shared harness for CLI unit tests. Loaded by every .bats file with `load ../helpers`.
#   sf_load sources a CLI file the way the engine sources it.
#   sf_stub puts a fake command on PATH: it prints $SF_STUB_FIXTURES/<name>.out, exits $SF_STUB_FIXTURES/<name>.exit,
#     and appends every argv it was called with to $SF_STUB_LOG/<name>.argv so a test can assert on the call.
#   sf_scratch is a temp dir that dies with the test.
#
#   TRAP — a CLI file with a top-level `declare -A` does not stay associative under bats. Bats runs a test
#   file's top-level code inside a function, so those maps become locals of that function and die when it
#   returns; every lookup then reads empty and the code under test silently takes its fallback paths, which
#   can leave a test green for the wrong reason. Source such a file with its maps forced to `declare -gA`.
#
#   TWO LIMITS of the stub, both of which cost an agent an afternoon:
#   one fixture serves one command, so a command called twice with different expected output (`gh pr list`
#   then `gh pr create`) needs a local stub that branches on argv — the subcommand is $2, not $1.
#   `sf_seed_stub` writes with printf '%s', so seeding an empty string hands jq no JSON at all rather than
#   an empty one; seed `{}` or the shape the caller actually reads.
#   `command -v` is a builtin, so no stub on PATH is ever consulted — drive the branch off the input the
#   code reads instead, or shadow the builtin with a function named `command`. Never `enable -n command`:
#   it deletes the builtin outright and leaves nothing for the function to stand in for.

CLI_TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLI_ROOT="$(dirname "$CLI_TESTS_DIR")"

sf_load() { source "$CLI_ROOT/$1"; }

sf_scratch() {
    mktemp -d "${TMPDIR:-/tmp}/sf-test.XXXXXX"
}

sf_stub_bin() {
    printf '%s' "$SF_SCRATCH/bin"
}

sf_stub() {
    local name="$1" stubFile
    mkdir -p "$SF_SCRATCH/bin" "$SF_STUB_LOG" "$SF_STUB_FIXTURES"
    stubFile="$SF_SCRATCH/bin/$name"
    cat >"$stubFile" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$SF_STUB_LOG/$name.argv"
[[ -f "$SF_STUB_FIXTURES/$name.out" ]] && cat "$SF_STUB_FIXTURES/$name.out"
[[ -f "$SF_STUB_FIXTURES/$name.exit" ]] && exit "\$(cat "$SF_STUB_FIXTURES/$name.exit")"
exit 0
STUB
    chmod +x "$stubFile"
}

sf_stubbed() {
    printf '%s' "$SF_STUB_LOG/$1.argv"
}

sf_stub_says() {
    local stubFile
    stubFile="$(sf_stubbed "$1")"
    [[ -f "$stubFile" ]] && cat "$stubFile"
}

sf_seed_stub() {
    mkdir -p "$SF_STUB_FIXTURES"
    printf '%s' "$2" >"$SF_STUB_FIXTURES/$1.out"
}

sf_stub_exit() {
    mkdir -p "$SF_STUB_FIXTURES"
    printf '%s' "$2" >"$SF_STUB_FIXTURES/$1.exit"
}

sf_git() {
    git -C "$SF_SCRATCH/repo" "$@"
}

sf_init_repo() {
    local dir="$SF_SCRATCH/repo"
    mkdir -p "$dir"
    git -C "$dir" init --quiet --initial-branch=main
    git -C "$dir" config user.name test
    git -C "$dir" config user.email test@example.test
    printf 'seed\n' >"$dir/seed.txt"
    git -C "$dir" add -A
    git -C "$dir" commit --quiet -m seed
}

sf_loop_globals() {
    declare -gA AGENT=(
        [backend-logic]=engineer
        [frontend-ui]=frontend
        [unit-tests]=tester-unit
        [feature-test]=tester-feature
        [epic-e2e-test]=tester-e2e
        [feature-review]=review
        [epic-review]=review
    )
    declare -gA numericSettingEnvName=(
        [maximumParallelWorkers]=SF_MAX_PARALLEL
        [pollSeconds]=SF_POLL_S
        [maximumTicketsDone]=SF_MAX_TICKETS
    )
    declare -gA allowedLabel=()
    declare -gA lastTickForWaitingReason=()
    leadAgentName="lead"
    bypassLabel="bypass"
    unwiredLabel="unwired"
    maximumParallelWorkers=0
    pollSeconds=0
    maximumTicketsDone=0
    logRoot=""
    agentCommand=""
    agentHandlesFeatureGates=0
    agentHandlesEpicGates=0
    waitingLineCadence=0
    tickCount=0
    claimedThisRun=0
    agentLoadFailure=""
}

sf_quiet_logs() {
    export SF_LOG_QUIET=1
}

# bats' `run` puts the command in a subshell, so a function that sets globals leaves them behind in there.
# sf_call runs in the current shell and leaves the exit status in $SF_CALL_STATUS.
sf_call() {
    SF_CALL_STATUS=0
    "$@" || SF_CALL_STATUS=$?
}