### Summary

Spider Factory is an SDL toolkit for building web applications with Claude Code, driven by Beads (`bd`).
You plan a tower of tickets top-down with one planner that spawns the ones below it, then `sf loop` turns that
tower into background workers: each ready ticket is claimed, worked on the branch its own id names, committed,
pushed, opened as a pull request, and closed. The only hands on the code are workers in their own worktrees; a
person plans one level and closes a gate. Agents and skills are ordinary files under `.claude/agents/` and
`.claude/skills/`, each spawned by its bare name. Locked to Claude Code and locked to Beads — decisions, not
preferences.

### The flow, end to end

The causal chain. Everything else here is a detail of one of these stages, and the code owns the detail.

**Plan, top-down — one command, a chain of agents.** `sf plan:epic <idea>` is the only planner a person talks
to. It mints the epic gate plus its three tickets — the **Epic start**, a `bypass` peg, then the e2e suite,
then the review — and spawns `plan-feature`, which mints one feature gate per complete user-facing flow, each
with its own `branch`, plus that feature's **Feature start**, and spawns one `plan-task` per feature. Every
row comes out wearing `unwired`, so nothing is on the frontier while the tower is still being built, and
**no planner writes an edge**. Last, `plan-epic` spawns `plan-dependencies`, which reads the whole tower,
writes every `blocks` edge, and strips `unwired` — the moment the tower becomes real. Every id comes from
`CLI/src/create-beads/`, never from an eye, and the one uuid minted at the epic binds the whole tower.

**Run — `sf loop`, one tick at a time.** A ready gate whose level flag is on goes to `lead`. Otherwise
`bd ready --claim --json --exclude-label unwired` takes the next ticket; a claim wearing `bypass` is closed on
the spot and spawns nothing, and any other claim's **exactly one** dispatching label picks the worker out of
the `AGENT` map, its id resolves the `branch` the work lands on and the `prTarget` the PR aims at, a worktree
is built or reused for that branch, and `spawnBackgroundAgent` starts the session inside it — **with no
environment at all**, so every fact the worker needs is a literal in its prompt.

**The worker** reads its ticket, works, `bd heartbeat`s to hold the lease, and `sf commit`s as it goes. It
never closes its own ticket and never touches a branch. Five of the seven loop-spawned agents — `engineer`,
`frontend`, `tester-unit`, `tester-feature`, `tester-e2e` — register `sf hook stop` on their own `Stop` event.
`review` and `lead` register none and end their own tickets.

**The Stop hook is what finishes a ticket.** `CLI/src/agent-hooks/worker-stop.sh` finds its worker by session
id from its own stdin JSON, matched against the loop's `reason=dispatched` claims line — no such line means a
human's session, and it exits silently. Only a session the harness reports `done` may land work: it commits,
pushes, finds or opens the branch's PR, writes `pr`, and closes the task. `blocked`, `failed`, `stopped` or an
unreadable verdict leave the ticket claimed with nothing pushed.

**A gate is a checkpoint, not work.** `bd ready` never shows one, and by default only a human closes one. With
its level flag on the loop claims the gate itself and spawns `lead`, which proves the gate — its tickets
closed, its review's blockers answered, its tests and pipeline green — and merges that branch's PR **through
the forge**, never a local `git merge`. When something is broken it does not ask a person: it comments the
findings on the gate's own review ticket, reopens that ticket, and puts the gate back to `open` by a status
write, so the chain runs itself.

### The tower, and how its shape drives the loop

**`bead-tower` is the single source of truth for all of it** — the two node types, the closed label set, the
metadata, what an epic and a feature are made of, the worked tower with every kind of edge, and the rules
that break the tower. What follows is only what you need to read the rest of this file.

Every node is a real beads issue; the only two types are `gate` and `task`. **The tower is `blocks` edges and
nothing else** — no `parent-child`, no `--parent`: beads refuses a `blocks` edge from an ancestor to its own
descendant, so parenthood is precisely what made a gate unenforceable. A level *is* the tickets that
block its gate. Nothing walks a graph at run time — the id says everything.

**The three names — never interchangeable**

| Name | What it is | Examples |
|---|---|---|
| **category** | a display hint, and the key that picks which brief under `.claude/shared/plan-tasks/` `plan-task` copies a ticket's shape from — the brief file is named for the **agent** that fills it, never for the category | `backend-logic` → `engineer.md`, `frontend-ux` → `frontend.md`, `unit-tests` → `tester-unit.md` |
| **label** | a string on a ticket, `bd create -l`. Any number may be attached; **exactly one** must be a key of the dispatcher's `AGENT` map — that one decides the worker. Two labels are deliberately *not* in that map and change what the loop does instead of who it spawns: `bypass` and `unwired` | `backend-logic`, `frontend-ui`, `unit-tests`, `feature-test`, `epic-e2e-test`, `feature-review`, `epic-review`, `bypass`, `unwired` |
| **agent** | a real file in `.claude/agents/`, spawned by that bare name | `engineer`, `frontend`, `tester-unit`, `tester-feature`, `tester-e2e`, `review`, `lead`, the four `plan-*`, `overseer` |

The binding lives only in the `AGENT` map in `CLI/src/beads-loop/index.sh`; nothing derives an agent name from
a label. `bypass` and `unwired` sit beside a dispatching label without making it ambiguous, and the loop
treats them as instructions, not names: **`bypass`** is claimed and closed on the spot, logging
`reason=bypassed`, with no worktree and no worker; **`unwired`** is excluded at the query on the task side
(`claim.sh`), on the gate side (`gates.sh`) and in the picture (`tower/index.sh`), so a ticket wearing it is
invisible to the loop until `plan-dependencies` strips it. The three test labels are three **depths of
testing**, and there the label and the test name collapse
to one string while the agent carries its own name: `unit-tests` → `tester-unit` (one function alone),
`feature-test` → `tester-feature` (one feature's pieces wired), `epic-e2e-test` → `tester-e2e` (journeys
across features on the real stack). Each is named for the **test**, never the tester and never the framework —
each owns *what to cover and how deep*, a `framework-*` skill owns *the tool*. That is why no ticket description carries framework
syntax, and why a mis-labelled ticket silently gets the wrong depth.

**The id grammar is the whole git world.** `<repo>-<kind>-<uuid>-<hierarchy>`, as in `foobar-task-a7f3c9-5.3`.
`kind` is `epic` or `feature` **on a gate only**, `task` on everything else; one lowercase-hex `uuid` binds a
whole tower; the hierarchy is `0` for the epic gate, `1 2 3` for its features, `<gate number>.<m>` below one.
**`<m>` carries no meaning** — it is only the next number free under that gate, counted off the ids already in
the database, and `create-task.sh` refuses a third argument outright. There is no reserved slot: no `.1` that
means the suite, no `.2` that means the review. Which ticket runs when is the graph's to say. Swap the kind
word and cut at the last dot and you hold the gate whose `branch` the work lands on; the epic gate's `branch`
is the **`prTarget`**. Two metadata keys exist: **`branch`**, on a gate only, and **`pr`**, written by the
loop or the hook, never by a plan agent. No `base` key, no key naming the level — a copy of either is a fact
that can disagree with the gate that decides it. The worktree belongs to the *branch*, not the ticket. An id
that reaches no gate is refused, logged `reason=no-epic-gate`, and left claimed on purpose — which is why
every id comes out of `CLI/src/create-beads/` with an explicit `--id`, never from an eye.

**One linked line, never a fan.** The `blocks` chain is the **only** thing keeping two workers off one branch:
one feature's tasks sit on its gate's branch in a single chain, so only one is ever ready. The loop does not
check. A tower that fans into two ready tickets on one branch is a mis-built tower, and the loop will happily
work both. **`plan-dependencies` is the only agent that writes an edge**, and it is the only one that strips
`unwired` — every planner creates rows and wires nothing, because the one agent that has read the whole tower
is the only one that can order it.

### Settings

`CLI/spider-factory.env`, copied from `spider-factory.example.env` on install and edited by hand after that.
Everything in it is **CLI-side** — a worker session is handed none of it — and a value you exported already
beats the file.

| Knob | Default | What it does |
|---|---|---|
| `SF_MAX_PARALLEL` | 4 | background workers at once |
| `SF_POLL_S` | 3 | seconds per tick; must divide 60 or the loop refuses to start |
| `SF_MAX_TICKETS` | 0 | tickets the loop ends itself after; 0 never ends |
| `SF_ALLOWED_LABELS` | `*` | which dispatching labels this loop may claim; a comma list narrows it |
| `SF_LOG_ROOT` | `~/.spider-factory/logs` | one directory per run under here |
| `SF_AGENT_COMMAND` | `claude` | the command that runs an agent — the spawn, the worker count, the planners |
| `SF_AGENT_FEATURE_GATES` / `SF_AGENT_EPIC_GATES` | 0 | hand that level's gate to `lead` instead of a human; one flag per level, because they are different amounts of trust |

`SF_AGENT_LAUNCH_COMMAND` is derived and cannot be set: `SF_AGENT_COMMAND` plus `--add-dir <factory root>`,
which is the only reason the agent files and the skills are discoverable at all when the session's cwd is a
worktree or a tower.

### The moving parts

| Part | Owns |
|---|---|
| `CLI/bin/sf` | the six commands — `loop`, `plan:epic`, `overseer`, `tower`, `commit`, `hook` — each one an engine under `CLI/src/`. `plan:epic` is the only plan command; the feature, task and dependency planners are spawned by their parent, never typed. Bare `sf` opens a session at the factory root from anywhere; every other command refuses to run unless `$PWD` is under the factory root |
| `CLI/src/beads-loop/` | the dispatcher. `index.sh` is the whole run — the knobs, the `AGENT` map, the source order, `tick()`, `runLoop()`, the startup checks in order — and the nine files beside it each own one concern and nothing else: `claim.sh` the frontier, `tower-id.sh` the id grammar and branch resolution, `git.sh` the worktree and the epic PR, `worker.sh` the prompt, the dispatch record and the spawn, `gates.sh` the gate side, `beads.sh` the reads, `config.sh`/`preflight.sh` the knobs and their checks, `logs.sh` the prose |
| `CLI/utils/spawn.sh` | the only place a claude session gets started and the only place an agent's existence is proved: `requireAgentDefinition` before every spawn, `checkBackgroundAgentLoaded` after a `--bg` one. It logs nothing |
| `CLI/utils/user-env.sh` + `CLI/spider-factory.env` | every knob. `SF_AGENT_COMMAND` (`claude`) is yours; `SF_AGENT_LAUNCH_COMMAND` is derived — that command plus `--add-dir <factory root>` — and is the only one the loader writes |
| `CLI/utils/logging.sh` | the one definition of a log line: nine fixed keys, `-` for the unknown, the tag naming the file under `$logDir`. Sourced by the engine and the Stop hook and by nothing else |
| `CLI/utils/console.sh` | the only file in `CLI/` that writes to a terminal (`nameTheSpeaker`, `say`/`tell`/`plain`/`die`), and the one beads probe every command runs (`requireBeadsProject`) |
| `CLI/utils/forge.sh` | GitHub vs GitLab, and which tool names the right CLI |
| `CLI/src/agent-hooks/worker-stop.sh` | the `Stop` hook that finishes a worker's ticket. Reached only as `sf hook stop`, and registered by the five worker agents' frontmatter alone |
| `CLI/src/commit.sh` | the only thing that commits, anywhere: `git add -A`, one subject `agent:branch:message`, `git push -u origin <branch>`. The agent comes off the dispatch context for the folder you are standing in, `manual` when there is none |
| `CLI/src/plan-agent.sh`, `CLI/src/overseer-agent.sh` | the two foreground engines; both go through `runForegroundAgent`, which `exec`s, so the pre-flight is their only check. `plan-agent.sh` maps one kind, `epic` → `plan-epic`, and refuses any other |
| `CLI/src/tower/` | the picture, and the only engine that writes nothing: `bd ready --json --exclude-label unwired` and `bd export --json` into `tower.jq`, one tree, per-epic ordinals and status glyphs, unfiled ids last |
| `CLI/src/create-beads/` | `create-gate.sh` and `create-task.sh`, the only two things that mint an id. They live in the factory checkout and are run by a plan agent whose cwd is the tower — the cwd is what decides which beads database `bd` reads |
| `.claude/agents/` | twelve files: five hook workers (`engineer`, `frontend`, `tester-unit`, `tester-feature`, `tester-e2e`), `review` and `lead` with no hook, the four planners (`plan-epic`, `plan-feature`, `plan-task`, `plan-dependencies`), and the `overseer`. Only the five workers' frontmatter registers the worker hook; the other seven carry none |
| `.claude/shared/plan-tasks/` | the three briefs `plan-task` copies a ticket's shape from — `engineer.md`, `frontend.md`, `tester-unit.md`, one per category, each named for the agent that fills it |
| `.claude/skills/` | every beads query, and the only place beads syntax is ever written: `bead-tower` the tower architecture, `bead-initialize`, `bead-create`, `bead-read`, `bead-comment`, `bead-lease`, `bead-never-close` the worker rule, `bead-finish` how a ticket ends, `pr-comments`, the `standards-*`, the `framework-*`, and `sf-documentation` — the whole doc-pass procedure. An agent reaches any of them by naming it in its `skills:` frontmatter |
| Skill ceiling | An agent's `skills:` frontmatter is the outer bound — the union of every skill any project may let it use — and each project narrows it locally with a `skillOverrides` block in its own `.claude/settings.json`; the worker's effective set is the intersection, and the factory enforces neither half alone |
| `webs/` + `scripts/clone-webs.sh` | the webs the factory builds. One repo url a line in `webs/webs.yml` (gitignored; `webs.example.yml` is the tracked template), cloned into `webs/`. The directory ships by `.gitkeep` alone |
| `scripts/tower-walk.sh` | the experiment harness: builds a throwaway tower and walks the frontier by hand |

### Documentation

Three docs — `README.md` the snapshot, this file the reference, `.claude/diagram/` the account — and the
whole procedure for keeping them true lives in the **`sf-documentation` skill**: what each doc owns, how
deep each goes, the three agents spawned at once, and the rule that docs move only when Londelo asks. Load
that skill before writing a line of documentation. **The code is the only source of truth** — when a doc
disagrees with it, that doc is wrong.

The one fact that stays here, because the skill reads it from nowhere else — the commit the last pass ran
from, which is that pass's whole brief and the next pass's starting point:

DOCS LAST RUN FROM: b680a80

### Gotchas and decisions

One line each. These are memories, so the next agent does not rediscover them.

- Locked to Claude Code and locked to Beads — decisions, not preferences.
- `claude --bg` sessions run through one shared daemon that **freezes the environment at the run's first
  spawn**, so anything the CLI exported would reach a later worker, and its hook, as the *first* worker's
  values. `spawnWorker` therefore exports nothing; the `SF_*` knobs are CLI-side only.
- Because of that: facts reach a worker as **literals in its prompt** and reach the CLI as the **dispatch
  record** — the claims line plus the worker-context file. Put a fact in one and not the other and `sf commit`
  and the Stop hook go blind on it.
- `--add-dir <factory root>` on every spawn is what makes `.claude/agents` and `.claude/skills` discoverable
  when the session's cwd is a worktree or a tower. It is **discovery**, not a sandbox and not a permission
  grant.
- Every spawn goes through `CLI/utils/spawn.sh`, and nothing outside it starts a session. It is the only
  reader of `$SF_AGENT_LAUNCH_COMMAND`, so the plain `$SF_AGENT_COMMAND` cannot reach a spawn by accident.
- The sites that read the plain `$SF_AGENT_COMMAND` are reads, never spawns (`agents --json`, `logs`) —
  `--add-dir` is variadic and would swallow the positional.
- The launcher's `no agent named X, starting with the default template` warning proves nothing — those words
  print whenever its cwd is not the factory root — and its exit status is always 0.
- A `--bg` session is proved on two things, state **and** its log header naming `@<agent>`; the state alone
  lies, because a name that resolves to nothing comes up `working` and dies seconds later.
- An unproved spawn **ends the run** — every worker left in it would be the same worker with no agent. Never
  soften that into a warning.
- There is **no `StopFailure` hook event** — the harness refuses the key outright — and nothing else detects a
  dead worker: it leaves its ticket `in_progress`, invisible to `bd ready`, with no log line anywhere.
- The overseer is the only thing that finds a dead worker; it names the ticket and, on the human's yes, runs
  `bd update <ticket> --status failed-agent` itself.
- The event that fires is `Stop`, never `SubagentStop`: `--bg --agent X` is a top-level session with an agent
  attached.
- Each of the five worker agents' own `hooks:` frontmatter is the **only** hook registration; there is no
  `.claude/settings.json` and never was a need for one. Give a `hooks:` block to `overseer`, a `plan-*`
  agent, `review` or `lead` and you have a watcher closing tickets that agent ends deliberately.
- The Stop hook finds its worker by **session id** from its own stdin JSON, matched against the
  `reason=dispatched` claims line — never off its environment or its cwd.
- The cwd is not frozen and *is* the worktree, but a worktree belongs to a branch and not to a ticket, so it
  names nothing.
- The Stop event says a turn ended, not that the work ended: only a session the harness reports `done` lands
  work, and `blocked` leaves the ticket claimed with the worker parked on a person.
- `bd create` **accepts flags that never come back** — `-e`/`--estimate`, `--due`, `--skills`,
  `-a`/`--assignee` have no key in `bd show --json` — and `bd dep add` reports `✓ Added N dependencies` and
  proves nothing. Read every write back; `bead-create` and `bead-read` own which flags survive.
- The beads syntax lives in exactly one place per concern — `bead-tower` the architecture, `bead-read` the
  reads, `bead-create` the rows and edges, `bead-comment` the writing on a ticket, `bead-lease` the lease,
  `bead-never-close` the worker rule, `bead-finish` the three ways a ticket ends. An agent file that repeats
  a command out of one of them is the copy that goes stale: `bead-read` was sending agents to read a level
  off the gate's blockers long after only the review blocked a gate.
- **`gate` is a native beads type** — no `types.custom`, nothing to register; `bd list --include-gates` names
  it and a gate is never claimable, which is the whole reason a checkpoint cannot be grabbed by a worker.
  `bd create --help`'s type list omits it and is incomplete; trust `bd list --help` and `bd types`.
  **`failed-agent` is the one custom setting**, a per-database status `bead-initialize` registers with
  `bd config set status.custom "failed-agent:frozen"`, so an older tower needs that line run in it.
- **A ticket still wearing `unwired` does not exist to the loop**, on either side of the frontier, and only
  `plan-dependencies` strips it — one at a time, after every edge is read back in both directions. A tower
  mid-rewire is invisible on purpose, so nothing runs beside the work of wiring it.
- **A gate is never unclaimed.** It is claimed by status and never assigned, so `bd unclaim` fails on one
  (`issue <gate> is not assigned`) and leaves it `in_progress`, which the ready-gate listing cannot see —
  stuck for good. A gate goes back to `open` by a status write.
- The worker's tower is a **literal in its prompt**, and `bd where` is what proves it; when `bd` answers a
  different database the remedy is `-C '<tower>'` on every beads command, never a `cd` into someone else's
  tower.
- Every worker puts **one report on its own ticket before it stops**, through `bead-comment` — the final
  message dies with the session, so a worker that stops without one leaves the next reader nothing but the
  diff.
- `bd ready` is not atomic — always `bd ready --claim`, or two loops steal the ticket.
- A gate never appears in `bd ready`; it is claimed by status, moved to `in_progress` by the loop itself,
  guarded by `--if-status open`.
- Every id comes from `create-gate.sh` / `create-task.sh`; a bare `bd create` mints a flat id that reaches no
  gate.
- `sf` refuses to run from outside the factory root — including `sf hook stop`, which is why a tower outside
  the factory is not a state the system supports (and why such a worker leaves no log line at all).
- `SF_POLL_S` must divide 60, or the loop refuses to start; the waiting-line cadence is `60 / SF_POLL_S`.
- `SF_MAX_TICKETS` counts tickets the Stop hook **closed** this run (the `closes` file), not ticks.
  **Known gap, not fixed:** `review` and `lead` have no Stop hook and end their own tickets through
  `bead-finish`, so their closes never reach that file and a run with the limit set will not reach it on
  those two.
- **`review` files tickets, it does not spawn fixers.** One finding, one `plan-task`, one row — then one
  `plan-dependencies` over the whole set with the review's own ticket named as the last thing in the line.
  The review then **unclaims itself** rather than waiting: beads holds it off the frontier while the fixes
  run and puts it back when the last one closes. A session that polls is a session that dies with the loop.
- **The lead sends trouble back to the review, not to a person.** It reopens the gate's review ticket,
  comments the findings on it, and releases the gate; the review files the fixes and the chain runs itself.
  It spawns nothing and files nothing, and it merges past open **nits** — the review never files a ticket
  for one, so a gate that waited on a nit would wait forever.
- The overseer is **blocked from nothing and gated on permission**: full tools, `sf` allowed, no
  `--disallowedTools` flag — what stops it is the ask-first rule in its own agent file, never a tool list. The
  harness permission prompt is the backstop under that rule.

### Rules that break the system when broken

- **Workers run unattended** — the loop spawns them with no human in the session, so a plan agent must never
  stall the pipeline with a question a worker could have answered itself, and nothing in a worker's world is
  sandboxed: only run the loop on a tower you intend it to write into.
- **Always `bd ready --claim`**, never a bare `bd ready` — it is not atomic and two loops steal the ticket.
- **Never dispatch on a guess** (zero or two dispatching labels → left claimed, never a chosen worker), and
  **never invent a branch** (no `branch` on the owning gate → left claimed). Left claimed is deliberate: the
  lease parks the unworkable ticket off the frontier instead of the loop spinning on it.
- **Never work two tickets on one branch at a time.** The `blocks` chain is the only thing preventing it, and
  the loop does not check. Keep one feature's tasks in a single linked line.
- **Nobody but the Stop hook closes a worker's task, and no worker closes its own** — a ticket already closed
  makes the hook exit before it commits, so the work never lands. `review` and `lead` have no hook and end
  their own tickets through `bead-finish`; only a human closes a gate, unless its level's flag is on.
- **A worker agent that does not register its own `hooks:` block is a worker that never finishes** — it
  commits nothing, pushes nothing, opens no PR, and leaves its ticket claimed, silently.
- **`plan-dependencies` writes every `blocks` edge and strips every `unwired`, and nothing else does.** No
  planner writes an edge and no planner releases a ticket; a ticket released around a hole is a ticket the
  loop meets mid-wire.
- **The lead agent merges through the forge** — `gh pr merge` / `glab mr merge` — never a local `git merge`
  into the target.
- **The `AGENT` map is the only label→agent binding**, and `lead` is the one worker no label reaches: a gate
  carries no *dispatching* label, and `unwired` is the only one it ever wears.
- **No `parent-child` edge and no `--parent`, anywhere.** The tower is `blocks` edges only.
- **An agent file carries the instructions; a skill carries the beads commands.** No `bd` invocation, flag
  or JSON key may appear in `.claude/agents/` — an agent says what it must do and reaches beads only through
  a skill named in its own `skills:` frontmatter. The one exception is a remedy the overseer prints for a
  human to run, which is its output and not its toolset. An agent typing a `bd` flag from memory is an agent
  running the wrong one.
