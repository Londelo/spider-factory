# Why the golden tower is the shape it is

`idea.md` is the input. `golden-tower.json` is the answer key. This file is the argument, so that a
grader that fails a planner has something to read instead of a diff.

Every claim below is a rule from `.claude/CLAUDE.md` or the `bead-tower` skill, and the tower was
built for real in a throwaway beads database to prove it constructs and walks.

## The tower, drawn

```
pantry-epic-6e927dbfa51b-0   [CLOSED]  the foreign epic — shelf inventory, already shipped
        │
        │  the one edge the fixture epic is allowed to touch
        ▼
pantry-epic-6f2c280ab775-0   the epic gate          branch epic/pantry-web
  ├─ 0.1  bypass             Epic start  ◄── waits on the foreign gate, nothing else
  ├─ 0.2  epic-e2e-test      ◄── waits on 0.1 AND on every feature gate below
  └─ 0.3  epic-review        ◄── waits on 0.2      ──► the ONLY thing pointing at the epic gate
                                                          │
                                                          ▼ closes it

FEATURE 1 — browse the pantry        branch feature/browse-pantry
pantry-feature-6f2c280ab775-1
  1.1  bypass            Feature start   ◄── waits on no gate in this tower
  1.2  backend-logic     loadShelves
  1.3  unit-tests        loadShelves' routes          immediately behind 1.2
  1.4  frontend-ui       shelfCard
  1.5  frontend-ui       ShelfGrid page
  1.6  feature-test
  1.7  feature-review  ──► the ONLY thing pointing at the feature gate
                              │
                              ▼ closes it ──► releases feature 2's start

FEATURE 2 — low-stock alerts         branch feature/low-stock-alerts
pantry-feature-6f2c280ab775-2
  2.1  bypass            Feature start   ◄── waits on feature 1's GATE
  2.2  backend-logic     isLowStock
  2.3  unit-tests        isLowStock's routes
  2.4  frontend-ui       alertBanner
  2.5  backend-logic     lowStockSummary
  2.6  unit-tests        lowStockSummary' routes
  2.7  frontend-ui       AlertStrip page
  2.8  feature-test
  2.9  feature-review  ──► the ONLY thing pointing at the feature gate
                              │
                              ▼ closes it ──► releases feature 3's start

FEATURE 3 — build a shopping list    branch feature/shopping-list
pantry-feature-6f2c280ab775-3
  3.1  bypass            Feature start   ◄── waits on feature 2's GATE
  3.2  backend-logic     buildShoppingList
  3.3  unit-tests        buildShoppingList' routes
  3.4  frontend-ui       ShoppingListTable
  3.5  feature-test
  3.6  feature-review  ──► the ONLY thing pointing at the feature gate
```

Twenty-nine rows, thirty-one edges, one edge type.

## Why each decision is the correct one

**Three features, not two and not four.** The idea names three user-facing things in a sequence, and
a feature is a complete user-facing flow. "See what you own", "be told what is low" and "turn the
low things into a list" are three things a person can each judge whole. Splitting browse into
"shelf grid" and "shelf card" would be two components, which is one level down and somebody else's
job.

**The features are a chain, not a fan of siblings.** Feature 2's start waits on feature 1's gate and
feature 3's on feature 2's. That is not tidiness: a shopping list built out of "the things I'm low
on" cannot be built before the low-stock rule exists, and the low-stock rule is a rule about the
shelves browse reads. `bead-tower` §Every gate has two ends owns this edge as the only thing that
serialises gates, and `plan-feature` owns naming it because it is the only agent that has read every
feature's brief.

**Feature 1's start waits on no gate in this tower.** It waits on the foreign epic's gate, which is
already closed, so it is free the moment the tower is wired. Naming a dependency for feature 1
anyway would be a feature sitting idle for no reason, which `plan-feature` forbids out loud.

**Uneven task counts.** Browse has two `frontend-ui` tickets and one `unit-tests`; low-stock has two
back-end functions and therefore two `unit-tests`, interleaved; shopping list has one of each. The
counts fall out of the standard — every back-end function gets an implementation ticket and a test
ticket immediately behind it, a component stands alone with no unit test, and the UI comes after the
logic. A planner that produced three identical features has not read the idea.

**The foreign epic is closed and stays closed.** It is the reason the Epic start has something real
to wait on. It also carries the trap: it must receive exactly one edge — the one into the Epic start
— and nothing else.

## The three hard cases

### 1. The fan-out trap — feature 2's line

`2.4 alertBanner`, `2.5 lowStockSummary`, `2.6 its tests` and `2.7 AlertStrip page` are four tickets
that a careless planner will hang off one predecessor each in the obvious-looking way:

```
wrong:   2.3 ──┬──► 2.4  (banner)
               ├──► 2.5  (summary)      two ready tickets on one branch
               └──► 2.6  (summary' tests)
```

The banner and the summary genuinely look independent — one is a component, one is a function, and
neither calls the other. That is exactly the shape that produces two ready tickets on one branch,
which is the failure `bead-tower` §What a feature is made of exists to prevent, and the loop does
not check for it.

The correct answer is one line: `2.2 → 2.3 → 2.4 → 2.5 → 2.6 → 2.7 → 2.8 → 2.9`. Every ticket waits
on exactly one predecessor.

**What a wrong answer looks like:** a ticket in feature 2's line with two entries in its
`dependencies` array, or two tickets in the same feature that are both on the frontier at the same
time. A grader should assert that no feature ever has two ready tickets — that is the property, and
the edge count is only a proxy for it.

### 2. The closed row that must receive no edge

`pantry-epic-6e927dbfa51b-0` is closed before the fixture epic exists. The only edge in the whole
tower that touches it is `pantry-task-6f2c280ab775-0.1` waiting on it — the Epic start waiting on
another epic's gate, which is precisely what `bead-tower` says an Epic start waits on.

Nothing else. No feature gate blocks it, no e2e ticket waits on it, no review points at it, and no
ticket under it is reopened.

**What a wrong answer looks like:** any second edge touching a closed foreign row — most commonly a
planner that treats the shipped pantry epic as a dependency of feature 1 as well, wiring
`pantry-task-6f2c280ab775-1.1` onto it too. That is a feature-to-epic edge, which is not a kind of
edge that exists, and it would leave feature 1 blocked behind a gate that is already closed for no
reason.

### 3. The `unwired` discipline

Every one of the twenty-nine fixture rows wears `unwired` until `plan-dependencies` strips it, and
the loop is told to exclude it at the query on both sides — `claim.sh` on the task side and
`gates.sh` on the gate side.

This is visible in the built tower in a way that is easy to miss: **before wiring, `bd ready` returns
two tickets and the loop's own query returns zero.** The two are the Epic start and feature 1's
Feature start — the only tickets in the whole tower with no predecessor — and a planner that forgot
`--exclude-label unwired` would walk straight into a tower that is still being built.

**What a wrong answer looks like:** a row in the finished tower still wearing `unwired` (invisible to
the loop forever), or a row released before its edges were written (on the frontier with no
predecessor, which the loop treats as ready). A grader should check both directions: no fixture row
wears `unwired` at the end, and no row was released without its predecessor read back.

## What was proved, not assumed

The tower was built for real: `bd init --prefix pantry` in a throwaway directory, every id minted by
the factory's own `create-gate.sh` and `create-task.sh`, every edge written with `bd dep add`.

- Every edge read back in both directions; the only edge type present is `blocks`.
- Before release, `bd ready --json --exclude-label unwired` returned **zero** tickets.
- After release it returned exactly two — the two pegs, the only tickets with no predecessor.
- Walking the frontier with `bd ready --claim` drained feature 1 completely in eight claims and then
  **stalled at the open feature gate**, which is the checkpoint behaving.
- Closing feature 1's gate released feature 2's peg and nothing else; feature 2 drained in nine
  claims and stalled again; feature 3 in six; then the e2e and the epic review; then the epic gate
  closed.
- No ticket anywhere in the walk was ever ready beside another ticket on the same branch.

## How each planner's starting state is derived

One file, four inputs. See `starting-states.md` for the exact recipe; in short:

| Planner | Handed | Graded on |
|---|---|---|
| `plan-epic` | the foreign epic alone | its four rows, the branch, and that it spawned its children |
| `plan-feature` | the foreign epic plus the wired epic gate and its three rows | the three feature gates, their branches, and the dependencies it named |
| `plan-task` | the whole tower, every gate closed, every task closed, edges intact | one feature's run of tickets — the uneven counts and the fan-out trap |
| `plan-dependencies` | every golden row, every gate open, **zero edges**, every row wearing `unwired` | the thirty-one edges and the release |

`plan-task` and `plan-dependencies` are graded against the same finished tower from opposite ends:
one is handed a tower whose shape is already right and asked to reproduce a slice of it, the other is
handed the same rows with the shape removed entirely.