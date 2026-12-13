---
name: bead-finish
description: >
  How a ticket ends: close it when the work is done, unclaim it when the tower has to move, or keep the
  claim when a person does.
---

# Finishing a ticket

**Every session ends by choosing one of three things: close the ticket, unclaim it, or keep the claim and
ask.** Two of them are "your work is done" — the difference is whether the **ticket** is done too, and if it
is not, whether what it needs is something the tower can do or an answer only a person can give.

Getting it wrong is expensive in both directions: unclaiming a ticket that needs a human puts it back in a
loop that cannot answer, and keeping a claim on a ticket that filed work holds it hostage to a session that
has already ended.

## The work is done → close it

Everything the ticket asked for is on the branch. Before you close it, prove it:

```bash
git status --porcelain     # nothing at all — no scratch, no instrumentation, no stray file
git log origin/<branch>..HEAD --oneline    # nothing — everything is pushed
```

Both must come back empty. Read them; do not assume it. Then:

```bash
bd close <ticket> --reason "<what was done>"
```

**A close that is refused is not a failure** — see below. Exit `1` with the ticket still `in_progress` means
something is still blocking it, and that is beads telling you the truth.

## Your work is done, the ticket's is not → unclaim it and leave it open

**You are finished.** Not blocked, not waiting, not parked — you did everything you could do for this ticket
and it cannot be completed yet, because something else has to happen first: a ticket you filed, a fix that
has to land, work you opened that is now somebody else's. That is a **decision you made**, not a state you
got stuck in, and it is nothing like needing an answer.

**Comment on the ticket first.** Whoever picks it up next is a fresh session with none of your context, and
the ticket is the only thing it gets. `bead-comment` owns what belongs on a ticket; this is what the comment
has to carry:

- **what you did** — the work you finished on this ticket before you stopped
- **what you opened** — every ticket you filed, by id, and what each one has to do
- **why the ticket is not finished** — the one thing that has to happen before it can be

```bash
bd unclaim <ticket>
```

That is the whole of reopening it, and it is enough on its own. A claimed ticket carries four keys an open
one does not — `assignee`, `started_at`, `lease_expires_at`, `heartbeat_at` — and **`bd unclaim` removes all
four and sets the status back to `open`**. `owner` is who created the ticket, not who held it, and it does
not move. The ticket sits off the frontier while anything still blocks it and **comes back onto it the moment
the last blocker closes**, where the loop claims it and hands it to a fresh session. **You are not waiting
for it.** Unclaim, and stop; it returns on its own when it is ready.

**Read the keys off a claimed ticket, never an open one.** An absent key reads as `null` without erroring, so
checking whether a field exists on a ticket you have already released tells you nothing about the field.

**Never `bd close` a ticket you have opened work for.** Closing it releases whatever it was holding back and
lets the tower move on without the thing you just filed.

## You need a person → keep the claim and ask

**Do not unclaim.** The ticket stays `in_progress`, yours, and off the frontier — which is exactly right,
because the thing that has to happen next is an answer, and the loop cannot give one. Unclaiming it hands a
question to a dispatcher that has no mouth.

Ask the question, say what you are blocked on, and stop. **Keep the lease alive while you wait**
(`bead-lease`) if you expect an answer in this session; if the session is over, the claim lapses on its own
and the ticket sits `in_progress` with nobody in it, which is the state that says *a human owes this one* —
the overseer is what finds it.

**This is the only end state where leaving the ticket claimed is correct**, and it is correct only when a
person is the one who has to move.

## A close beads refuses

`bd close` refuses a ticket that still has an open blocker:

```
cannot close blocked issue: <ticket> is blocked by [<other>] (use --force to override)
```

Exit `1`, status unchanged. **Do not reach for `--force`.** The refusal is the mechanism: a ticket that
filed work is *supposed* to stay put until that work lands. Unclaim it and let beads put it back on the
frontier when the blockers close.

## The three end states

| Where you are | Do | What the ticket reads |
|---|---|---|
| Your work is done and proved | `bd close <ticket> --reason "…"` | `closed` |
| Your work is done, the ticket's is not — you opened what it needs | `bd unclaim <ticket>`, say what you opened, stop | `open`, back on the frontier when its blockers close |
| You cannot proceed without a person | **keep the claim**, ask the question, stop | `in_progress`, yours, off the frontier |

**The test between the last two is one question: who has to move next?** Work the tower can do → unclaim,
and you are finished with it. An answer only a person can give → keep the claim. **The middle state is not
a stall** — it is you deciding the ticket is not completable today and having done what makes it
completable later.

## Reopening a ticket that is already closed

A closed ticket comes back with a status write, and that is the only way:

```bash
bd update <ticket> --status open
```

There is no `bd reopen`. **Comment on the ticket before you do it** — whoever picks it up is a fresh session
with none of your context, and the comment is the whole brief it gets.

Reopening a ticket that **blocks** something is how you put that thing back off the frontier: a gate is ready
only when nothing open blocks it, so reopening its review holds the gate until the review runs again. That
is the mechanism for sending trouble back, and it needs no edge and no label — the edge is already standing.

## A gate is not a ticket, and you never unclaim one

A **gate** is claimed by status, never by a claim — the loop moves one with a status write and never assigns
it, so it has no `assignee` and **`bd unclaim <gate>` fails**:

```
Error unclaiming <gate>: issue <gate> is not assigned
```

It exits without changing the status, the gate stays `in_progress`, and `in_progress` is invisible to the
ready-gate listing — so the gate is stuck there for good and nothing ever comes back to it.

**Release a gate with a status write instead:**

```bash
bd update <gate> --status open
```

That is the whole of it, and it is the only form that works. Everything else in this skill still applies:
a gate you have proved is **closed**, a gate you are sending back is put back to `open`, and a gate only a
person can move keeps its `in_progress`.

## What unclaiming does not do

It does not close, cancel, or deprioritise anything. It does not release the work you already committed —
that is on the branch and pushed. It only gives up the claim, so the ticket stops being yours and starts
being available.

**Which is why it is wrong for a question.** A ticket you unclaim is available to a loop that will claim it,
find nothing it can do about the missing answer, and leave it claimed again — or worse, hand it to a worker
that guesses.