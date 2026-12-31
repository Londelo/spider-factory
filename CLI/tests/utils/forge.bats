#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export PATH="$(sf_stub_bin):$PATH"
    sf_init_repo
    sf_load utils/forge.sh
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

# `command -v` is a shell builtin, so no stub on PATH can answer it, and this machine has a real gh on
# PATH. A function named command shadows the builtin for this shell, and it is what decides which forge
# CLI detectForge finds. `enable -n command` is not the way: it deletes the builtin outright, leaving
# nothing for the function to stand in for.
command() {
    [[ "$2" == "$SF_FORGE_CLI_PRESENT" ]]
}

@test "detectForge names the forge off the remote url, and the tool that forge owns" {
    sf_git remote add origin https://gitlab.example.test/group/repo.git
    run detectForge "$SF_SCRATCH/repo"
    [ "$status" -eq 0 ]
    [ "$output" = "gitlab" ]

    sf_git remote set-url origin https://github.com/Londelo/repo.git
    run detectForge "$SF_SCRATCH/repo"
    [ "$status" -eq 0 ]
    [ "$output" = "github" ]

    run forgeToolFor gitlab
    [ "$output" = "glab" ]
    run forgeToolFor github
    [ "$output" = "gh" ]
}

@test "detectForge reads the forge off the refs a remote publishes when the url names neither" {
    sf_git remote add origin https://git.example.test/repo.git
    sf_stub git
    hash -r
    sf_seed_stub git "abc123	refs/merge-requests/1/head"

    run detectForge "$SF_SCRATCH/repo"
    [ "$status" -eq 0 ]
    [ "$output" = "gitlab" ]

    sf_seed_stub git "abc123	refs/pull/1/head"
    run detectForge "$SF_SCRATCH/repo"
    [ "$status" -eq 0 ]
    [ "$output" = "github" ]
}

@test "detectForge falls back to whichever forge CLI the machine holds" {
    sf_git remote add origin https://git.example.test/repo.git
    sf_stub git
    sf_seed_stub git ""

    export SF_FORGE_CLI_PRESENT=none
    run detectForge "$SF_SCRATCH/repo"
    [ "$status" -eq 0 ]
    [ -z "$output" ]

    export SF_FORGE_CLI_PRESENT=gh
    run detectForge "$SF_SCRATCH/repo"
    [ "$status" -eq 0 ]
    [ "$output" = "github" ]

    export SF_FORGE_CLI_PRESENT=glab
    run detectForge "$SF_SCRATCH/repo"
    [ "$status" -eq 0 ]
    [ "$output" = "gitlab" ]
}