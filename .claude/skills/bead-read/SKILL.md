---
name: bead-read
description: >
  The `bd` read commands and nothing else: how to ground yourself on the right database, the three reads
  every ticket gets, and the JSON shapes and key names that return `null` without erroring. Commands and
  short instructions only — no architecture, no reasoning, no tower.
  Trigger: "read the ticket", "read the bead", "what does my ticket say", "read the epic", "what is my
  tier", "find the gate above me", "bd show", "bd list", "bd dep list", "bd graph".
---

# Reading a bead

## What beads is

One local database per repository, driven by the `bd` command-line tool. Every unit of work is a real row:
an id, a title, a description, design notes, acceptance criteria, a priority, a type (`issue_type`), labels,
a status and an owner.

**This skill is the read commands. It is not the tower.** What an id means, what a tier is, which edges are
supposed to exist and what the loop does with them all live in `bead-tower` — read that if you are judging
or building the shape rather than reading a ticket.

## Ground yourself first

```bash
bd where      # which database am I actually reading?
bd status     # totals: open / in-progress / blocked / ready
```

`bd where` resolves by walking **up** from `$PWD` and ignores `BEADS_DIR`, so one stray `cd` into a worktree
has you reading somebody else's tower. It costs nothing; run it before anything else.

## The three reads

**1. The ticket you were given**, in full:

```bash
bd show --json <id> --long
```

`.description` is the brief. `.dependencies` is an array of the tickets that **block it**, each a full
record with `.id`, `.dependency_type` and `.status`.

**2. The gate above it.** No query finds it — you derive the id from your own, then read it:

```bash
# swap the kind word to `feature`, cut the hierarchy at the last dot
bd show --json <gate> --long
bd dep list <id> --direction up -t blocks --json    # cross-check the edge is really there
```

**3. The tier the gate stands for** — every ticket whose id names it, one whole-database listing matched on
the id prefix:

```bash
bd list --include-gates --limit 0 --json \
  | jq -r --arg p "<repo>-task-<uuid>-<gate number>." \
      '.[] | select(.id | startswith($p)) | "\(.id)  \(.status)  \(.title)"'
```

Read their titles, labels and statuses. `bead-tower` owns what counts as a tier and why the prefix and not
the graph.

## The read surface

```bash
bd show --json <id> --long                 # THE BRIEF: description, design, acceptance, labels, type,
                                           #   metadata, and .dependencies
bd dep list <id> -t blocks --json          # what blocks it — full records, `.status` included
bd dep list <id> --direction up -t blocks --json   # what it blocks
bd list -t gate --json                     # every gate (epics and features)
bd list --include-gates --json             # ordinary issues AND gates, in one listing
bd list --include-gates --type gate --limit 0 --json   # every checkpoint, with its branch
bd list --include-gates --ready --type gate --limit 0 --json
bd list --status in_progress --limit 50 --json  # who holds a lease right now
bd show --json <id> | jq '.[-1].labels'    # a ticket's labels — no listing ever carries them
bd graph <id> --compact                    # the connected component, layered
bd graph --all --open                      # the whole open tower, one line per ticket
bd show --refs --json <id>                 # who references this ticket (reverse lookup)
bd ready --explain                         # WHY a ticket is or is not on the frontier
```

Always `--json` for anything you parse, and never send `bd` output to `/dev/null`: a read you cannot look at
is a read that never happened. Filter edges by `-t blocks` rather than reading every type and throwing most
of one away.

## Seven traps, all silent

1. **Gates vanish from default queries.** `bd list` returns `[]` while a whole tower stands there. Take
   `-t gate` or `--include-gates`.
2. **There is no `parent` and no `children` worth reading.** `bd list --parent` and `bd show --children`
   come back empty on a correct tower.
3. **An edge you did not write is invisible forever.** `bd dep list <id> --direction up -t blocks --json`
   returning `[]` on a real ticket is a broken plan, not a free ticket.
4. **Empty fields are omitted from the JSON.** A missing `.acceptance_criteria` means the field came back
   empty, not that the ticket has none — re-read with `--long` before concluding the brief is silent.
5. **The key names are `issue_type`, `owner`, `acceptance_criteria`, `dependency_type`.** `.type`,
   `.assignee`, `.acceptance` and `.depends_on_id` return `null` **without erroring**, and `labels` can be
   JSON `null` — always `.labels // []`. **`bd list --json` has no `labels` key at all**, so the label comes
   from `bd show`, one ticket at a time.
6. **The JSON shapes differ.** `bd show --json <id>` is a one-element **array** (`.[0].title`) and its
   `.dependencies` is an array of **full issue records**. `bd dep list --json` is likewise a flat array.
   `bd show --refs` is an **object keyed by the id**. Index one with the other and `jq` hands you `null`.
7. **`bd` walks up from `$PWD`.** In a worktree you may be reading the parent project's tower, or a
   neighbouring one. `bd where` settles it.

## Reading discipline

- **Read first, then act** — and re-read after anything changes. A ticket quoted from memory is a ticket
  that changed while you were working.
- **The database beats the assumption.** If a read contradicts what you were told, trust the read and
  report the contradiction; do not quietly reconcile it.
- **A missing fact belongs on the ticket, never in a guess.**
- **Reads are read-only.** Nothing here takes a lease, claims a ticket or changes a byte of state.
  `bd ready --claim` and `bd unclaim` belong to `CLI/src/beads-loop/claim.sh` and the operator alone —
  your ticket arrived already claimed.
- An unfamiliar flag is settled by `bd <command> --help`, never by a remembered one.