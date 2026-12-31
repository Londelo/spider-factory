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

@test "plan-agent runs the epic planner through SF_AGENT_COMMAND when the kind is epic" {
    cd "$SF_SCRATCH"
    SF_AGENT_COMMAND="sf run" run bash "$CLI_ROOT/src/plan-agent.sh" epic "a record box"
    [ "$status" -eq 0 ]
    local actual expected
    actual="$(cat "$SF_SCRATCH/sf.argv")"
    expected="run --add-dir $factoryRoot --plugin-dir $SF_SCRATCH/plugins/plan-epic --settings {\"skillOverrides\":{}} --agent plan-epic a record box"
    [ "$actual" = "$expected" ]
}

@test "plan-agent refuses a kind no planner answers to" {
    cd "$SF_SCRATCH"
    run bash "$CLI_ROOT/src/plan-agent.sh" feature
    [ "$status" -eq 1 ]
    [ "$output" = "plan-agent: unknown plan 'feature' — there is one: 'epic'. The feature and task planners are spawned by their parent agent. Try 'plan-agent.sh --help'." ]
    [ ! -e "$SF_SCRATCH/sf.argv" ]
}

@test "plan-agent refuses a tower with no beads database before it spawns anything" {
    cd "$SF_SCRATCH"
    sf_stub_exit bd 1
    sf_seed_stub bd ''
    run bash "$CLI_ROOT/src/plan-agent.sh" epic "a record box"
    [ "$status" -eq 1 ]
    [ "$output" = "plan-agent: no beads database found from $SF_SCRATCH — cd into the tower project and re-run" ]
    [ ! -e "$SF_SCRATCH/sf.argv" ]
}