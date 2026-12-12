---
name: bead-read
description: >
  The `bd` read commands and nothing else — how to find the gates, count the epics and features, take one
  tier, read one ticket, and traverse the tower. Commands only: no architecture, no reasoning.
  Trigger: "read the ticket", "what is my tier", "how many features", "find the gate above me",
  "what's in this tower", "bd show", "bd list", "bd dep list", "bd graph".
---

# Reading a bead

`bd` reads one local database per repository. **This skill is the read commands.** What an id means, what a
tier is and how the edges are supposed to run all live in `bead-tower`.

## Ground yourself first

```bash
bd where      # which database am I actually reading?
```

It resolves by walking **up** from `$PWD`, so one stray `cd` has you reading a neighbouring tower. Run it
before anything else.

## The whole database, in one listing

Every read below is a filter over this one command. It is the fast path — one query, every row, gates
included:

```bash
bd list --include-gates --limit 0 --json
```

`--include-gates` is not optional: **gate issues are normally hidden**, so a bare `bd list` returns `[]`
while a whole tower stands there.

Count the tower out of it:

```bash
bd list --include-gates --limit 0 --json | jq -r '
  "epics:    \([.[] | select(.id|test("-epic-[0-9a-f]+-0$"))] | length)",
  "features: \([.[] | select(.id|test("-feature-[0-9a-f]+-[0-9]+$"))] | length)",
  "tasks:    \([.[] | select(.issue_type=="task")] | length)"'
```

Every gate, with its status:

```bash
bd list --include-gates --type gate --limit 0 --json | jq -r '.[] | "\(.id)  \(.status)"'
```

## One tier

Every ticket whose id names a gate — the prefix, in one filter over the same listing:

```bash
bd list --include-gates --limit 0 --json \
  | jq -r --arg p "kachalka-task-fe4d4e09e2a2-4." \
      '.[] | select(.id | startswith($p)) | "\(.id)  \(.status)  \(.title)"'
```

## The gate above a ticket

No query finds it — you derive the id from the ticket's own, then read it:

```bash
# swap the kind word to `feature`, cut the hierarchy at the last dot
bd show --json <gate> --long
```

`bead-tower` §The id owns what each piece means and why the epic gate is derived the same way.

## One ticket, in full

```bash
bd show --json <id> --long
```

`.description` is the brief. `.dependencies` is the array of tickets that **block** it, each a full record
with `.id`, `.dependency_type` and `.status`.

## Edges

```bash
bd dep list <id> -t blocks --json                 # what blocks it
bd dep list <id> --direction up -t blocks --json  # what it blocks
```

An upward read that comes back `[]` on a real ticket means the edge was never written.

## The frontier

```bash
bd ready                    # what is claimable right now
bd ready --explain          # WHY a ticket is or is not on it
bd list --status in_progress --limit 50 --json    # who holds a lease
```

## Labels

**No listing ever carries labels.** One ticket at a time:

```bash
bd show --json <id> | jq '.[-1].labels'
```

## Traversing

```bash
bd graph <id> --compact     # the connected component, layered by blocking order
bd graph --all --open       # the whole open tower
```

**`bd graph` is not tower-scoped.** It walks the connected component, so in a database holding more than one
tower it returns every uuid that touches — 169 issues across two uuids on one real database, where the tier
you asked about was five. Use it to see how towers connect; use the id listing to answer "what is in this
tower".

## The traps, all silent

- **Empty fields are omitted.** A missing `.acceptance_criteria` means the field came back empty, not that
  the ticket has none — re-read with `--long` before concluding the brief is silent.
- **The key names are `issue_type`, `owner`, `acceptance_criteria`, `dependency_type`.** `.type`,
  `.assignee`, `.acceptance` and `.depends_on_id` return `null` **without erroring**, and `labels` can be
  JSON `null` — always `.labels // []`.
- **`bd show --json <id>` is a one-element array**, so index `.[0]` or `.[-1]`. `bd dep list --json` is a
  flat array of full records. `bd show --refs` is an object keyed by the id.
- **`bd` walks up from `$PWD`.** `bd where` settles it.

Always `--json` for anything you parse, and never send `bd` output to `/dev/null`.