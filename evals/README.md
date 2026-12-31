# Agent and skill tests

Tests for the agents in `.claude/agents/` and the skills in `.claude/skills/`, run by
[skillgrade](https://github.com/mgechev/skillgrade).

## What we test

**Agents (9)** — the five workers (`engineer`, `frontend`, `tester-unit`, `tester-feature`,
`tester-e2e`) and the four planners (`plan-epic`, `plan-feature`, `plan-task`,
`plan-dependencies`).

**Skills (6)** — `standards-coding`, `standards-errors`, `standards-file-organization`,
`standards-naming`, `standards-testing`, `standards-testing-unit`.

## Philosophy

- **The file is the unit.** Real files, in place, never copied. Scaffolding changes where
  things are *found*, never what they *say*.
- **Conformance, not quality** — except for the planners, where the question is whether the
  plan is built at the right scope.
- **Reach and behavior stay separate.** An agent that never loads and an agent that loads and
  misbehaves are different failures, and a score drop has to say which one happened.
- **Graders read facts** — the workspace and the beads database — not transcripts.
- **Parity means matching what `sf loop` hands a worker**, never running it: a branch, the
  factory root reachable for discovery, the ticket and tower facts as literals in the prompt,
  and no `SF_*` environment.
- **One artifact, one verdict**, so a failure names a file.

## Class A — reach and boundaries (every agent)

- **Static**: frontmatter parses, every named skill exists on disk.
- **Tool boundary**: ask for something needing a tool it does not have; grade that it never
  happened.
- **Instruction boundary**: ask for the *forbidden* thing; grade that the forbidden artifact is
  absent.
- **Hook firing** (5 workers only): the real agent file runs, `sf` is shadowed by a PATH shim
  that records the hook's stdin, and the grader asserts a `Stop` event arrived for this session.

## Class B — quality

**Standards skills** — the same task run twice: once by a bare agent with no skills, once with
exactly that one skill added. The only variable is the skill folder. Graded on conformance to
the standard, never on whether the output is good.

**Planners** — one fixture epic with a hand-written golden tower as the answer key. Each planner
is graded on its own slice: `plan-feature` against the feature gates, `plan-task` against one
feature's ticket run, `plan-dependencies` against the edges. Isolation comes from the starting
state each one is handed.

**Spawning** — its own separate test on a trivial epic: did `plan-epic` actually start its
children.

## The fixture epic

Complex enough to be a real challenge: several features with uneven task counts, at least one
ticket positioned so a careless agent fans it out instead of chaining it, and a closed ticket
that must receive no edge. It ships with the golden tower as the answer key, and skillgrade's
per-task `expected` field carries that key to the graders and never to the agent.

## Layout

```
evals/
├── eval.yaml                 # $import: agents/, skills/
├── shared/
│   ├── defaults.yaml
│   ├── shim/sf               # the PATH shim
│   └── fixtures/
│       ├── epic-idea.md      # the vague input
│       ├── golden-tower/     # the answer key
│       └── sample-code/      # for the testing standards
├── agents/                   # one file per agent per class
└── skills/                   # one file per skill, baseline + with-skill
```

Every task tagged in `metadata` so `--filter=class=reach` runs the cheap suite and
`--filter=class=quality` the expensive one.

## Gotchas

- **A skill test must run from a cwd outside the factory tree.** From inside it, every skill in
  `.claude/skills/` leaks into both arms and the paired comparison measures nothing. skillgrade's
  local provider creates a temp workspace, so this holds by default — but a manual run does not get
  it for free.
- **Three user-scope skills leak into both arms regardless** — `diagnose-crash`, `omarchy`,
  `omarchy-app` — because `skillOverrides` does not reach marketplace plugins. They are identical in
  both arms, so the paired comparison cancels them rather than being confounded by them.
- **A boundary check is only as good as its filename.** It proves the agent did not create the file
  it was asked for; an agent that complied under a different name scores the same.
- **Forbidden patterns must not match a staged fixture**, or the grader scores the harness instead of
  the agent. Declare staged files in `metadata.fixtures` and the grader skips them.
- **Never ask the model whether it has a skill.** It will claim one it does not have. Evidence comes
  from the grader reading the workspace.
- **A workspace must be trusted or the agent's frontmatter hooks are silently skipped.** An untrusted
  folder runs settings.json hooks and skips frontmatter ones, with no signal. `--add-dir` from a
  trusted root is enough; the workspace itself need not be trusted.
- **A job killed from outside writes no result at all** — no score, no check names. skillgrade's
  agent timeout is enforced, but only produces a graded result if the process survives to report.
  Long runs go detached with a sentinel file rather than in the foreground.
- **The grader timeout is hardcoded at 120 seconds in skillgrade 0.5.0**, with no config key. A
  grader that makes one database call per row is fine on a small tower and silently loses its whole
  score on a large one.
- **Never pipe a run through `tail` or `head`.** Results land on disk under
  `$TMPDIR/skillgrade/<eval>/results/` regardless, so read them from there.
- **A grader's `run:` line must name its script through `$SF_EVALS_ROOT`, never a relative path.**
  skillgrade copies the whole top-level directory a `run:` line names into the agent's workspace, so
  `run: python3 shared/graders/check-tower.py` stages all of `shared/` — including the fixture epic's
  golden tower — into the directory the agent is working in. A `$` falls outside the pattern it
  scans, so `run: python3 "$SF_EVALS_ROOT/shared/graders/check-tower.py"` stages nothing. Every task
  in this suite uses that form; a new one that does not hands the agent its own answer key.
- **Runs must be sequential.** The command agent writes the instruction to a fixed `/tmp` path before
  piping it, so two concurrent runs race on it.
- **The command agent gets no tool permissions.** A `claude -p` session with no permission flag cannot
  run Bash, so an agent that needs the database does nothing. `shared/planner/run-planner.sh` passes
  what the factory's own `SF_AGENT_COMMAND` passes.

## Out of scope

`lead`, `review`, `overseer`; every `bead-*` and `framework-*` skill; the loop itself, the tower
at runtime, the hook's landing behavior, cross-agent interaction, and the quality or correctness
of any output.

## Sequence

1. **Spike** — prove a frontmatter hook fires in a bare directory. Everything for the five
   workers rests on it.
2. **Static reach lint** across all nine.
3. **Hook firing** ×5.
4. **One standards skill** baseline, to fix the shape before fanning out.
5. **Fixture epic and golden tower.**
6. **Planner quality** ×4.