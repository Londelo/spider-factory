#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export PATH="$(sf_stub_bin):$PATH"
    export spiderFactoryRoot="$SF_SCRATCH/factory"
    export SF_PLUGIN_ROOT="$SF_SCRATCH/plugins"
    mkdir -p "$spiderFactoryRoot/.claude/skills/bead-read" "$spiderFactoryRoot/.claude/skills/bead-comment" "$spiderFactoryRoot/.claude/skills/standards-coding"
    sf_load utils/console.sh
    sf_load utils/skill-ceiling.sh
    sf_load utils/skill-plugin.sh
    agentDefinitionPath() { printf '%s' "$SF_SCRATCH/agents/$1.md"; }
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

writeAgent() {
    mkdir -p "$SF_SCRATCH/agents"
    cat >"$SF_SCRATCH/agents/$1.md" <<AGENT
---
name: $1
description: a fixture
skills:
  - $2
  - $3
tools: Bash
---
AGENT
}

@test "buildAgentPlugin links only the skills the agent names and says where the directory is" {
    writeAgent engineer bead-read bead-comment

    run buildAgentPlugin engineer
    [ "$status" -eq 0 ]
    [ "$output" = "$SF_SCRATCH/plugins/engineer" ]
    [ -L "$output/skills/bead-read" ]
    [ "$(readlink "$output/skills/bead-read")" = "$spiderFactoryRoot/.claude/skills/bead-read" ]
    [ -L "$output/skills/bead-comment" ]
    [ "$(jq -r .name "$output/.claude-plugin/plugin.json")" = "spider-factory" ]
}

@test "buildAgentPlugin rebuilds the directory, so a skill dropped from the frontmatter leaves no stale link" {
    writeAgent engineer bead-read bead-comment
    buildAgentPlugin engineer >/dev/null

    writeAgent engineer bead-read standards-coding
    run buildAgentPlugin engineer
    [ "$status" -eq 0 ]
    [ -L "$output/skills/bead-read" ]
    [ ! -e "$output/skills/bead-comment" ]
}

@test "buildAgentPlugin dies on a skill name that has no directory to link" {
    writeAgent engineer bead-read no-such-skill

    run buildAgentPlugin engineer
    [ "$status" -eq 1 ]
    [ "$output" = "the 'engineer' agent names a skill 'no-such-skill' that has no directory at $spiderFactoryRoot/.claude/skills/no-such-skill — every name in an agent's skills: frontmatter must be a real skill, or the agent is told it has something it cannot reach" ]
}