#!/usr/bin/env bats

load ../helpers

sf_load utils/console.sh

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    sfConsoleName=""
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

@test "say prefixes the line with the speaker once one is named" {
    nameTheSpeaker "loop"
    run say "started"
    [ "$status" -eq 0 ]
    [ "$output" = "loop: started" ]
}

@test "say carries the line bare when no speaker is named" {
    run say "started"
    [ "$status" -eq 0 ]
    [ "$output" = "started" ]
}

@test "tell writes to stderr and leaves stdout empty" {
    nameTheSpeaker "loop"
    tell "started" >"$SF_SCRATCH/out" 2>"$SF_SCRATCH/err"
    [ "$(<"$SF_SCRATCH/out")" = "" ]
    [ "$(<"$SF_SCRATCH/err")" = "loop: started" ]
}

@test "plain carries the line exactly and adds no speaker of its own" {
    nameTheSpeaker "loop"
    run plain "key=value"
    [ "$status" -eq 0 ]
    [ "$output" = "key=value" ]
}

@test "die says the line on stderr and exits 1" {
    callStatus=0
    ( nameTheSpeaker "loop"; die "no beads database" ) >"$SF_SCRATCH/out" 2>"$SF_SCRATCH/err" || callStatus=$?
    [ "$callStatus" -eq 1 ]
    [ "$(<"$SF_SCRATCH/out")" = "" ]
    [ "$(<"$SF_SCRATCH/err")" = "loop: no beads database" ]
}

@test "reportMissingFromInstall names the missing thing, the place and the hint" {
    callStatus=0
    ( reportMissingFromInstall "skill" "/opt/spider-factory/skills/bead-tower" "run the installer again" ) \
        >"$SF_SCRATCH/out" 2>"$SF_SCRATCH/err" || callStatus=$?
    [ "$callStatus" -eq 1 ]
    [ "$(<"$SF_SCRATCH/err")" = "the skill is missing at /opt/spider-factory/skills/bead-tower — this install is broken. run the installer again." ]
}

@test "requireBeadsToolsOnPath refuses the first tool that is not on PATH" {
    callStatus=0
    ( export PATH="$SF_SCRATCH/bin"; requireBeadsToolsOnPath ) 2>"$SF_SCRATCH/err" || callStatus=$?
    [ "$callStatus" -eq 1 ]
    [ "$(<"$SF_SCRATCH/err")" = "bd not found on PATH" ]
}

@test "requireBeadsProject passes a database that answers with a list" {
    sf_stub bd
    sf_seed_stub bd '[]'
    export PATH="$SF_SCRATCH/bin:$PATH"
    run requireBeadsProject
    [ "$status" -eq 0 ]
    [ "$(<"$(sf_stubbed bd)")" = "list --limit 1 --json" ]
}

@test "requireBeadsProject refuses a database that does not answer with a list" {
    sf_stub bd
    sf_seed_stub bd '{"issue": "not a list"}'
    export PATH="$SF_SCRATCH/bin:$PATH"
    callStatus=0
    ( export PATH="$SF_SCRATCH/bin:$PATH"; requireBeadsProject ) 2>"$SF_SCRATCH/err" || callStatus=$?
    [ "$callStatus" -eq 1 ]
    [ "$(<"$SF_SCRATCH/err")" = "no beads database found from $PWD — cd into the tower project and re-run" ]
}

@test "reportStopped says how many tickets the run claimed and where the log is" {
    claimedThisRun=3
    logDir="$SF_SCRATCH/logs"
    run reportStopped
    [ "$status" -eq 0 ]
    [ "$output" = $'\nstopped. claimed=3  log: '"$SF_SCRATCH/logs" ]
}