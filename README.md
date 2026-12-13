# spider-factory

An SDL toolkit for building web applications with Claude Code, driven by Beads. You plan a tower of tickets
top-down; one command turns that tower into background workers — the loop claims each ticket, spawns its
worker in a worktree of its branch, and the worker works it, commits, pushes and opens its pull request —
while you stay out of the way and close the gates.

Your projects live inside the factory, in `webs/` — `npm run webs:clone` clones the urls listed in
`webs/webs.yml` in beside the factory's own code. The planners, the workers, the dispatcher and the `sf` CLI
all live here too.

## Requirements

Locked to Beads (`bd`) for tickets and to Claude Code for the harness — decisions, not preferences. On `PATH`:
`bd`, `jq`, `git`, and the agent command, `claude` by default. Plus `gh` or `glab` for whichever forge your
remote is. `SF_AGENT_COMMAND` points the whole thing at your own build, but that build has to answer the same
`--bg --agent` spawn, the `agents --json` worker count and the `logs` read that proves a session loaded its
agent, and keep the per-session record the Stop hook reads.

## How we build

- **Functional core, imperative shell.** The `standards-coding` skill is the authority and every worker that
  writes code loads it; nothing is reproduced here.
- **Testing is a ticket, not an afterthought.** Three tests, each its own ticket at its own depth:
  `unit-tests` (one function alone), `feature-test` (one feature's pieces wired), `epic-e2e-test` (journeys
  across features on the real stack).
- **The front end is abstracted out of the business logic.** `frontend` writes no business logic; `engineer`
  writes no JSX.
- **One branch per epic and one per feature.** A task is a commit, never a branch: everything a ticket needs
  about its git world is derived from its own id.

## The tower

Every node is a real `bd` issue, the only two types are `gate` and `task`, the only edge is `blocks`, and
that graph is the whole flow control.

```
epic gate  (the what)                             branch epic/<slug>
  ├─ the Epic start        a peg — waits on other epics' gates; the loop claims it and closes it on the spot
  ├─ the epic's e2e suite  waits on every feature gate, and on the Epic start
  └─ its review            waits on the suite, and is the only thing blocking the gate

feature gate  (one complete user-facing flow)     branch feature/<slug>
  ├─ the Feature start     a peg — waits on the feature gates this one genuinely needs
  └─ one linked line, never a fan:
        each back-end unit with its own unit test, then the UI,
        then the feature's suite, then its review
     and the review is the only thing blocking the gate
```

The loop is as simple as it is *because* the tower is: `bd ready --claim` returns exactly what is unblocked,
the one dispatching label on the ticket picks the worker, and the ticket's own id names the gate whose branch
it lands on and whose target its PR asks for. Nothing else decides what runs next.

**Gates are checkpoints, not work.** They never appear in `bd ready`, and only a human closes one — until
`SF_AGENT_FEATURE_GATES` / `SF_AGENT_EPIC_GATES` hands that gate to the `lead` agent, which proves the gate's
tickets and merges its PR through the forge. Trouble goes back to the gate's own review, not to a person.

**A tower is built under `unwired`.** Every planner stamps it on every row it mints, gate included, and the
loop excludes it at the query — so nothing enters the frontier until `plan-dependencies` has written every
edge and stripped it.

## Quick start

```bash
npm run cli:install    # writes ~/.local/bin/sf and CLI/spider-factory.env
npm run cli:uninstall  # removes that launcher, and only that launcher
```

In the project you are building — under `webs/` — say "initialize beads" first. The `bead-initialize` skill
installs `bd`, runs `bd init`, and registers the `failed-agent` status the tower needs. `gate` is a native
beads type and needs no registration.

Then run these from inside that project, anywhere under the factory:

```bash
sf plan:epic a record box for my diary entries  # the whole tower out of one command — it spawns the planners itself
sf loop                                         # dispatch the tower here — Ctrl-C stops dispatching
sf tower                                        # the whole database as one tree, in the order the loop works it
sf overseer                                     # the generalist beside the tower — reads, explains, asks first
```

`sf plan:epic` is the only planner you talk to: it spawns `plan-feature`, which spawns one `plan-task` per
feature, and finishes by handing every edge to `plan-dependencies`.

Every knob — workers at once, tick length, log root, which labels may dispatch, whether the lead agent closes
gates — lives in `CLI/spider-factory.env`. Something you export yourself still wins for one run.

## Read more

The code is the only source of truth.

- [`.claude/CLAUDE.md`](./.claude/CLAUDE.md) — the agent reference: the vocabulary, the moving parts, and the
  rules that break the system when broken.
- [`.claude/diagram/`](./.claude/diagram/) — the human account of the machine, and `build.sh` to render it.
- [`bead-tower`](./.claude/skills/bead-tower/SKILL.md) — the tower itself: the id grammar, the two node
  types, every label, and a worked tower with every kind of edge.