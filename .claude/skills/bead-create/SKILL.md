---
name: bead-create
description: >
  The `bd create` command and nothing else: every parameter it takes, the flags the binary silently
  ignores, and how to read a row back to prove the write landed. Commands and short instructions only —
  no architecture, no reasoning, no tower. Use it whenever a row is being created.
  Trigger: "create a ticket", "make a ticket", "bd create", "add a task", "mint an id".
---

# Creating a bead

## What beads is

One local database per repository, driven by the `bd` command-line tool. Every unit of work is a real row:
an id, a title, a description, acceptance criteria, a priority, a type, labels, a status and an owner.
Status runs `open` → `in_progress` → `closed`, with `blocked` and `deferred` off the frontier.

The database is the plan. Nothing reads a document, a stdout or a chat summary at runtime, so whatever you
knew and did not write into the row is gone.

**This skill is the command. It is not the tower.** What a tower is made of, what the ids mean, which labels
dispatch which agent, and how the edges are wired all live in `bead-tower` — read that first if you are
building anything structural.

## The command

```bash
bd create "Create formatCurrency function" \
  --id "$TASK" \
  -d "<the complete brief — everything the worker needs, inside the row itself>" \
  --acceptance "<the observable evidence that it is done>" \
  -t task -p 2 -l backend-logic \
  --silent
```

`--silent` prints only the new id. Capture it: it is the argument to every `bd dep add` you run next, and
human-readable output is not a contract.

## Parameters

### The body — what the worker actually reads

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
| `--metadata '<json>'` | a JSON object of your own keys | `metadata` | which keys belong on which row is `bead-tower`'s to say |

### The kind — what the row is

| Flag | Sets | Lands in | Note |
|---|---|---|---|
| `-t`, `--type` | issue type (default `task`) | `issue_type` | `gate` is a **custom** type — see §Gates below |
| `-p`, `--priority` | `0`–`4` (`P0`–`P4`, 0 highest), default **2** | `priority` | P4 when nothing is set |
| `-l`, `--labels` | labels, comma-separated | `labels` | which label belongs on which row is `bead-tower`'s to say |
| `--no-inherit-labels` | stop a parent's labels copying down | — | does nothing in a tower you built right: inheritance came from `--parent`, and you never pass one |
| `-s`, `--status` | initial status | `status` | leave it alone — `open` is what a ticket waiting to be claimed looks like |

### Edges

A ticket's position is its edges, written the moment the row exists:

```bash
bd dep add "$ticket" "$previous" --type blocks
```

**The second id is always the one that comes first** — the one that must be finished before the first may
start. Read an edge aloud as "`<first id>` waits on `<second id>`" before you run it.

At create time `--deps <type:id>` writes the same edge: bare `id`, `depends-on:` and `blocked-by:` make
**this** issue wait on it; `blocks:` reverses it (that issue waits on this one).

`--deps` types the binary accepts, verbatim from its own error: `approved-by`, `assigned-to`, `attests`,
`authored-by`, `blocked-by`, `blocks`, `caused-by`, `conditional-blocks`, `delegated-from`, `depends-on`,
`discovered-from`, `duplicates`, `parent-child`, `related`, `relates-to`, `replies-to`, `supersedes`,
`tracks`, `until`, `waits-for`, `validates`. **`blocks` is the only one a tower uses** — `bead-tower` owns
why, and it forbids `parent-child` by name.

### Bulk and scripting

| Flag | What it does | Note |
|---|---|---|
| `-f`, `--file <file.md>` | creates many issues from one markdown file | one `## Heading` + body per issue; prints every id |
| `--dry-run` | shows what would be created, writes nothing | the cheap way to check your flags before you commit a row |
| `--json` | machine-readable output | pair with `jq` |
| `--id <id>` | explicit id instead of an assigned one | **never typed by hand** — `bead-tower` owns where an id comes from. Must match the database prefix or it errors; `--force` overrides |
| `--validate` | refuses when the description lacks the sections its type requires | `-t task` demands `## Acceptance Criteria` **in the description** |
| `--force` | create despite a prefix mismatch | almost never what you meant |

## Gates are a custom type

An epic or a feature is `-t gate`, registered once per database with `bd config set types.custom "gate"`
and checkable with `bd types`.

- `bd create -t gate` **does not refuse** an unregistered type — it accepts it and hides it, so a broken
  gate and a working gate look identical. Register it first, check `bd types`, then create.
- Gates are invisible to the default queries. `bd list` reported *no issues* while two gates existed.
  Surveying them takes `bd list -t gate --json`, and any listing that must show one alongside ordinary
  tasks takes `--include-gates`. A bare `bd list` will convince you your epic vanished.

Never put a gate on a built-in type (`epic`, `feature`, `story`, `bug`): built-ins show up in `bd ready`
as claimable work.

## Accepted, and quietly ignored

Verified against the binary: `-e`/`--estimate`, `--due`, `--skills` and `-a`/`--assignee` are all
**accepted at create and never come back** — `bd show --json` has no key for them and `bd list --json`
carries no `labels` either. Never put a fact in a flag that does not survive the write: put it in `-d`.

And these belong to other subsystems, not to planning: `--graph`, `--waits-for`, `--waits-for-gate`,
`--mol-type`, `--wisp-type`, `--event-*`, `--ephemeral`, `--storage-class`, `--no-history`, `--repo`,
`--spec-id`. (`--metadata` is not on that list — it round-trips and reaches the dispatcher.
`--external-ref` round-trips too, for when a bead mirrors something outside, but it is **absent** from the
claim payload, so nothing the loop needs may live there.)

## Proving the write

The failure mode of `bd create` is not an error, it is a row that looks fine. Read it back the moment you
create it:

```bash
bd show --json "$TASK" | jq '.[-1] | {issue_type, labels: (.labels // []), acceptance_criteria, metadata}'
bd show --json "$TASK" | jq '.[-1].dependencies'    # the edges you wrote, with dependency_type
```

Three things that bite: `bd show --json` returns a **JSON array**, so a bare `.labels` fails — index
`.[-1]` (or `.[0]`); `labels` can be JSON `null` rather than `[]`, so default it; and a wrong key returns
`null` **without erroring**, which is how a broken write survives a whole session.

**One edge per pair, and a second add is swallowed without a word.** Verified: beads keeps a single edge
between any two issues whatever its type, so an edge of another type already on the pair eats your `blocks`
add and reports success. Read `.dependencies` back after wiring, not just before.

## Not this command

`bd create` makes rows. It does not order them beyond the edges you pass at create (real ordering is
`bd dep add <blocked> <blocker> --type blocks`), and it does not claim, unclaim, close or heartbeat —
`bd ready --claim` and `bd unclaim` belong to `CLI/src/beads-loop/claim.sh` and the operator alone.

A creator's job is finished when the rows exist, carry their keys, and read back right.