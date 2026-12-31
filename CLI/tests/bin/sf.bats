#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    mkdir -p "$SF_SCRATCH/bin" "$SF_SCRATCH/outside" "$SF_SCRATCH/engines"
    factoryRoot="$(cd "$CLI_ROOT/.." && pwd)"
    export SF_ENV_FILE="$SF_SCRATCH/none.env"
    export SF_AGENT_COMMAND="sf-agent"
    sf_stub sf-agent
    PATH="$SF_SCRATCH/bin:$PATH"
    export PATH
    cd "$factoryRoot"
}

teardown() {
    cd /
    rm -rf "$SF_SCRATCH"
}

outsideFactory() {
    cd "$SF_SCRATCH/outside"
}

# One command walks the guard; the other five call the same requireInsideFactory and take the same branch.
# The one command that does not refuse is bare sf, and tests 3 and 4 are its half of this.
@test "sf hook refuses to run from outside the factory" {
    outsideFactory
    run bash "$CLI_ROOT/bin/sf" hook stop
    [ "$status" -eq 1 ]
    [ "$output" = "sf: that command runs only from inside the spider factory at $factoryRoot — cd into it, or anywhere under it, and run it again; bare 'sf' opens a session from anywhere" ]
}

@test "sf loop refuses a tower with no beads database before it dispatches" {
    sf_stub bd
    sf_seed_stub bd '{"issue": "not a list"}'
    run bash "$CLI_ROOT/bin/sf" loop
    [ "$status" -eq 1 ]
    [ "$output" = "sf: no beads database found from $factoryRoot — cd into the tower project and re-run" ]
}

@test "bare sf opens a session from the factory root and passes its arguments through" {
    run bash "$CLI_ROOT/bin/sf" -- --prompt for the agent
    [ "$status" -eq 0 ]
    [ "$(<"$(sf_stubbed sf-agent)")" = "-- --prompt for the agent" ]
}

# The stub is found on PATH whatever the cwd, so the directory the session opened in is the only thing
# that tells the move from no move — the stub records $PWD and the assertion is on that.
@test "bare sf moves to the factory root and opens a session from there when you are outside it" {
    cat >"$SF_SCRATCH/bin/sf-agent" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\$PWD" >>"$SF_STUB_LOG/sf-agent.pwd"
STUB
    chmod +x "$SF_SCRATCH/bin/sf-agent"
    outsideFactory
    run bash "$CLI_ROOT/bin/sf"
    [ "$status" -eq 0 ]
    [ "$(<"$SF_STUB_LOG/sf-agent.pwd")" = "$factoryRoot" ]
}

# The planner is reached through `exec`, so the stub is the agent command the code resolves and not the
# interpreter it runs under — a stub named bash re-enters itself forever.
@test "sf plan:epic hands the planner the epic kind and the prompt" {
    sf_stub bd
    sf_seed_stub bd '[]'
    export SF_PLUGIN_ROOT="$SF_SCRATCH/plugins"
    export CLAUDE_CONFIG_DIR="$SF_SCRATCH/claude"
    run bash "$CLI_ROOT/bin/sf" plan:epic a record box
    [ "$status" -eq 0 ]
    [ "$(<"$(sf_stubbed sf-agent)")" = "--add-dir $factoryRoot --plugin-dir $SF_SCRATCH/plugins/plan-epic --settings {\"skillOverrides\":{}} --agent plan-epic a record box" ]
}

@test "sf hook refuses a name that is not the one hook there is" {
    run bash "$CLI_ROOT/bin/sf" hook restart
    [ "$status" -eq 1 ]
    [ "$output" = "sf: unknown hook 'restart' — there is one: 'sf hook stop' finishes a worker's ticket." ]
}

@test "an unknown command is named and the six are listed back" {
    run bash "$CLI_ROOT/bin/sf" loopz
    [ "$status" -eq 1 ]
    [ "$output" = "sf: unknown command 'loopz' — there are six: 'sf loop', 'sf plan:epic', 'sf overseer', 'sf tower', 'sf commit', 'sf hook'. Try 'sf --help'." ]
}