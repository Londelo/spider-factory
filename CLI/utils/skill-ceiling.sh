#!/usr/bin/env bash
# skill-ceiling.sh — what an agent is allowed to reach, and the block that closes the half no flag governs.
#   An agent's skills: frontmatter is the declaration: the union of every skill any project may let it use.
#   skill-plugin.sh delivers the factory's side of it by absence — a skill it does not name is never linked,
#   so it is not hidden from the agent, it is not there. This file closes the other side.
#   Skills also arrive from the user directory, and no spawn flag reaches it, so buildAgentSkillCeiling turns
#   it off instead: every skill under $CLAUDE_CONFIG_DIR/skills the frontmatter does not name goes out as
#   "off" through --settings. --settings sits above the user's own settings.json and takes skillOverrides
#   whole rather than merging it, so the block already there is read back and unioned in — without that the
#   ceiling would silently un-off whatever the operator had switched off by hand.
#   Marketplace plugins stay reachable either way: the docs are explicit that skillOverrides does not reach
#   them. The narrowing is therefore a maintained list on that side, not a guarantee.

userConfigDir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"

agentSkillNames() {
    awk 'NR == 1 { next }
         /^---$/ { exit }
         /^skills:/ { inSkills = 1; next }
         inSkills && /^  - / { sub(/^  - /, ""); print; next }
         inSkills { exit }' "$(agentDefinitionPath "$1")"
}

userSkillNames() {
    local dir entry
    dir="$userConfigDir/skills"
    [[ -d "$dir" ]] || return 0
    for entry in "$dir"/*/; do
        [[ -d "$entry" ]] || continue
        basename "$entry"
    done
}

buildAgentSkillCeiling() {
    local agentName="$1" allowed userSkills existing settingsFile
    allowed="$(agentSkillNames "$agentName" | jq -Rnc '[inputs | select(. != "")]')"
    userSkills="$(userSkillNames | jq -Rnc '[inputs | select(. != "")]')"
    settingsFile="$userConfigDir/settings.json"
    existing="$(jq -c '.skillOverrides // {}' "$settingsFile" 2>/dev/null)"
    [[ -n "$existing" ]] || existing='{}'
    jq -nc --argjson allowed "$allowed" --argjson user "$userSkills" --argjson existing "$existing" \
        '($user | map(. as $s | select($allowed | index($s) | not)) | map({key: ., value: "off"}) | from_entries) as $generated |
         ($existing * $generated) | {skillOverrides: .}'
}