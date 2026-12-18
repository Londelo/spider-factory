---
name: standards-testing-unit
description: >
  The unit-test standard — one test per genuinely different route through a back-end function, at most
  two edge cases, and what makes a happy path count as different.
---

# Unit Test Standards

The goal is **as few tests as possible**. A test earns its place by proving something no other test
proves, and everything above that is cost: run time, upkeep, review, and one more thing that can fail
for no reason at all.

## The shape of a suite

Two budgets, and only one of them is a hard limit:

1. **The happy paths — every genuinely different route through the function gets one. No cap.** A
   function with three real routes gets three tests, and a function with five gets five.
2. **Edge and error cases — at most two, hard.** The ones that are both the most damaging and the most
   likely.

Three tests is the usual shape and a good target, but it is a shape, not a ceiling: the count follows
the routes, and a function that genuinely has four different ways through it is not over budget.

## Happy paths must actually differ

A happy path is a **route**, not an input. Two inputs that walk the same branches and reach the same
kind of result are one test wearing a second name — write one and delete the other.

A happy path earns its own test only when it takes a **different decision** through the function: a
different branch, a different transform, a different shape of result. That is the whole test of
whether it counts, and it is also the only thing that lets a suite grow past three.

| The same test twice | Two real happy paths |
|---|---|
| `"abc"` and `"xyz"` through one validator | a plain domain and one that takes the non-ASCII branch |
| `100` and `250` cents through one formatter | a positive amount, and a negative one that flips the sign |
| one row and three rows through a mapper | an empty collection that short-circuits before it maps |

Ask of every candidate: **which line does this take that the previous one did not?** If the answer is
"none", it is not a test.

## The two edge cases

At most two, and only where **both** are true:

- **It would really break things** — a wrong record written, money, data loss, a failure the user
  never sees.
- **It is likely to happen** — a real caller can produce it, not a theoretical one.

An edge case that is rare *and* harmless is not a test, it is a comment. Two is a ceiling, not a
target: a function with one obvious way to fail gets one.

## Proving an error is handled

When you do test an error, the point is not that it throws. It is that **the error is caught and
shaped the way the project prescribes** — the error type the project's error standard produces, and no
raw exception escaping. Assert that, once, and move on.

## What never earns a test

- A second input that traverses a branch one already walked.
- A coverage number. Coverage is a by-product, never the reason.
- Re-asserting that a library works.
- Types in TypeScript — the compiler owns them.
- Anything you cannot name the behaviour of in one sentence.

## Before you finish

Read your own suite back and delete from it. Any test you cannot say — in one sentence — what it
proves that the others do not, goes.