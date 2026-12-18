# Unit-Test Task Template

Template for `unit-tests` category tasks. Executed by the `tester-unit` agent, which tests **one
function at a time, in isolation, with as few tests as the function allows**. It writes no wiring tests,
no component renders, no browser tests: those belong to `tester-feature` and `tester-e2e`.

The plan agent does the homework the agent must not redo: reads the function, works out the routes
through it, picks the happy paths that genuinely differ and the edge cases worth their cost, names the
exact file, names the mocks. **What deserves a test is `standards-testing-unit`'s rule — one per
distinct route, plus at most two edge cases — and this template only carries the plan agent's decisions
about this one function.** Framework syntax is the agent's skill's business (`framework-jest`) — never
spell it here.

## Template

```markdown
## Task: Unit-test `[functionName]`

**File:** `exact/path/to/test/file.spec.ts`
**Unit under test:** `one back-end function` — never a module, never a feature, never a component
**Category:** unit-tests
**Test:** unit (one function, alone)
**Mode:** testing-changes | tdd
**Existing test file:** no (create new) | yes (append to `path/to/existing.spec.ts`)
**Skip:** no | yes — [reason, e.g., "R.prop extraction — no routes"; "already covered by test/format.spec.ts"]

### Description
[Short: what the function does and its contract. Not "write comprehensive tests" — say "Tests
`formatCurrency`, which converts integer cents to a formatted USD string via `Intl.NumberFormat`."]

### Routes — the tests this function gets

Each route is a **decision the function takes**, not an input. Two inputs that walk the same branches
are one route; name one. Every distinct happy path gets a test, and the edge cases stop at two.

- **Happy path 1** — [the decision it takes] — `input` → `expected`
- **Happy path 2** — [the decision it takes that path 1 did not] — `input` → `expected`
- **Happy path 3** — […as many as the function genuinely has]
- **Edge/error** — [why it is both damaging and likely] — `input` → [the error type the project's
  error standard produces] — **two at most**

> **This is the gold standard:** "Positive amount → `$12.34`; negative amount, which takes the sign
> branch; a non-integer, which throws `FormatCurrencyError`." Three routes, three decisions, no two
> alike.
>
> **Fewer is better.** One route is a complete ticket when the function has one way through it — and
> five is the right answer when it has five.

### Why nothing else
- [the routes you considered and dropped, and why each earned no test — one line each]

### Test Setup
- **Runner:** `[read it from package.json/config — jest | vitest; never assume]`
- **File location:** `[exact path — src/utils/test/format.spec.ts (new) or tests/unit/features/x.spec.ts (existing, append)]`
- **Mocks needed:** `[each external boundary — "mock @/config/db", "mock @/services/api"; or "none — pure function"]`
- **Pattern reference:** `[e.g., "follow src/utils/test/date.spec.ts"]`
- **Factories:** `[the project's test-data factory pattern, if it has one]`

### Hand Up
- [which behaviors this proves, so `tester-feature` must not re-assert them — e.g., "all formatCurrency
  formatting rules; the feature tests prove only that one formatted value reaches the screen"]

### Run
- Run the narrowest scope that proves the work; confirm PASS (or FAIL-first if `Mode: tdd`)
- Report pass/fail count and every route you left unproved on purpose
```

## Key Design Decisions

- **"Description" replaces "What to do."** "Write comprehensive tests for X" tells the agent nothing
  its role doesn't cover. What the function does + its contract is the useful part.
- **Routes, not an input matrix.** The old template asked for every branch and every boundary value,
  which is how a suite grows to forty tests that all prove one decision. A route is a decision the
  function takes; the plan agent reads the code and names the ones worth a test.
- **The count follows the routes.** Happy paths are uncapped — a function with four genuinely
  different ways through it owes four tests — and only the edge cases are capped, at two. Three is
  the usual shape, never a ceiling.
- **"Why nothing else" makes the pruning visible.** Naming the routes you dropped and why is the
  evidence that the homework was done, and it stops the next planner re-adding them.
- **Concrete pairs, never placeholders.** `[Route 1]` signals the plan agent skipped its homework. It
  read the code, so it communicates real input → output pairs.
- **"Test Setup" replaces "Test Structure."** describe/it/each/mocks are the agent's framework skill's
  job — no value repeating them. Runner, exact path, existence, mocks, pattern references: that is
  project reality the agent cannot infer cheaply.
- **Framework-agnostic ticket.** Name the runner as found; never write Jest/Playwright syntax into a
  ticket. The test in the ticket, the tool in the skill.
- **"Skip" flag** — simple selectors, enum files, index re-exports, trivial getters, already-tested
  functions get flagged, not ticketed.
- **"Mode" indicator** — testing-changes vs tdd removes ambiguity about expected color.
- **Mocks identified by the plan agent** — it read the code, it knows the external calls; listing them
  saves discovery.
- **"Hand Up" makes the no-duplication rule enforceable.** The unit tests state what they proved; the
  feature tests read that and stay out. A tower without it produces two suites asserting the same
  routes.
- **Exact file path, not a placeholder.** Conventions vary by project; the plan agent records the real
  one and whether the file is new or appended to.
- **"Run" kept.** Explicitly tell the agent to execute and report.