#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export PATH="$SF_SCRATCH/bin:$PATH"
    sf_quiet_logs
    sf_load utils/console.sh
    sf_load utils/logging.sh
    sf_load utils/spawn.sh
    sf_load src/beads-loop/logs.sh
    sf_loop_globals
    sf_load src/beads-loop/preflight.sh
    logDir="$SF_SCRATCH/logs"
    mkdir -p "$logDir"
    blankLogFields
    spiderFactoryRoot="$SF_SCRATCH/factory"
    mkdir -p "$spiderFactoryRoot/.claude/agents"
    writeAgentDefinition engineer
}

writeAgentDefinition() {
    printf -- '---\ndescription: %s\n---\n\nWork.\n' "$1" >"$spiderFactoryRoot/.claude/agents/$1.md"
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

@test "requireToolsOnPath passes when every tool it needs is on PATH" {
    agentCommand=claude
    sf_stub claude
    run requireToolsOnPath
    [ "$status" -eq 0 ]
}

@test "requireToolsOnPath ends the run naming the tool it could not find" {
    agentCommand="sf-agent-command-that-is-not-on-any-path"
    run requireToolsOnPath
    [ "$status" -eq 1 ]
    [ "${lines[0]}" = "sf-agent-command-that-is-not-on-any-path not found on PATH" ]
}

@test "requireAgentDefinitionsResolve passes when every agent file is there and readable" {
    local agentName
    for agentName in $(printf '%s\n' "${AGENT[@]}" "$leadAgentName" | sort -u); do
        writeAgentDefinition "$agentName"
    done
    run requireAgentDefinitionsResolve
    [ "$status" -eq 0 ]
}

@test "requireAgentDefinitionsResolve logs the agent and ends the run on the first missing file" {
    writeAgentDefinition lead
    run requireAgentDefinitionsResolve
    [ "$status" -eq 1 ]
    [ "${lines[0]}" = "no agent named 'frontend' — expected it at $spiderFactoryRoot/.claude/agents/frontend.md. Every spawn in this CLI names an agent file that must exist under $spiderFactoryRoot/.claude/agents/" ]
    grep -q 'reason=agent-definition-missing agent=frontend' "$logDir/errors"
}

@test "requireNumericSettingsFromEnvironment passes when all three knobs are digits" {
    maximumParallelWorkers=4 pollSeconds=3 maximumTicketsDone=0
    run requireNumericSettingsFromEnvironment
    [ "$status" -eq 0 ]
}

@test "requireNumericSettingsFromEnvironment names the knob that is not a number" {
    maximumParallelWorkers=4 pollSeconds=three maximumTicketsDone=0
    run requireNumericSettingsFromEnvironment
    [ "$status" -eq 1 ]
    [ "${lines[0]}" = "SF_POLL_S=three is not a number" ]
}

@test "requireGateFlagsAreSwitches passes on 0 and 1 for both levels" {
    SF_AGENT_FEATURE_GATES=0 SF_AGENT_EPIC_GATES=1
    run requireGateFlagsAreSwitches
    [ "$status" -eq 0 ]
}

@test "requireGateFlagsAreSwitches ends the run on a value that is neither switch" {
    SF_AGENT_FEATURE_GATES=yes SF_AGENT_EPIC_GATES=1
    run requireGateFlagsAreSwitches
    [ "$status" -eq 1 ]
    [ "${lines[0]}" = "SF_AGENT_FEATURE_GATES=yes is not a switch — it is either 0 (a human closes that gate) or 1 (the lead agent does)" ]
}

@test "requireUsablePollInterval passes on an interval that divides 60" {
    pollSeconds=15
    run requireUsablePollInterval
    [ "$status" -eq 0 ]
}

@test "requireUsablePollInterval ends the run on an interval that does not divide 60" {
    pollSeconds=7
    run requireUsablePollInterval
    [ "$status" -eq 1 ]
    [ "${lines[0]}" = "SF_POLL_S=7 is unusable — it must divide 60 (1 2 3 4 5 6 10 12 15 20 30 60)" ]
}

@test "gateKindIsSwitchedOn hands a gate to the lead only when its own level flag is on" {
    agentHandlesFeatureGates=1 agentHandlesEpicGates=0
    sf_call gateKindIsSwitchedOn feature
    [ "$SF_CALL_STATUS" -eq 0 ]
    sf_call gateKindIsSwitchedOn epic
    [ "$SF_CALL_STATUS" -eq 1 ]
    sf_call gateKindIsSwitchedOn task
    [ "$SF_CALL_STATUS" -eq 1 ]
}