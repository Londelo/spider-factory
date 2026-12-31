#!/usr/bin/env bats

load ../helpers

# The hook finds its worker by session id on the claims line the loop wrote, and the landing path is the
# only place finished work reaches the forge: commit, push, the branch's pull request, the ticket's pr
# metadata, the close. bd, sf and gh are stubs; git is real against a bare origin in the scratch dir,
# because the side effects on that origin are the thing under test.

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export SF_LOG_ROOT="$SF_SCRATCH/logs"
    export SF_ENV_FILE="$SF_SCRATCH/none.env"
    export HOME="$SF_SCRATCH/home"
    export CLAUDE_CONFIG_DIR="$HOME/.claude"
    mkdir -p "$HOME/.claude/jobs/deadbeef" "$SF_LOG_ROOT/run-1" "$SF_STUB_LOG" "$SF_STUB_FIXTURES"
    printf '{"state":"done"}\n' >"$HOME/.claude/jobs/deadbeef/state.json"
    sf_quiet_logs
    sf_stub bd
    sf_seed_stub bd '[{"id":"foobar-task-a7f3c9-1.1","status":"in_progress","title":"the ticket title"}]'
    stubSf
    stubGh
    git init --quiet --bare --initial-branch=main "$SF_SCRATCH/origin.git"
    git init --quiet --initial-branch=main "$SF_SCRATCH/wt"
    git -C "$SF_SCRATCH/wt" config user.name test
    git -C "$SF_SCRATCH/wt" config user.email test@example.test
    git -C "$SF_SCRATCH/wt" remote add origin "$SF_SCRATCH/origin.git"
    printf 'seed\n' >"$SF_SCRATCH/wt/seed.txt"
    git -C "$SF_SCRATCH/wt" add -A
    git -C "$SF_SCRATCH/wt" commit --quiet -m seed
    git -C "$SF_SCRATCH/wt" push --quiet -u origin main
    git -C "$SF_SCRATCH/wt" checkout --quiet -b feature/one
}

teardown() {
    cd /
    rm -rf "$SF_SCRATCH"
}

# `sf commit` is the whole of the commit: the stub stands in for it by committing what the hook staged.
stubSf() {
    cat >"$SF_SCRATCH/bin/sf" <<'SFSTUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$SF_STUB_LOG/sf.argv"
[[ "$1" == commit ]] && git commit --quiet -m "$2"
exit 0
SFSTUB
    chmod +x "$SF_SCRATCH/bin/sf"
}

# One command, three shapes: `pr list` (open, or any state for a gate) and `pr create`. The subcommand is
# $1 $2, so the fixtures are named for the pair rather than for the command.
stubGh() {
    cat >"$SF_SCRATCH/bin/gh" <<'GHSTUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$SF_STUB_LOG/gh.argv"
case " $* " in
    *" pr list "*) [[ -f "$SF_STUB_FIXTURES/gh-pr-list.out" ]] && cat "$SF_STUB_FIXTURES/gh-pr-list.out" ;;
    *" pr create "*) [[ -f "$SF_STUB_FIXTURES/gh-pr-create.out" ]] && cat "$SF_STUB_FIXTURES/gh-pr-create.out" ;;
esac
exit 0
GHSTUB
    chmod +x "$SF_SCRATCH/bin/gh"
}

seedClaims() {
    printf '%s\n' "$1" >"$SF_LOG_ROOT/run-1/claims"
}

seedDispatch() {
    seedClaims "reason=dispatched session=deadbeef ticket=foobar-task-a7f3c9-1.1 branch=feature/one target=main worktree=$SF_SCRATCH/wt agent=engineer label=backend-logic repo=$SF_SCRATCH/wt run=run-1 ${1:-}"
}

runHook() {
    run env PATH="$SF_SCRATCH/bin:$PATH" bash -c \
        'printf "%s" "{\"session_id\":\"deadbeef-1111\"}" | bash "$1"' _ \
        "$CLI_ROOT/src/agent-hooks/worker-stop.sh"
}

@test "the Stop hook leaves a session with no dispatched claims line alone, silently" {
    seedClaims "reason=dispatched session=abc12345 ticket=foobar-task-a7f3c9-1.1 branch=f target=main worktree=$SF_SCRATCH/wt agent=engineer"
    run bash -c 'printf "%s" "{\"session_id\":\"deadbeef-1111\"}" | bash "$1"' _ "$CLI_ROOT/src/agent-hooks/worker-stop.sh"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ ! -e "$SF_LOG_ROOT/run-1/errors" ]
}

@test "the Stop hook refuses a dispatched claims line that carries no ticket" {
    seedClaims "reason=dispatched session=deadbeef branch=f target=main worktree=$SF_SCRATCH/wt agent=engineer"
    run bash -c 'printf "%s" "{\"session_id\":\"deadbeef-1111\"}" | bash "$1"' _ "$CLI_ROOT/src/agent-hooks/worker-stop.sh"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    find "$SF_LOG_ROOT" -name errors -exec grep -l 'reason=claim-malformed' {} \; | grep -q .
}

@test "a worker parked on a question lands nothing and leaves its ticket claimed, carrying the question onto the errors line" {
    seedDispatch
    printf 'work\n' >>"$SF_SCRATCH/wt/seed.txt"
    printf '%s\n' '{"state":"blocked","needsAsk":{"text":"should I rebase onto main or merge it?"}}' \
        >"$CLAUDE_CONFIG_DIR/jobs/deadbeef/state.json"

    runHook

    [ "$status" -eq 0 ]
    [ ! -f "$(sf_stubbed bd)" ]
    [ ! -f "$(sf_stubbed sf)" ]
    [ ! -f "$(sf_stubbed gh)" ]
    [ -z "$(git -C "$SF_SCRATCH/origin.git" rev-parse --verify --quiet feature/one)" ]
    [ "$(git -C "$SF_SCRATCH/wt" log -1 --format=%s)" = "seed" ]
    grep -q 'reason=worker-needs-input' "$SF_LOG_ROOT/run-1/errors"
    grep -q 'needs="should I rebase onto main or merge it' "$SF_LOG_ROOT/run-1/errors"
}

@test "a finished task lands: committed, pushed, and the branch's new pull request written onto the ticket before it closes" {
    seedDispatch
    printf 'work\n' >>"$SF_SCRATCH/wt/seed.txt"
    sf_seed_stub gh-pr-create 'Creating pull request for feature/one into main
https://github.com/o/r/pull/7'

    runHook

    [ "$status" -eq 0 ]
    [ "$(git -C "$SF_SCRATCH/wt" log -1 --format=%s)" = "the ticket title" ]
    [ -n "$(git -C "$SF_SCRATCH/origin.git" rev-parse --verify --quiet feature/one)" ]
    grep -q 'pr create' "$(sf_stubbed gh)"
    grep -q -- '--set-metadata pr=https://github.com/o/r/pull/7' "$(sf_stubbed bd)"
    grep -q ' close foobar-task-a7f3c9-1.1 ' "$(sf_stubbed bd)"
    [ -f "$SF_LOG_ROOT/run-1/closes" ]
}

@test "a task whose branch already carries an open pull request reuses it, and commits nothing when the worktree is clean" {
    seedDispatch
    sf_seed_stub gh-pr-list 'https://github.com/o/r/pull/3'

    runHook

    [ "$status" -eq 0 ]
    [ ! -f "$(sf_stubbed sf)" ]
    grep -q -- '--set-metadata pr=https://github.com/o/r/pull/3' "$(sf_stubbed bd)"
    grep -q ' close foobar-task-a7f3c9-1.1 ' "$(sf_stubbed bd)"
    ! grep -q 'pr create' "$(sf_stubbed gh)"
}

@test "a gate lands on the pull request its branch already has in any state, and never opens one" {
    seedDispatch "kind=gate"
    sf_seed_stub gh-pr-list 'https://github.com/o/r/pull/2'

    runHook

    [ "$status" -eq 0 ]
    grep -q -- '--state all' "$(sf_stubbed gh)"
    ! grep -q 'pr create' "$(sf_stubbed gh)"
    grep -q -- '--set-metadata pr=https://github.com/o/r/pull/2' "$(sf_stubbed bd)"
    grep -q ' close foobar-task-a7f3c9-1.1 ' "$(sf_stubbed bd)"
}

@test "a push that fails lands nothing and leaves the ticket claimed, with the failure recorded" {
    seedDispatch
    printf 'work\n' >>"$SF_SCRATCH/wt/seed.txt"
    git -C "$SF_SCRATCH/wt" remote set-url origin "$SF_SCRATCH/gone.git"

    runHook

    [ "$status" -eq 0 ]
    [ ! -f "$(sf_stubbed gh)" ]
    ! grep -q ' close ' "$(sf_stubbed bd)"
    grep -q 'reason=push-failed' "$SF_LOG_ROOT/run-1/errors"
}