---
name: bead-create
description: >
  Writing to beads — `bd create` and its parameters, the `blocks` edge that orders a tower, and the label
  that holds a ticket back.
---

# Creating a bead

One local database per repository, driven by `bd`. Every unit of work is a row: an id, a title, a
description, acceptance criteria, a priority, a type, labels, a status and an owner. The database is the
plan — nothing reads a document or a chat summary, so whatever you knew and did not write into the row is
gone.

## The command

```bash
bd create "<title>" \
  --id "$ID" \
  -d "<the complete brief>" \
  --acceptance "<the observable evidence that it is done>" \
  -t task -p 2 -l backend-logic \
  --silent
```

`--silent` prints only the new id. Capture it — human-readable output is not a contract.

## The parameters

### The body

| Flag | Sets | Lands in | Note |
|---|---|---|---|
| `"title"` (positional) | the title | `title` | **one positional only** — a second errors `accepts at most 1 arg(s), received 2` |
| `--title` | the title | `title` | the flag form, for a title that could read as a flag |
| `-d`, `--description` | the brief | `description` | the complete brief. Self-contained: executable with nothing else open |
| `--body-file <f>`, `--stdin` | the brief from a file/stdin | `description` | use for a long brief — shell quoting mangles a multi-line `-d` |
| `--acceptance` | done criteria | `acceptance_criteria` | observable evidence, written for a human to verify |
| `--design` | design notes | `design` | your reasoning; never the worker's instructions |
| `--notes` | notes | `notes` | prose only — worth keeping, not part of the brief |
| `--context` | extra context | **appended to `description`** as a `## Context` section | verified: it is not its own field, so it reads back inside the brief |
| `--metadata '<json>'` | a JSON object of your own keys | `metadata` | which keys belong where is `bead-tower`'s to say |

### The kind

| Flag | Sets | Lands in | Note |
|---|---|---|---|
| `-t`, `--type` | issue type (default `task`) | `issue_type` | `gate` is a **native** beads type — no registration. `bd list --help` names it; `bd create --help`'s own list omits it and is incomplete |
| `-p`, `--priority` | `0`–`4` (`P0`–`P4`, 0 highest), default **2** | `priority` | P4 when nothing is set |
| `-l`, `--labels` | labels, comma-separated | `labels` | which label belongs where is `bead-tower`'s to say |
| `--no-inherit-labels` | stop a parent's labels copying down | — | does nothing in a tower you built right: inheritance came from `--parent`, and you never pass one |
| `-s`, `--status` | initial status | `status` | leave it alone — `open` is what a ticket waiting to be claimed looks like |

### The id

`--id <id>` sets an explicit id instead of an assigned one. **Never type one by hand** — `bead-tower` §The id
owns where an id comes from. It must match the database prefix or it errors; `--force` overrides.

## Accepted, and quietly ignored

Verified against the binary: `-e`/`--estimate`, `--due`, `--skills` and `-a`/`--assignee` are all
**accepted at create and never come back** — `bd show --json` has no key for them. Never put a fact in a
flag that does not survive the write: put it in `-d`.

These belong to other subsystems, not to planning: `--graph`, `--waits-for`, `--waits-for-gate`,
`--mol-type`, `--wisp-type`, `--event-*`, `--ephemeral`, `--storage-class`, `--no-history`, `--repo`,
`--spec-id`, `--parent`. (`--metadata` is not on that list — it round-trips and reaches the dispatcher.
`--external-ref` round-trips too, but it is **absent** from the claim payload, so nothing the loop needs
may live there.)

Bulk and scripting: `-f <file.md>` creates many issues from one markdown file, one `## Heading` + body per
issue; `--dry-run` shows what would be created and writes nothing; `--json` gives machine-readable output;
`--validate` refuses when the description lacks the sections its type requires (`-t task` demands
`## Acceptance Criteria` **in the description**).

## The edge that orders a tower

`blocks` is the only edge a tower is built from — `bead-tower` owns which edges exist, this owns the command.
**The first argument is the blocked ticket and the second is the blocker.**

```bash
bd dep add <blocked> <blocker>          # <blocker> must close before <blocked> may run
```

The whole graph in one call, for wiring a tower that already exists — newline-delimited JSON on stdin, one
`{"from","to"}` object per edge, same argument order:

```bash
printf '%s\n' \
  '{"from":"shop-task-a1b2c3-1.2","to":"shop-task-a1b2c3-1.1"}' \
  '{"from":"shop-feature-a1b2c3-1","to":"shop-task-a1b2c3-1.5"}' \
  | bd dep add --file -
```

It reports `✓ Added N dependencies` and **proves nothing** — `bead-read` §Edges owns reading one back, in
both directions, because a reversed edge reads as an edge that exists.

Writing an edge that closes a loop is refused outright: `Error: adding dependency would create a cycle`.
That is the graph telling you the same pair is already wired the other way.

### Taking an edge back out

A ticket has **exactly one** predecessor, so inserting one into the middle of a line means moving the edge
that was there:

```bash
bd dep remove <blocked> <blocker>        # same argument order as bd dep add
```

Read it back afterwards the way `bead-read` §Edges says — a removal that silently did nothing leaves the
ticket with two predecessors, and the loop will work both.

## The label that holds a ticket back

`unwired` keeps a ticket off the frontier while the tower is still being built — `bead-tower` §The labels
owns what the loop does with it. It goes on at create with every other label, comma-separated:

```bash
bd create "<title>" --id "$ID" -t task -l backend-logic,unwired --silent
```

It comes off one ticket at a time, and **`bd update` takes no `--silent`**:

```bash
bd update <id> --remove-label unwired
```

`--add-label` and `--set-labels` sit beside it. `--set-labels` replaces every label on the row, so on a
ticket carrying a dispatching label it is a way to delete the worker — reach for `--remove-label` instead.
