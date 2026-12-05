---
name: feature-bugs
description: >
  Takes a list of bugs — for one shipped feature or for six of them — and hands it to the `plan-feature` agent
  as exactly ONE ordinary feature of an existing epic. The hand-off is the skill: it completes the list,
  dedupes it, orders the fixes into the order the code needs them, packages it so nothing is lost on the trip,
  and then tells the planner out loud that this is an odd request — a set of bug fixes, which must stay one
  feature however large the list looks, overriding the normal instinct to decompose an epic and to split a
  mega-ticket, while still being built with every ordinary feature parameter and every ordinary ticket inside
  it. Every bug carries its origin — the feature it came out of, that feature's branch, and the tickets under
  it that built the broken thing — and that origin is copied down into the ticket that fixes it, so the worker
  can go read what was decided when the thing was first built. This skill mints nothing: plan-feature makes the
  gate, the peg and the epic edge, and plan-task makes the tasks, the suite and the review. One gate, one
  branch, one line, one PR, one review, closed like any other feature. There is no bug type and no bug label — a fix is logic work or UI work, and the label names the
  specialist, never the reason. Use it whenever the request is to plan a round of bug fixes, a hardening pass,
  a cleanup of reported issues, or "here's a list of bugs" against a live epic.
  Trigger: "feature bugs", "these bugs need features", "plan the bug fixes", "bug-fix feature",
  "hardening pass", "file these bugs into the epic", "here's a list of bugs", "cleanup the issues",
  "regression fixes".
---

# Feature bugs

## What this is, and what it is not

A bug list comes in. One packaged brief goes out to `plan-feature`. That is the whole skill.

Everything else already has an owner, and this skill never reaches past them:

| Owner | What it owns |
|---|---|
| `plan-feature` | the gate, its `branch`, the Feature start peg, every `blocks` edge, the epic e2e edge, the spawn of `plan-task`, and the gate's own section template |
| `plan-task` | every worker ticket, the suite, the review, their briefs, their labels, and the order floor inside the line |
| `bead-create` | every write, both id generators, the row shapes, the label set, the metadata keys, the read-back |
| `bead-read` | every read of the database |
| `lead` | finishing a conflict, and the merge |
| **this skill** | the bug list: completed, deduped, ordered, packaged, and proved to have survived |

**One feature, always** — the whole list, whatever it spans. One gate, one branch, one line of commits, one
pull request, one suite, one review. Not one feature per bug and not one per affected area. The shape is
ordinary and comes free from the owners above: nothing here adds a row, a label or an edge, and nothing here
writes one.

The only thing that is not free is **the bug list itself**, which has to arrive inside the gate's description
whole — `plan-task` reads the gate and nothing else, so a bug lost on the way is a bug nobody fixes.

**No `bug` type and no bug label.** A fix is back-end logic or it is the UI; `bead-create` §The label owns the
closed set and what zero or two labels costs.

## Before you package anything

Check the epic first — `plan-feature` will happily mint under a target that can never ship, and it is cheaper
to catch it here. Read it through `bead-read`; each condition's why lives with its owner:

- the epic is **named and real** — ask which epic if it isn't
- its gate is **`open`** — a closed gate means its branch is already merged
- its gate **carries a `branch`** — `bead-create` §The metadata keys owns what its absence does
- its tier has an **e2e ticket** — the one ticket labelled `epic-e2e-test`, which `plan-epic` created
- **no bug in the list belongs to a feature whose gate is still open** — that bug belongs on that live branch,
  not a new one. Name it and leave it out.

## Step 1 — complete the list

It arrives as pasted text, a file path, or beads ids already in the database. Per bug you need four things, and
a bug missing one is not ready to go downstream:

- **now** — what actually happens, **in the reporter's own words**
- **should** — what must happen instead
- **where** — the flow, screen, endpoint or command it shows up in
- **proof** — how a person, or a test, sees it is gone

Keep their phrasing: a tidied symptom is how a worker ends up fixing a different bug.

**Dedupe** — two reports of one cause are one bug, and the second report's detail belongs inside the first's
entry. Ask about what is genuinely missing, a person is here; `plan-epic` owns the question cadence. Anything
you cannot ask your way to becomes an explicit assumption the worker can see and reject — the way `plan-task`
handles ambiguity — never a question parked inside a ticket an unattended worker is spawned with.

## Step 2 — the light research

Not a plan. Just enough that the order in Step 3 and the `origin`/`touches`/`waits on` fields in Step 4 are
facts and not guesses. Per bug:

- **the origin** — which existing feature the broken thing came out of, and *which of its tickets built that
  thing*. Read the originating feature's tier through `bead-read` and name the real ticket ids, not a guess at
  them: the person fixing the bug is going to read those tickets to find out what was decided and what was
  being built when this broke. Record the originating gate's id and its `branch` too — that is where the
  original work was committed, and the history is part of the answer
- **which flow it shows up in** — this is what lets `plan-feature` hang the peg on the right gate
- **the files a fix would touch** — enough to spot two bugs that are one cause, and enough for the review to
  know where to look
- **whether the fix is back-end logic, the UI, or both**
- **whether another bug's fix has to land first, and why**

If the bug arrived as a bead id, that id is part of the origin and never disappears: it is the record of what
was reported, and the only place the reporter's own words survive.

## Step 3 — order the list

One branch means one line, one ticket at a time, so the order you hand over is the order the code gets fixed.
Order it the way the code needs, not the way it was reported:

1. **shared pieces first** — the type, util, error factory or service several bugs share, once, before the
   fixes that lean on it
2. **the fixes the rest depend on**
3. **the dependent fixes**
4. **the UI**, after the logic it renders holds
5. **polish** — cosmetic, copy, the edge cases nobody hits

Say per bug which bug must land before it and why. `plan-feature` owns the graph and may reorder, but it can
only reorder what you told it about.

## Step 4 — the package

One block of text. `plan-feature` §The feature gate description owns the gate's sections and their altitude —
what is yours is the `## Bugs` block and the two fields nobody else can supply, and the rule that **nothing in
the list gets summarised away**:

```
# <Epic> — bug fixes

This tier is a set of BUG FIXES, not new work. Every bug below is something that shipped and does not do what
it should. The tickets under this gate each repair one of them, one ticket per bug, and each of those tickets
carries its own origin so whoever picks it up can go read the work that produced the bug.

## Bugs
<ordered, one entry per bug, every entry complete, none dropped>
1. <title>
   now: <symptom, reporter's words> / should: <required behaviour>
   / where: <flow, screen, endpoint> / proof: <how it is seen gone>
   / origin: <originating feature gate id> (<its branch>) — built by <ticket ids under that gate>
     / reported in: <source bead id, or "reported verbally">
   / touches: <files> / waits on: <bug n, or "nothing">

## Out of scope
<what you found that is not a bug but a gap, and where it belongs>

## Notes for the gate
<the packages, services and stores the fixes reach; the existing code to follow, cited by location; the
existing features these fixes lean on, by name; external services, or "None">
```

The `origin` line is not decoration and it is not a courtesy link. It is the fixer's route to the decision that
made the bug: the originating gate's branch is where the code was written, and the tickets named there carry
what was asked for, what was assumed, and what the worker who built it reported back when it landed.

## Step 5 — hand it to the feature planner

This is the point of the skill: one message, handed off, that says out loud that this is an odd request.

`plan-feature` is built to break an epic into **many** features and to refuse anything that reads like a
mega-ticket, and both of those instincts are wrong here. It cannot infer this from the bug list — a long list
of unrelated bugs is exactly what its own rules say to split. So the message overrides it in its own words, and
carries the package:

```
Agent(
  subagent_type: "plan-feature",
  prompt: "Epic <epic-id>. This is an odd request, so read this before you plan anything.

  These are BUGS, not new work: a list of things that are broken in features that already shipped. The whole
  list becomes EXACTLY ONE feature under this epic — one gate, one branch, one line of tickets, one pull
  request, one suite, one review. Not one feature per bug, and not one per affected area.

  Do NOT do what you normally do with an epic. Do not decompose the epic — its other features already exist,
  read the existing gates and duplicate none of them. Do not split this list into several features however
  large it is or however unrelated the bugs look: your rule about mega-tickets and about a feature being one
  complete user-facing flow does not apply to splitting this list, and the list's size is never a reason to
  mint a second gate. Your job instead is that every bug below survives into the gate complete.

  Otherwise this is a completely ordinary feature: every normal feature parameter and every normal ticket
  inside it, your usual gate with its own branch, the Feature start, the worker tasks, the suite, the review,
  and the edge onto the epic's e2e ticket. Ordinary in shape; unusual only in that its tickets repair things.

  Write into the gate's description, above the bug list, that this tier is a set of bug fixes — plan-task reads
  the gate and nothing else, so it must know it is writing tickets that each repair a named symptom and carry
  the proof that symptom is gone, not greenfield requirements. Then copy the ## Bugs block in verbatim, origins
  included, so the gate holds the whole list and names which existing features it came out of.

  Every worker ticket must carry ITS OWN bug's origin line, copied into that ticket's description: the
  originating feature gate id, that gate's branch, and the ticket ids under it that built the broken thing. A
  worker is spawned with nothing but its own ticket, so an origin that lives only on the gate is unreachable
  from the work — the fixer would have no way back to what was decided when the thing was first built.

  <the package>"
)
```

**Wait for it.** It spawns `plan-task` for the feature, waits, then reads the whole tower and writes every edge
in it. No id you print, no row you create, no edge you wire.

The bug-set framing reaches `plan-task` **only through the gate's description** — you never spawn it yourself
and cannot tell it anything. That is why the message above insists on that line rather than leaving it to
inference: a task planner that does not know these are fixes writes tickets that read like new work, and a
worker then builds something new beside the bug instead of removing it.

## Step 6 — prove the hand-off landed

Read the new tier back through `bead-read`. The structural checks belong to `bead-create` §The six row shapes
and §Proving the write — run them. What only this skill can check is the list itself:

- **count the bugs** in the gate's description against your package, one by one. A bug missing here silently
  never gets fixed — this is the check
- the gate's description **says out loud that the tier is a set of bug fixes**. That line is the only way
  `plan-task` ever learns it, and a fix planned as new work is a bug left in place
- **every worker ticket carries its own bug's origin in its own description** — read each one, not a sample.
  The gate holding the list is not enough: a worker sees only its ticket, so an origin that never made the trip
  is a fixer with no way back to the work that made the bug. And check the ids it names are real rows — an
  origin pointing at a ticket that does not exist is the same failure wearing a ✅
- **one** new gate, not one per bug, not one per area — the override in Step 5 working
- the peg waits on the existing features Step 2 named, and on nothing it doesn't need
- the line's order matches the order you handed over, or `plan-feature` can say what it reordered and why

Anything that fails gets named plainly, not fixed by your hand — the graph is `plan-feature`'s.

## Merge conflicts

One branch is what makes this shape cheap: every fix commits to the same branch one worker at a time, so the
class of conflict nobody downstream can settle — two sibling branches rewriting one function in opposite
directions — cannot occur here. That is a consequence of the one-feature rule, and worth defending when
somebody proposes splitting the list.

What is left belongs to other people, and this skill's whole job is to hand them the facts:

- **the epic branch moving under the branch** is the lead's to finish — `lead` Step 6 owns how. A branch is cut
  from the epic branch when the loop dispatches its first ticket, so the only thing you control is how long
  the line is before it drifts: don't pad the list with work that isn't a bug
- **a still-open sibling touching the same files** is a real dependency, and `plan-feature`'s to write — which
  is why Step 2 names the owning feature and the files per bug. Put it in the package; don't wire it
- **never a merge, rebase or conflict ticket** — `bead-create` §The label owns the set, and none of those is in it

## Report

The new feature: its branch, its peg and what that peg waits on, the existing features the list came out of,
its line of tickets in the order they will run with each one's label and the origin each one carries, the
suite, the review, and the epic edge. Then the bugs that did **not** go in and why — inside an open feature, a
duplicate, no repro, already fixed. And whether the gate now waits on a person or on
the lead — `plan-feature` names the flag that decides it.
