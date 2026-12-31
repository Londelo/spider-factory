#!/usr/bin/env bats

load helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    export SF_SCRATCH
    export SF_LOG_ROOT="$SF_SCRATCH/logs"
    export SF_ENV_FILE="$SF_SCRATCH/none.env"
    sf_init_repo
    git init --quiet --bare --initial-branch=main "$SF_SCRATCH/origin.git"
    git -C "$SF_SCRATCH/repo" remote add origin "$SF_SCRATCH/origin.git"
    git -C "$SF_SCRATCH/repo" update-ref refs/remotes/origin/main "$(sf_git rev-parse HEAD)"
}

teardown() {
    cd /
    rm -rf "$SF_SCRATCH"
}

@test "commitEverything names the branch and falls back to manual when no dispatch context exists" {
    printf 'work\n' >>"$SF_SCRATCH/repo/seed.txt"
    cd "$SF_SCRATCH/repo"
    run bash "$CLI_ROOT/src/commit.sh" "the diary entry saves"
    [ "$status" -eq 0 ]
    [ "$(sf_git log -1 --format=%s)" = "manual:main:the diary entry saves" ]
}

@test "commitEverything takes the agent off the dispatch context the loop wrote for this repo" {
    mkdir -p "$SF_LOG_ROOT/worker-context"
    printf 'agent=engineer\nbranch=main\n' >"$SF_LOG_ROOT/worker-context/repo"
    printf 'work\n' >>"$SF_SCRATCH/repo/seed.txt"
    cd "$SF_SCRATCH/repo"
    run bash "$CLI_ROOT/src/commit.sh" "the record box"
    [ "$status" -eq 0 ]
    [ "$(sf_git log -1 --format=%s)" = "engineer:main:the record box" ]
}

@test "commitEverything refuses a detached HEAD, which names no branch in the subject" {
    sf_git checkout --detach
    cd "$SF_SCRATCH/repo"
    run bash "$CLI_ROOT/src/commit.sh" "nothing to name"
    [ "$status" -eq 1 ]
    [ "$output" = "commit: this is a detached HEAD — there is no branch to name in the message." ]
    [ "$(sf_git log -1 --format=%s)" = "seed" ]
}