---
name: bead-finish
description: >
  How a ticket ends: close it when the work is done, or unclaim it and leave it open when it is not.
---

# Finishing a ticket

**Every session ends by closing its ticket or unclaiming it. Never by leaving it claimed.** A claimed ticket
is `in_progress`, invisible to `bd ready`, and held by a lease that lapses — so a session that stops without
doing one of the two leaves a ticket nobody can see and nobody owns.

Which one you do depends on whether the **ticket** is finished. Not whether *you* are.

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

## The ticket is not done → unclaim it and leave it open

You are finished for now, but the ticket is not. Something you triggered has to happen first: a ticket you
filed, a question nobody has answered, a fix that has to land before this one can be proved.

```bash
bd unclaim <ticket>
```

That puts the ticket back the way it was before you took it — `open`, off the frontier while anything still
blocks it, and **back on the frontier the moment the last blocker closes**, where the loop picks it up again.
You do not wait for it. You do not poll. You unclaim, say what you triggered, and stop.

**Never `bd close` a ticket you have triggered work for.** Closing it releases whatever it was holding back
and lets the tower move on without the thing you just filed.

## A close beads refuses

`bd close` refuses a ticket that still has an open blocker:

```
cannot close blocked issue: <ticket> is blocked by [<other>] (use --force to override)
```

Exit `1`, status unchanged. **Do not reach for `--force`.** The refusal is the mechanism: a ticket that
filed work is *supposed* to stay put until that work lands. Unclaim it and let beads put it back on the
frontier when the blockers close.

## The three end states

| Where you are | Do |
|---|---|
| The work is done and proved | `bd close <ticket> --reason "…"` |
| You triggered something — filed tickets, opened work, waiting on a fix | `bd unclaim <ticket>`, say what you triggered, stop |
| You need a person | `bd unclaim <ticket>`, ask the question, stop |

The last two are the same act. **Unclaimed and open is the state that means "not finished, and not
abandoned"** — the tower can see it, beads holds it off the frontier while its blockers run, and nothing is
lost when the session ends.

## What unclaiming does not do

It does not close, cancel, or deprioritise anything. It does not release the work you already committed —
that is on the branch and pushed. It only gives up the claim, so the ticket stops being yours and starts
being available.