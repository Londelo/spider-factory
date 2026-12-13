#!/usr/bin/env bash
# wait-until-closed.sh — block until every ticket named on the command line reads closed.
#   The review agent files tickets for the defects it found and then has to sit on them: it is the only
#   ticket blocking its gate, so the gate cannot close while its own fixes are still in flight, and the
#   fixes land on the branch it is standing in. This is the sitting.
#   It runs in chunks and exits 2 while work is still open, because a harness kills a foreground command
#   at ten minutes and a claim lapses while its holder is quiet. The caller runs it again.
#   --hold <id> heartbeats the caller's own ticket every poll, which is the one thing it writes.
#   wait-until-closed.sh [--hold <id>] [--max-seconds <n>] <id> [<id> ...]
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../utils/console.sh"
nameTheSpeaker wait-until-closed

pollSeconds=15
maxSeconds=480
heldTicket=""

usage() {
    cat <<'USAGE'
wait-until-closed — block until every ticket named here reads closed

  wait-until-closed.sh [--hold <id>] [--max-seconds <n>] <id> [<id> ...]

Polls the status of each ticket and returns when every one of them is closed.

It runs in chunks and **exits 2 while work is still open** — run it again. A harness kills a
foreground command at ten minutes, and a beads claim lapses while its holder is quiet, so a
wait that never returns is a wait that loses the ticket it was holding. --max-seconds
defaults to 480, under both limits.

--hold <id> runs `bd heartbeat <id>` on every poll. That is the one thing this command
writes, and it is for the caller's own ticket: the reviewer waiting on its fixes is still
the claimant of the review, and a lapsed claim is a ticket somebody else can take.

A ticket that reads failed-agent ends the wait at once with exit 1, because a worker that
died leaves its ticket claimed and nothing will ever close it. So does a ticket that has
not moved for ten minutes — that is a lease nobody is holding.

You never type this. The review agent runs it over the tickets it filed.
USAGE
}

while (( $# > 0 )); do
    case "$1" in
        --hold)
            heldTicket="${2:-}"
            [[ -n "$heldTicket" ]] || { usage; exit 1; }
            shift 2
            ;;
        --max-seconds)
            maxSeconds="${2:-}"
            [[ "$maxSeconds" =~ ^[0-9]+$ ]] && (( maxSeconds > 0 )) || { usage; exit 1; }
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            usage
            exit 1
            ;;
        *)
            break
            ;;
    esac
done

(( $# > 0 )) || { usage; exit 1; }

requireBeadsProject

statusOf() {
    bd show --json "$1" 2>/dev/null \
        | jq -r 'if type=="array" then (.[-1].status // "missing") else "missing" end' 2>/dev/null
}

lastChangeOf() {
    bd show --json "$1" 2>/dev/null \
        | jq -r 'if type=="array" then (.[0].updated_at // empty) else empty end' 2>/dev/null
}

declare -A lastSeenStatus=()
declare -A lastSeenChange=()
declare -A stalledSince=()

startedAt=$SECONDS
say "waiting on $# ticket(s) to close — checking every ${pollSeconds}s, for up to ${maxSeconds}s."

while :; do
    [[ -n "$heldTicket" ]] && bd heartbeat "$heldTicket" >/dev/null 2>&1

    outstanding=()

    for ticketId in "$@"; do
        status="$(statusOf "$ticketId")"

        if [[ "$status" == "closed" ]]; then
            continue
        fi

        if [[ "$status" == "failed-agent" ]]; then
            tell "$ticketId reads failed-agent — a worker died on it and nothing will close it. Stop waiting and report it."
            exit 1
        fi

        if [[ "$status" == "missing" ]]; then
            tell "$ticketId is not in this database — check 'bd where', because you may be reading a neighbouring tower."
            exit 1
        fi

        change="$(lastChangeOf "$ticketId")"
        if [[ "$change" != "${lastSeenChange[$ticketId]-}" ]]; then
            lastSeenChange[$ticketId]="$change"
            stalledSince[$ticketId]=$SECONDS
        fi

        if (( SECONDS - ${stalledSince[$ticketId]-$SECONDS} > 600 )); then
            tell "$ticketId has not moved in ten minutes and still reads '$status' — nobody is holding it. Stop waiting and report it."
            exit 1
        fi

        if [[ "$status" != "${lastSeenStatus[$ticketId]-}" ]]; then
            lastSeenStatus[$ticketId]="$status"
            tell "$ticketId reads '$status'."
        fi

        outstanding+=("$ticketId")
    done

    (( ${#outstanding[@]} == 0 )) && break

    if (( SECONDS - startedAt >= maxSeconds )); then
        plain "still open after ${maxSeconds}s: ${outstanding[*]} — run this again."
        exit 2
    fi

    plain "${#outstanding[@]} still open: ${outstanding[*]}"
    sleep "$pollSeconds"
done

say "every ticket closed."