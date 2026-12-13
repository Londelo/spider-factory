#!/usr/bin/env bash
# index.sh — print the whole database as one tree: every ticket of every status, each task inside its feature
#   and each feature inside its epic, top to bottom in the order the dispatcher works them.
#   The order comes off the blocks graph, which 'bd export' already carries on every row as 'dependencies';
#   creation order breaks a tie. Nothing else is read — a second beads call per id costs a minute and a half
#   to return what the export already gave for free.
#   Indentation is that same order read as depth: a gate or an epic ticket hangs one step under the last
#   thing it waits on, so the deeper the row the later it gets done. A feature's own tickets hang at one
#   depth under their gate and are ordered by their number alone.
#   A tower whose every ticket is closed is a finished epic: it is counted, not drawn, until '--all'.
#   index.sh   (or: sf tower [--all])
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../../utils/console.sh"
nameTheSpeaker tower

showDone=false

usage() {
    cat <<'USAGE'
tower — the whole database as one tree, in the order the loop works it

  tower.sh [--all]

Every ticket of every status, each task inside its feature and each feature inside its
epic, top to bottom in the order the dispatcher takes them, read off the blocks graph:
every ticket after the one it waits on, and a gate last, after the review that is the only
thing blocking it.

A tower whose every ticket is closed is a finished epic. By default it is counted on the
header line and not drawn; '--all' draws it alongside the live ones.

  number   the order this ticket closed within its own epic. Tickets still waiting are
           numbered after the closed ones, in the order they are expected to run — so a
           number out of step with the page is the order having gone wrong.
  depth    how far in a feature gate, an epic ticket, or the epic's own review sits: one
           step deeper than the last thing it waits on. The deeper the row, the later it
           gets done — a feature that waits on another hangs under it, and the epic's
           tickets hang under the last feature of all. Two features that wait on neither
           other sit side by side at the same depth: neither is later. A feature's own
           tickets are never stepped by depth, only by their number.
  glyph    ✓ closed   ▶ in progress   ◆ ready   · open   ~ deferred   ! failed   ✗ cancelled
  date     the day the ticket closed

An id that does not read <repo>-<kind>-<uuid>-<hierarchy> belongs to no tower and is
listed last, under 'unfiled'.

Reads only: 'bd ready' and 'bd export'. Nothing is claimed or closed. The blocks graph
comes out of the export itself — every row carries its own 'dependencies'. If a row
claims edges and carries none, the picture refuses to draw rather than print creation
order and call it the plan.
USAGE
}

readyTicketIds() {
    bd ready --json --exclude-label unwired | jq -c '[ .[].id ]'
}

edgesAreReadable() {
    jq -se 'all(.[]; ((.dependency_count // 0) == 0) or has("dependencies"))' >/dev/null
}

drawTheTower() {
    local ready exported
    ready="$(readyTicketIds)"
    exported="$(bd export --json)"
    edgesAreReadable <<< "$exported" \
        || die "the blocks edges would not read out of bd export — the picture would draw in creation order and look right"
    jq -s -r --argjson ready "$ready" --argjson showDone "$showDone" -f "$here/tower.jq" <<< "$exported"
}

runRequestedView() {
    local arg
    for arg in "$@"; do
        case "$arg" in
            -h|--help|help)
                usage
                exit 0
                ;;
            --all)
                showDone=true
                ;;
            *)
                die "unknown option: $arg — 'sf tower --help' says what it takes"
                ;;
        esac
    done
    requireBeadsProject
    drawTheTower
}

runRequestedView "$@"
