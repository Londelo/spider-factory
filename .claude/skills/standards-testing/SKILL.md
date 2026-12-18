---
name: standards-testing
description: >
  The feature and end-to-end test standard — happy paths only, and only the ones the product was
  built to lead the user down.
---

# Feature and End-to-End Test Standards

**Happy paths only.** A feature test and an e2e test exist to prove the product does the thing it was
built to do. Error journeys, empty states and failure surfaces are not what these two kinds of test
are for.

## Which happy paths

Not every path a user *could* take — the paths **the feature or the system was designed to lead them
down**, the ones a real user takes on a real day, in the order they take them.

Name the list before you write a line. For each one: the entry point, the steps, and the observable
outcome. If you cannot say which user takes it and why, it is not on the list.

## The rules

- **One journey per outcome.** A long walk that proves four things is one test, not four.
- **Fewer is better.** A handful of journeys a product person would recognise beats a suite nobody
  reads.
- **No failure journeys.** No validation errors, no failed requests, no empty states, no permission
  denials.
- **No edge cases.** No boundary values, no empty inputs, no unusual data.
- **No re-proving what is below.** The unit tests proved the functions and the feature tests proved
  the wiring, so an e2e journey proves only what crosses a feature boundary.

## Before you finish

Delete every journey you cannot describe as a user getting what they came for.