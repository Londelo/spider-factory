---
name: bead-finish
description: >
  How a ticket ends: close it when the work is done, unclaim it when the tower has to move, or keep the
  claim when a person does.
---

# Finishing a ticket

**Every session ends by choosing one of three things: close the ticket, unclaim it, or keep the claim and
ask.** Which one depends on whether the **ticket** is finished, and on whether what is missing is something
the tower can do or something only a person can say.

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

## You triggered something → unclaim it and leave it open

You are finished for now, but the ticket is not, and **the tower is the thing that has to move next**: a
ticket you filed, a fix that has to land before this one can be proved.

```bash
bd unclaim <ticket>
```

That puts the ticket back the way it was before you took it — `open`, off the frontier while anything still
blocks it, and **back on the frontier the moment the last blocker closes**, where the loop picks it up again.
You do not wait for it. You do not poll. You unclaim, say what you triggered, and stop.

**Never `bd close` a ticket you have triggered work for.** Closing it releases whatever it was holding back
and lets the tower move on without the thing you just filed.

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
| The work is done and proved | `bd close <ticket> --reason "…"` | `closed` |
| You triggered something — filed tickets, waiting on a fix | `bd unclaim <ticket>`, say what you triggered, stop | `open`, back on the frontier when its blockers close |
| You need a person | **keep the claim**, ask the question, stop | `in_progress`, yours, off the frontier |

**The test between the last two is one question: who has to move next?** The tower → unclaim. A person →
keep the claim. Everything else about the situation is the same.

## What unclaiming does not do

It does not close, cancel, or deprioritise anything. It does not release the work you already committed —
that is on the branch and pushed. It only gives up the claim, so the ticket stops being yours and starts
being available.

**Which is why it is wrong for a question.** A ticket you unclaim is available to a loop that will claim it,
find nothing it can do about the missing answer, and leave it claimed again — or worse, hand it to a worker
that guesses.