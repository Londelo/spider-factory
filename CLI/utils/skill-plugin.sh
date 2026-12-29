#!/usr/bin/env bash
# skill-plugin.sh — builds the plugin directory one spawn carries, so an agent reaches exactly the skills its
#   own frontmatter names and no others.
#   It exists because --add-dir does not deliver skills: the session loads .claude/skills from its own cwd
#   alone, and a worker's cwd is a worktree of the target repo, so the factory's skills never arrive. A
#   plugin directory does arrive wherever the session stands, and a symlink in it is enough — the loader
#   follows the link to the real skill, so .claude/skills stays the only copy.
#   The frontmatter is the whole of the ceiling. A skill it does not name is never linked, so it is not
#   merely hidden from the agent, it is absent — there is no blocklist here to fall out of step with it.
#   Rebuilt on every spawn: eight symlinks cost nothing, and an edit to the frontmatter cannot leave a
#   stale directory behind for the next worker to inherit.

pluginRoot="${SF_PLUGIN_ROOT:-$HOME/.spider-factory/plugins}"
pluginName="spider-factory"

agentSkillNames() {
    awk 'NR == 1 { next }
         /^---$/ { exit }
         /^skills:/ { inSkills = 1; next }
         inSkills && /^  - / { sub(/^  - /, ""); print; next }
         inSkills { exit }' "$(agentDefinitionPath "$1")"
}

reportSkillMissing() {
    die "the '$1' agent names a skill '$2' that has no directory at $spiderFactoryRoot/.claude/skills/$2 — every name in an agent's skills: frontmatter must be a real skill, or the agent is told it has something it cannot reach"
}

buildAgentPlugin() {
    local agentName="$1" pluginDir="$pluginRoot/$1" skillName skillDir
    rm -rf "$pluginDir"
    mkdir -p "$pluginDir/.claude-plugin" "$pluginDir/skills"
    printf '{\n  "name": "%s",\n  "version": "1.0.0",\n  "description": "Spider Factory skills, limited to the ones this agent names."\n}\n' \
        "$pluginName" >"$pluginDir/.claude-plugin/plugin.json"
    while IFS= read -r skillName; do
        [[ -n "$skillName" ]] || continue
        skillDir="$spiderFactoryRoot/.claude/skills/$skillName"
        [[ -d "$skillDir" ]] || reportSkillMissing "$agentName" "$skillName"
        ln -s "$skillDir" "$pluginDir/skills/$skillName"
    done < <(agentSkillNames "$agentName")
    printf '%s' "$pluginDir"
}