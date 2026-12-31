#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export PATH="$(sf_stub_bin):$PATH"
    unset SF_MAX_PARALLEL SF_AGENT_COMMAND SF_AGENT_LAUNCH_COMMAND
    export SF_ENV_FILE="$SF_SCRATCH/spider-factory.env"
    sf_load utils/user-env.sh
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

@test "loadSpiderFactoryEnv fills a key that is unset and leaves one already exported alone" {
    cat >"$SF_ENV_FILE" <<'ENV'
SF_MAX_PARALLEL=4
SF_AGENT_COMMAND=claude
ENV
    SF_MAX_PARALLEL=9
    export SF_MAX_PARALLEL

    loadSpiderFactoryEnv

    [ "$SF_MAX_PARALLEL" = "9" ]
    [ "$SF_AGENT_COMMAND" = "claude" ]
}

@test "loadSpiderFactoryEnv strips a line's quotes and expands $HOME in its value" {
    cat >"$SF_ENV_FILE" <<'ENV'
SF_LOG_ROOT=$HOME/.spider-factory/logs
SF_ALLOWED_LABELS="*"
ENV

    loadSpiderFactoryEnv

    [ "$SF_LOG_ROOT" = "$HOME/.spider-factory/logs" ]
    [ "$SF_ALLOWED_LABELS" = "*" ]
}

@test "loadSpiderFactoryEnv names a line that is not KEY=value on stderr and loads nothing from it" {
    cat >"$SF_ENV_FILE" <<'ENV'
this is not a setting
SF_MAX_PARALLEL=4
ENV

    sf_call loadSpiderFactoryEnv 2>"$SF_SCRATCH/stderr"
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$(cat "$SF_SCRATCH/stderr")" = "ignoring $SF_ENV_FILE:1 — not a KEY=value line: this is not a setting" ]
    [ "$SF_MAX_PARALLEL" = "4" ]
}

@test "loadSpiderFactoryEnv composes the launch command from the agent command, whatever the file says" {
    cat >"$SF_ENV_FILE" <<'ENV'
SF_AGENT_LAUNCH_COMMAND=claude --add-dir /somewhere/else
SF_AGENT_COMMAND=claude
ENV

    loadSpiderFactoryEnv

    [ "$SF_AGENT_LAUNCH_COMMAND" = "claude --add-dir $spiderFactoryRoot" ]
}