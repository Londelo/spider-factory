---
name: bead-tower
description: >
  How a beads tower is built and how the loop walks it — the id grammar, the two node types, the
  blocks-only rule, what an epic and a feature are made of, the start gate and the gate at both
  altitudes, what the loop does with each label, and a worked tower with every kind of edge.
---

# The tower

## The three facts

A tower is three facts and nothing else:

| Fact | Where it lives |
|---|---|
| **where a ticket sits** | its **id** |
| **what a ticket is** | `issue_type` — `gate` or `task`, and nothing else |
| **what order things run in** | `blocks` edges |

Membership is never an edge. Order is never an id. Keep those apart and the tower is simple; mix them and
you get a ticket that runs whenever it likes, on a branch somebody else is already on.

## The id

`<repo>-<kind>-<uuid>-<hierarchy>` — as in `foobar-task-a7f3c9-1.3`.

| Piece | Rule |
|---|---|
| `<repo>` | this database's own issue prefix. beads refuses any id that does not begin with it |
| `<kind>` | `epic` or `feature`, **and only on a gate**. Every other row reads `task` |
| `<uuid>` | lowercase hex, **one per tower** — minted with the epic gate and copied down from it ever after |
| `<hierarchy>` | `0` the epic gate, `1 2 3` its features, `<gate number>.<m>` a ticket below that gate |

Two generators print these and nothing else does: `CLI/src/create-beads/create-gate.sh` and
`create-task.sh`, which live in the factory checkout. **Never type an id and never copy one from a sibling.**

`<m>` carries no meaning. There is no reserved slot, no `.1` that means suite, no role in the digits —
`create-task.sh` refuses a third argument outright. Which ticket runs when is the graph's to say, and a
number is never compared or reasoned about.

Three things the id resolves. The loop reads all three and none of them is stored anywhere:

- **Your feature gate** — swap the kind word to `feature`, cut the hierarchy at the last dot.
- **Your epic gate** — swap the kind word to `epic`, set the hierarchy to `0`.
- **Everything under your gate** — every ticket whose id names it. The prefix, never the graph: a ticket the
  planner forgot to wire still belongs to its gate and still gets counted by the lead.

An id that reaches no gate is refused, logged `reason=no-epic-gate`, and left claimed on purpose — the lease
parks it off the frontier instead of the loop spinning on it.

## The two node types

`gate` and `task`. That is the whole set.

A **gate** is a checkpoint, not work. It carries no *dispatching* label, holds one metadata key, and never
appears in `bd ready` — the loop claims one by status, guarded by `--if-status open`, and spawns `lead` for
it when that gate's flag is on. `gate` is a native beads type and a gate is never claimable, which is the
whole reason a checkpoint cannot be grabbed by a worker.

A **task** is work. It carries exactly one dispatching label and no metadata at all.

Neither type carries a dispatching label it did not earn, and both may carry `unwired` — §The labels owns
that one, and it is the only label a gate ever wears.

There is no parenthood. No `parent` field, no `--parent`, no `parent-child` edge, anywhere. Beads refuses a
`blocks` edge from an ancestor to its own descendant, so parenthood is precisely what made a gate
unenforceable.

## The labels

A label is not only a name for a worker — it is **an instruction to the loop about what to do with a ticket
it claims**. Most of them spawn an agent; one of them does the opposite. The `AGENT` map in
`CLI/src/beads-loop/index.sh` is the only label→agent binding, and nothing derives an agent name from a
label:

| Label | What the loop does with it |
|---|---|
| `backend-logic` | spawn `engineer` in the branch's worktree |
| `frontend-ui` | spawn `frontend` in the branch's worktree |
| `unit-tests` | spawn `tester-unit` in the branch's worktree |
| `feature-test` | spawn `tester-feature` in the branch's worktree |
| `epic-e2e-test` | spawn `tester-e2e` in the branch's worktree |
| `feature-review` | spawn `review` in the branch's worktree |
| `epic-review` | spawn `review` in the branch's worktree |
| `bypass` | **spawn nothing** — close the ticket on the spot, log `reason=bypassed`, no worktree, no commit, no pull request |
| `unwired` | **never reach it at all** — the loop excludes it from the frontier, so the ticket is invisible until `plan-dependencies` strips it |

The second column is the one to read when a label misbehaves, and it is why the set can grow: a new label
is a new behaviour, not necessarily a new agent.

**Exactly one** of a ticket's labels must be a key of the `AGENT` map. Zero or two leaves it claimed and
logged `reason=label-ambiguous` — work that silently never happens. `bypass` and `unwired` are deliberately
not in that map, so a ticket may carry either beside its dispatching label without making it ambiguous.
`lead` is the one agent no label reaches: a gate carries no dispatching label at all.

`unwired` is the hold a tower is built under. Every planner stamps it on every row it mints, gate included,
and the loop is told to exclude it at the query — on the task side and on the gate side, because a gate with
no edges yet is *ready* the moment it exists. `plan-dependencies` writes the edges and strips it last, so
nothing enters the frontier until the whole graph is in order. A ticket still wearing it is a ticket nobody
can see, which is why the builder releases per-ticket and names every one it could not wire.

Three names that are never interchangeable: a **label** is a string on the row and the one that dispatches;
a **category** is a display hint that picks which brief under `.claude/shared/plan-tasks/` a ticket is
copied from; an **agent** is a real file in `.claude/agents/`, spawned by its bare name.

## The metadata

Two keys exist.

| Key | Who writes it | On |
|---|---|---|
| `branch` | the planner that owns the gate — `epic/<slug>` or `feature/<slug>` | **gates only**, each carrying its own and nobody else's |
| `pr` | the loop, then the Stop hook | never written by a planner |

Those two and nothing else. A third key would be a fact that can disagree with the gate that decides it, and
nothing compares them.

Everything else is derived from the id, including the pull-request target — `main` when the ticket's owner
is the epic gate, otherwise the epic gate's `branch`. The loop calls that target `prTarget` and nothing on a
ticket ever says it.

## What an epic is made of

One gate, and under it three tickets:

```
<repo>-epic-<uuid>-0         the epic gate          branch epic/<slug>
<repo>-task-<uuid>-0.<m>     bypass                 the Epic start
<repo>-task-<uuid>-0.<m>     epic-e2e-test          the broad suite
<repo>-task-<uuid>-0.<m>     epic-review            the review
```

The Epic start waits on **other epics' gates and nothing else** — it is the cross-epic serialisation point
and nothing more. The **e2e suite** is where this epic's own features land: it waits on every feature gate,
and on the Epic start. The review waits on the e2e ticket. **Only the review blocks the epic gate** —
nothing else points at it.

## What a feature is made of

One gate, and under it one line:

```
<repo>-feature-<uuid>-<n>           the feature gate        branch feature/<slug>
<repo>-task-<uuid>-<n>.<m>  bypass                 the Feature start
<repo>-task-<uuid>-<n>.<m>  backend-logic     ┐
<repo>-task-<uuid>-<n>.<m>  frontend-ui       │ one linked line,
<repo>-task-<uuid>-<n>.<m>  unit-tests        │ in the order the code
<repo>-task-<uuid>-<n>.<m>  feature-test      │ needs them
<repo>-task-<uuid>-<n>.<m>  feature-review    ┘
```

The Feature start waits on the feature gates this one genuinely needs, and the head of the line hangs off
it. Every other ticket waits on **exactly one** predecessor. The suite is second-to-last, the review last,
and **only the review blocks the feature gate.**

**One linked line, never a fan.** Two ready tickets on one branch is the failure that makes, and the
`blocks` chain is the only thing preventing it.

## Every gate has two ends: a start gate and a gate

The same pair at both altitudes:

| | **The start gate** | **The gate** |
|---|---|---|
| What it is | a `bypass` ticket — the **Epic start** or the **Feature start** | the epic gate or the feature gate |
| Where the gate is | **where the loop enters it** | **where the gate finishes** |
| What the loop does | claims it, closes it on the spot, spawns nothing | claims it by status, spawns `lead`, merges through the forge |
| What it holds back | other epics' gates for an Epic start; the feature gates a feature needs for a Feature start | nothing — it is the end |
| What waits on it | the head of this gate's line | the next gate's start gate |

**The edge between one gate and another gate's start gate is the only thing that serialises gates.**
That one edge is what lets a repo hold many of a thing and run only some of them at a time:

- **Many epics in one repo, one at a time** — epic B's Epic start waits on epic A's gate, so all of B's work
  stays off the frontier until A has merged.
- **Many features in one epic, some at a time** — feature B's Feature start waits on the feature gates it
  genuinely needs, so the features that need nothing from each other run side by side on their own branches
  while the rest wait.

The dispatcher honours only the claimed ticket's own edges and never its gate, which is why the peg exists
at all: a gate cannot hold back the work under it, because nothing the loop claims ever looks at the gate
above it. The peg is the gate's front door, and the gate is its back door.

## A worked tower

Two epics in one repo, so two uuids — epic A is `a1b2c3`, epic B is `d4e5f6`:

```
EPIC A — uuid a1b2c3
──────────────────────────────────────────────────────────────
shop-epic-a1b2c3-0            the epic gate        branch epic/checkout
shop-task-a1b2c3-0.1   bypass  Epic start
shop-task-a1b2c3-0.2  epic-e2e-test
shop-task-a1b2c3-0.3  epic-review

shop-feature-a1b2c3-1          feature A1 gate     branch feature/cart
shop-task-a1b2c3-1.1   bypass  Feature start
shop-task-a1b2c3-1.2  backend-logic
shop-task-a1b2c3-1.3  unit-tests
shop-task-a1b2c3-1.4  feature-test
shop-task-a1b2c3-1.5  feature-review

shop-feature-a1b2c3-2          feature A2 gate     branch feature/payments
shop-task-a1b2c3-2.1   bypass  Feature start
shop-task-a1b2c3-2.2  backend-logic
shop-task-a1b2c3-2.3  unit-tests
shop-task-a1b2c3-2.4  feature-test
shop-task-a1b2c3-2.5  feature-review

EPIC B — uuid d4e5f6
──────────────────────────────────────────────────────────────
shop-epic-d4e5f6-0            the epic gate        branch epic/loyalty
shop-task-d4e5f6-0.1   bypass  Epic start
shop-task-d4e5f6-0.2  epic-e2e-test
shop-task-d4e5f6-0.3  epic-review

shop-feature-d4e5f6-1          feature B1 gate     branch feature/points
shop-task-d4e5f6-1.1   bypass  Feature start
shop-task-d4e5f6-1.2  backend-logic
shop-task-d4e5f6-1.3  unit-tests
shop-task-d4e5f6-1.4  feature-test
shop-task-d4e5f6-1.5  feature-review
```

Inside one feature, the line — each waits on the one above:

```
shop-task-a1b2c3-1.1  →  1.2  →  1.3  →  1.4  →  1.5  →  shop-feature-a1b2c3-1
```

And the edges. **This is not the full dependency graph of the tower above** — it is one example of each
*kind* of edge, and each block below is a pattern, not an exhaustive list. A real tower has more edges of
every kind than are shown here: more tickets in each line, more feature gates blocking each suite, more
cross-feature dependencies than the single one drawn. Read each block as "here is what this kind of edge
looks like", never as "these are all the edges".

```
WITHIN A FEATURE     shop-task-a1b2c3-1.2  waits on  shop-task-a1b2c3-1.1
                     (one predecessor each, down the line)

FEATURE → EPIC       shop-task-a1b2c3-0.2  waits on  shop-feature-a1b2c3-1
   (this epic's      shop-task-a1b2c3-0.2  waits on  shop-feature-a1b2c3-2
    features land
    on the suite)

EPIC'S OWN LINE      shop-task-a1b2c3-0.2  waits on  shop-task-a1b2c3-0.1
                     shop-task-a1b2c3-0.3  waits on  shop-task-a1b2c3-0.2

ACROSS EPICS         shop-task-d4e5f6-0.1  waits on  shop-epic-a1b2c3-0
                     (epic A's gate blocks epic B's Epic start —
                      and epic B's Epic start waits on NOTHING else)

ACROSS FEATURES      shop-task-a1b2c3-2.1  waits on  shop-feature-a1b2c3-1
                     (feature A1's gate blocks feature A2's Feature start)
```

The last two are the dominoes. Epic B cannot enter until epic A's gate closes; feature A2 cannot enter until
feature A1's gate closes. One edge each holds back a whole gate's worth of work.

## The walk

What the loop does on each tick, in order:

1. **Gates first.** A ready gate whose flag is on is claimed by status and handed to `lead`. Otherwise
   it is skipped and waits for a human.
2. **Then the frontier.** `bd ready --claim` takes the next ticket. The claim is atomic — a bare `bd ready`
   is never run, because two loops would steal the ticket.
3. **The id decides the git world.** Its feature gate's `branch` is where the work lands; the epic gate's
   `branch` is what the pull request aims at. An id that reaches no gate is refused and left claimed.
4. **The label decides the worker.** Exactly one key of the `AGENT` map picks the agent.
5. **A worktree is built or reused for that branch**, and the session starts inside it with no environment
   at all — every fact the worker needs is a literal in its prompt.
6. **The worker works and commits.** It never closes its own ticket.
7. **The Stop hook finishes a worker's ticket.** Only a session the harness reports `done` lands work:
   commit, push, find or open the branch's pull request, write `pr`, close the task. Anything else leaves
   the ticket claimed with nothing pushed. **`review` and `lead` have no Stop hook** — they end their own
   tickets, and `bead-finish` owns how.
8. **The next ticket in the line becomes ready**, and the tick repeats.

A gate is the one thing that is not work, and `lead`'s procedure for proving one is its own file's business.

## The rules that break the tower

- `blocks` edges only. No `parent-child`, no `--parent`, anywhere.
- Every id comes from a generator. A bare `bd create` mints a flat id that reaches no gate.
- One linked line per feature. The loop does not check.
- Exactly one dispatching label. Zero or two parks the ticket.
- `branch` on a gate only, never copied down to its tickets.
- A gate carries no dispatching label and no metadata but `branch`.
- Nothing reaches the frontier while it wears `unwired`, and only `plan-dependencies` strips it.
- Only the review blocks a gate.
- A start gate waits on other gates, never on the tickets under its own.
- Nobody but the Stop hook closes a **worker's** ticket, and no worker closes its own. `review` and `lead`
  have no hook and end their own tickets — `bead-finish` owns how.
- A gate is claimed by status, never by `bd ready --claim`, and never unclaimed — it goes back to `open` by
  a status write.