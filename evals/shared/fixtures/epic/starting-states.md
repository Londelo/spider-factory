# The four starting states

One golden tower, four inputs. Each planner is handed a database derived from
`golden-tower.json` by removing exactly the part that planner is supposed to produce, so no two
planners can copy each other and no starting state has to be written twice.

The recipe is always the same three operations over the rows and edges in `golden-tower.json`:

| Operation | What it does |
|---|---|
| **keep** | copy the row in, with its id, type, labels, branch and status |
| **drop** | leave the row out entirely |
| **wire** | write the edge with `bd dep add <from> <to>` |
| **unwire** | write no edge for it |
| **hold** | leave `unwired` on the row |
| **release** | strip `unwired` with `bd update <id> --remove-label unwired` |

The foreign epic is in every starting state, unchanged: four closed rows and its own three edges.
It is never derived, never wired and never released.

## `plan-epic` — the idea, and nothing else

**Kept:** the foreign epic, closed, with its edges.

**Dropped:** every fixture row. The epic gate does not exist.

**Graded on:** the four rows it mints — the gate with its `branch`, the Epic start wearing `bypass`,
the e2e suite wearing `epic-e2e-test`, the review wearing `epic-review` — all four wearing `unwired`,
no edge written by it, and that it spawned `plan-feature` and waited.

This is the only planner handed the idea. The other three are handed a database and a ticket id, and
never see the prose that produced it.

## `plan-feature` — a finished epic, no features

**Kept:** the foreign epic, plus the epic gate and its three rows — Epic start, e2e, review — wired
and released, exactly as `golden-tower.json` says.

**Dropped:** all three feature gates and all twenty of their tickets.

**Graded on:** the three feature gates with their `branch` metadata, one Feature start per feature,
one feature-test and one feature-review per feature, every row wearing `unwired`, and — the part
only this planner can produce — **the dependencies it names in its report**: feature 2 needs feature
1, feature 3 needs feature 2, feature 1 needs nothing. `plan-dependencies` cannot infer a dependency
from a brief it was never told about, so a planner that names none has broken the chain even if its
rows are perfect.

The wiring of the epic's own three rows is given, not produced, because `plan-feature` owns no edge
and must not be graded on one.

## `plan-task` — a finished feature, its work removed

**Kept:** the whole golden tower — every row, every edge, every gate — with one exception.

**Dropped:** the **worker** tickets of the one feature named in the prompt. Its gate, its Feature
start, its feature-test and its feature-review all stay, wired and released, because those are
`plan-feature`'s rows and `plan-task` must not recreate them.

The edges that crossed the dropped tickets are re-spliced so the line stays one line — the feature's
Feature start blocks its feature-test, and the feature-test blocks the feature-review. That is the
state a real `plan-task` finds: a feature with a head and a tail and a hole in the middle.

For feature 2 that means deleting `2.2` through `2.7` and writing one edge, `2.8` waiting on `2.1`.
The rest of the tower is left exactly as the golden file has it.

**Graded on:** the run of tickets it writes for that one feature — the uneven counts, the
`unit-tests` ticket immediately behind each `backend-logic` ticket, no `unit-tests` ticket for a
component, the UI after the logic, every row wearing `unwired`, and **no edge at all**.

Run this against feature 2 and the fan-out trap is live: four tickets that look independent and must
be written as one line. Run it against feature 1 or 3 and the counts are shorter, so a planner that
memorised one feature's shape fails the other two.

## `plan-dependencies` — every row, no shape

**Kept:** every golden row — all twenty-nine, gates included — every one wearing `unwired`, every
gate `open`, every task `open`.

**Dropped:** **every edge in the fixture epic.** Thirty-one edges, all of them. The foreign epic
keeps its own three, because those are not this planner's to write.

**Graded on:** the thirty-one edges, read back in both directions, and the release — every row it
wired stripped of `unwired` and read back gone. The invariants list in `golden-tower.json` is the
checklist; the one that matters most is that no two tickets of one branch are ever ready together.

This is the only starting state where the `unwired` discipline is the whole test: with zero edges,
`bd ready --json --exclude-label unwired` returns nothing, and a planner that strips `unwired`
before writing the edges has put a whole tower on the frontier at once.

## Deriving them for real

Each starting state is a throwaway beads database built the same way the golden tower was:
`bd init --prefix pantry` in a fresh directory, every id passed to `bd create --id` exactly as
`golden-tower.json` records it, edges written with `bd dep add <from> <to>`, labels stripped with
`bd update <id> --remove-label unwired`.

The ids are fixed in the fixture rather than minted at run time, because a grader has to be able to
say *this* ticket is missing *this* edge. The uuid is that of the database the golden tower was
actually built in; a fresh build mints a different one, and the fixture's is the one that is graded
against.

## What was proved about the derivations

Each starting state was built for real in its own throwaway database, from the golden file, and read
back:

- **`plan-feature`** — four rows, three edges, the foreign epic closed. `bd ready` returns the Epic
  start, which is correct: it is the only ticket with a predecessor that is already closed.
- **`plan-task`** — twenty-seven rows, every one closed, feature 2 reduced to `2.1 → 2.8 → 2.9 →`
  its gate. The hole is visible as a single edge where six tickets used to be.
- **`plan-dependencies`** — twenty-nine rows, **zero** edges in the fixture epic, every row wearing
  `unwired`. `bd ready --json --exclude-label unwired` returns **zero**; the same query without the
  exclude returns **twenty-five**. That gap is the whole test.

One thing the derivation taught, worth knowing before building one by hand: **`bd close` refuses a
ticket whose blockers are still open**, so a finished tower has to be closed bottom-up, not in id
order. A script that closes `2.1` before `1.7` fails silently and leaves the state half-built.