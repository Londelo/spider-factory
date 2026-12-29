#!/usr/bin/env bats

load helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    mkdir -p "$SF_SCRATCH/bin"
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s/sf.argv"\n' "$SF_SCRATCH" >"$SF_SCRATCH/bin/sf"
    chmod +x "$SF_SCRATCH/bin/sf"
    PATH="$SF_SCRATCH/bin:$PATH"
    export PATH
    sf_stub bd
    sf_seed_stub bd '[]'
    export SF_ENV_FILE="$SF_SCRATCH/none.env"
    export SF_PLUGIN_ROOT="$SF_SCRATCH/plugins"
    export CLAUDE_CONFIG_DIR="$SF_SCRATCH/claude"
    factoryRoot="$(cd "$CLI_ROOT/.." && pwd)"
    sf_quiet_logs
}

teardown() {
    cd /
    rm -rf "$SF_SCRATCH"
}

@test "overseer hands the whole prompt to the overseer agent, every word of it" {
    cd "$SF_SCRATCH"
    SF_AGENT_COMMAND="sf run" run bash "$CLI_ROOT/src/overseer-agent.sh" is this tower making progress
    [ "$status" -eq 0 ]
    [ "$(cat "$SF_SCRATCH/sf.argv")" = "run --add-dir $factoryRoot --plugin-dir $SF_SCRATCH/plugins/overseer --settings {\"skillOverrides\":{}} --agent overseer is this tower making progress" ]
}

@test "overseer refuses an agent command that is not on PATH before it execs" {
    cd "$SF_SCRATCH"
    run env SF_AGENT_COMMAND="no-such-agent-command" bash "$CLI_ROOT/src/overseer-agent.sh"
    [ "$status" -eq 1 ]
    [ "$output" = "overseer: the agent command 'no-such-agent-command' is not on PATH — fix SF_AGENT_COMMAND, or leave it unset to get 'claude'" ]
    [ ! -e "$SF_SCRATCH/sf.argv" ]
}