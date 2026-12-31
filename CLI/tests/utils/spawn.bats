#!/usr/bin/env bats

load ../helpers

# The launcher is a stub on PATH, and SF_AGENT_LAUNCH_COMMAND points at it, so no test here ever starts a
# real claude session. The plugin and the ceiling belong to their own files and are stubs here too.
sf_stub_claude() {
    mkdir -p "$SF_SCRATCH/bin" "$SF_STUB_LOG" "$SF_STUB_FIXTURES"
    cat >"$(sf_stub_bin)/claude" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$SF_STUB_LOG/claude.argv"
case "$1" in
    agents) [[ -f "$SF_STUB_FIXTURES/claude.agents.out" ]] && cat "$SF_STUB_FIXTURES/claude.agents.out" ;;
    logs)   [[ -f "$SF_STUB_FIXTURES/claude.logs.out" ]] && cat "$SF_STUB_FIXTURES/claude.logs.out" ;;
    *)      [[ -f "$SF_STUB_FIXTURES/claude.spawn.out" ]] && cat "$SF_STUB_FIXTURES/claude.spawn.out" ;;
esac
exit 0
STUB
    chmod +x "$(sf_stub_bin)/claude"
}

sf_seed_agent() {
    mkdir -p "$spiderFactoryRoot/.claude/agents"
    printf -- '---\nname: %s\ndescription: what it does\n---\n\nbody\n' "$1" \
        >"$spiderFactoryRoot/.claude/agents/$1.md"
}

buildAgentPlugin() { printf '%s' "$SF_SCRATCH/plugin"; }
buildAgentSkillCeiling() { printf '%s' "$SF_SCRATCH/ceiling.json"; }

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export PATH="$(sf_stub_bin):$PATH"
    sf_stub_claude
    spiderFactoryRoot="$SF_SCRATCH/factory"
    SF_AGENT_COMMAND=""
    SF_AGENT_LAUNCH_COMMAND="$(sf_stub_bin)/claude"
    export SF_AGENT_COMMAND SF_AGENT_LAUNCH_COMMAND
    sf_load utils/console.sh
    sf_load utils/spawn.sh
    sf_seed_agent engineer
    mkdir -p "$SF_SCRATCH/worktree"
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

@test "requireAgentDefinition accepts an agent file that opens with ---, closes it, and carries a description" {
    sf_call requireAgentDefinition engineer
    [ "$SF_CALL_STATUS" -eq 0 ]
}

@test "requireAgentDefinition dies when the factory holds no agent file by that name" {
    run requireAgentDefinition nobody
    [ "$status" -eq 1 ]
    [[ "$output" == *"no agent named 'nobody'"* ]]
}

@test "requireAgentDefinition dies when the agent file's frontmatter carries no description" {
    printf -- '---\nname: engineer\n---\n\nbody\n' >"$spiderFactoryRoot/.claude/agents/engineer.md"

    run requireAgentDefinition engineer
    [ "$status" -eq 1 ]
    [[ "$output" == *"has no usable frontmatter"* ]]
}

@test "checkBackgroundAgentLoaded accepts a session that held working and named the agent in its header" {
    sf_seed_stub claude.agents '[{"id":"abc123","state":"working"}]'
    sf_seed_stub claude.logs 'starting @engineer in /tmp/sf-test/worktree'

    sf_call checkBackgroundAgentLoaded engineer abc123 1 0
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$agentLoadFailure" = "" ]
}

@test "checkBackgroundAgentLoaded names the failure when the session never appeared in agents --all" {
    sf_seed_stub claude.agents '[]'

    sf_call checkBackgroundAgentLoaded engineer abc123 1 0
    [ "$SF_CALL_STATUS" -eq 1 ]
    [[ "$agentLoadFailure" == *"never appeared in 'agents --all'"* ]]
}

@test "checkBackgroundAgentLoaded names the state when the session died before it settled" {
    sf_seed_stub claude.agents '[{"id":"abc123","state":"failed"}]'

    sf_call checkBackgroundAgentLoaded engineer abc123 3 0
    [ "$SF_CALL_STATUS" -eq 1 ]
    [[ "$agentLoadFailure" == *"died with state=failed before it settled"* ]]
}

@test "checkBackgroundAgentLoaded names the default template when a session ran but never carried the agent" {
    sf_seed_stub claude.agents '[{"id":"abc123","state":"working"}]'
    sf_seed_stub claude.logs 'starting @frontend in /tmp/sf-test/worktree'

    sf_call checkBackgroundAgentLoaded engineer abc123 1 0
    [ "$SF_CALL_STATUS" -eq 1 ]
    [[ "$agentLoadFailure" == *"ran as state=working for 1s but never named @engineer in its header"* ]]
}

@test "spawnBackgroundAgent starts the launcher inside the worktree, in the background, naming the agent" {
    sf_call spawnBackgroundAgent engineer "$SF_SCRATCH/worktree" "do the work" "$SF_SCRATCH/spawn.log" "engineer:repo-task-a7f3c9-1.2"
    [ "$SF_CALL_STATUS" -eq 0 ]
    grep -q -- "--bg --agent engineer -n engineer:repo-task-a7f3c9-1.2" "$(sf_stubbed claude)"
    grep -q -- "--plugin-dir $SF_SCRATCH/plugin --settings $SF_SCRATCH/ceiling.json" "$(sf_stubbed claude)"
}

@test "runForegroundAgent execs the launcher naming the agent, with no background flag" {
    run runForegroundAgent engineer --print "hi"
    [ "$status" -eq 0 ]
    grep -q -- "--agent engineer --print hi" "$(sf_stubbed claude)"
    ! grep -q -- "--bg" "$(sf_stubbed claude)"
}