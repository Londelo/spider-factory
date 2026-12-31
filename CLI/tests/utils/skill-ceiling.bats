#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export PATH="$(sf_stub_bin):$PATH"
    export CLAUDE_CONFIG_DIR="$SF_SCRATCH/config"
    mkdir -p "$CLAUDE_CONFIG_DIR"
    sf_load utils/console.sh
    sf_load utils/skill-ceiling.sh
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

@test "agentSkillNames reads the skills: list out of an agent's frontmatter and stops at the body" {
    writeAgent engineer bead-read bead-comment

    run agentSkillNames engineer
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf 'bead-read\nbead-comment')" ]
}

@test "buildAgentSkillCeiling turns off every user skill the frontmatter does not name" {
    writeAgent engineer bead-read bead-comment
    mkdir -p "$CLAUDE_CONFIG_DIR/skills/bead-read" "$CLAUDE_CONFIG_DIR/skills/other-skill"

    run buildAgentSkillCeiling engineer
    [ "$status" -eq 0 ]
    [ "$(jq -c . <<<"$output")" = '{"skillOverrides":{"other-skill":"off"}}' ]
}

@test "buildAgentSkillCeiling keeps the overrides the operator already switched off by hand" {
    writeAgent engineer bead-read bead-comment
    mkdir -p "$CLAUDE_CONFIG_DIR/skills/bead-read" "$CLAUDE_CONFIG_DIR/skills/other-skill" "$CLAUDE_CONFIG_DIR/skills/last-skill"
    printf '{"skillOverrides":{"last-skill":"off"}}' >"$CLAUDE_CONFIG_DIR/settings.json"

    run buildAgentSkillCeiling engineer
    [ "$status" -eq 0 ]
    [ "$(jq -cS . <<<"$output")" = '{"skillOverrides":{"last-skill":"off","other-skill":"off"}}' ]
}