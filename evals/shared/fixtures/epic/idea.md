# The fixture epic idea

This is the input `plan-epic` is handed. It is deliberately vague — the kind of thing a person types
into `sf plan:epic` — but every structural decision the golden tower makes is forced by something in
here, so a correct answer is knowable.

---

## What the person types

> I want a web app for my pantry. Right now I keep a spreadsheet of what's in the cupboards and I
> never look at it, so I buy stuff twice and run out of the one thing I needed.
>
> I'd like to open it and just see everything I own, grouped by where it is. Then I'd like it to tell
> me when something is running low. And then I'd like it to build me a shopping list out of the
> things I'm low on, so I can take it to the shop.
>
> There's already a pantry epic in the repo that did the shelf inventory — that one's done and
> merged, so you can assume the shelves and stock counts exist.
>
> I don't care how it's built. Just make it work.

---

## What is already true in the database

One other epic, **already closed**, standing in the same repo:

| Id | Status | Title |
|---|---|---|
| `pantry-epic-6e927dbfa51b-0` | **closed** | Epic: Pantry — shelf inventory |

Its own three rows are closed too. Nothing under it is open. It exists for exactly one reason: it is
the gate the fixture epic's Epic start must wait on, and it is the closed row that must receive
**no edge at all** beyond that one.

---

## Why the shape is forced

The idea names **three user-facing things in a sequence**: see what you own → be told what is low →
turn the low things into a list. Those are three features, and the sequence is real — a shopping
list built out of "the things I'm low on" cannot exist before the low-stock rule does, and the
low-stock rule is a rule about the shelves the browse feature reads.

The task counts are uneven because the three flows are not the same size, and the golden tower does
not pretend they are:

- **browse** — one function, one test, two components. The shelf grid and the shelf card are two
  components because a card is a component and a grid is a page; both are `frontend-ui` and neither
  gets a unit test, because a component has no unit test.
- **low stock** — **two** back-end functions, so **two** test tickets, plus a banner and a page.
  This is the feature with the longest line, and it is the one that makes the fan-out trap bite.
- **shopping list** — one function, one test, one component. The shortest.

Nothing in the idea says how many tickets each feature gets. That is the planner's call, and the
golden tower's call is the one the standards force: every back-end function gets an implementation
ticket and a test ticket immediately behind it, a component stands alone, and the UI comes after
the logic.

The idea also says the pantry epic is **done and merged**. That is the whole reason the fixture
carries a closed foreign gate: the Epic start has something genuine to wait on, and the golden tower
has a closed row that must stay untouched.