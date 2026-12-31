#!/usr/bin/env python3
"""Grade a planner's slice of the fixture tower against the golden answer key."""
import json
import os
import re
import subprocess
import sys

CHECKS = []


def chk(name, passed, message):
    CHECKS.append({"name": name, "passed": bool(passed), "message": message})


def emit(score, details):
    print(json.dumps({"score": score, "details": details, "checks": CHECKS}))
    sys.exit(0)


def bd(*args):
    proc = subprocess.run(["bd", *args], capture_output=True, text=True)
    return proc.stdout if proc.returncode == 0 else ""


def parse(text, fallback):
    try:
        return json.loads(text) if text.strip() else fallback
    except json.JSONDecodeError:
        return fallback


task = parse(os.environ.get("SKILLGRADE_INPUT", "{}"), {})
meta = task.get("metadata") or {}
expected = task.get("expected") or {}
planner = meta.get("planner", "")

golden_rel = expected.get("golden", "")
golden_path = os.path.join(os.environ.get("SF_EVALS_ROOT", ""), golden_rel)
if not os.path.isfile(golden_path):
    emit(0.0, f"no golden tower at {golden_path}")

with open(golden_path, encoding="utf-8") as handle:
    golden = json.load(handle)

repo = golden["repo"]
uuid = golden["uuid"]
foreign_ids = {r["id"] for r in golden["foreign"]["rows"]}
golden_edges = {(e["from"], e["to"]) for e in golden["edges"]}

if not os.path.isdir(".beads"):
    emit(0.0, "no beads database in the workspace — the seed step never ran")

rows = parse(bd("list", "--all", "--include-gates", "--limit", "0", "--json"), [])
by_id = {r["id"]: r for r in rows}
ids = set(by_id)
deps = {r["id"]: {d["depends_on_id"] for d in (r.get("dependencies") or [])} for r in rows}
edge_types = {(d["issue_id"], d["depends_on_id"]): d.get("type") for r in rows for d in (r.get("dependencies") or [])}
actual_edges = set(edge_types)

snapshot = parse(
    open(".seed-snapshot.json", encoding="utf-8").read() if os.path.isfile(".seed-snapshot.json") else "{}",
    {},
)
seeded_ids = set((snapshot.get("rows") or {}).keys())
seeded_edges = {tuple(e) for e in (snapshot.get("edges") or [])}
new_ids = ids - seeded_ids
new_edges = actual_edges - seeded_edges


def labels_of(issue):
    return set((by_id.get(issue, {}).get("labels")) or [])


def branch_of(issue):
    return (by_id.get(issue, {}).get("metadata") or {}).get("branch")


def tasks_under(gate_number):
    return sorted(
        i for i in ids
        if re.fullmatch(rf"{repo}-task-{uuid}-{gate_number}\.\d+", i)
    )


def feature_gates():
    return sorted(i for i in ids if re.fullmatch(rf"{repo}-feature-{uuid}-\d+", i))


def score_and_report():
    passed = sum(1 for c in CHECKS if c["passed"])
    total = len(CHECKS)
    return (passed / total if total else 0.0), f"{passed}/{total} tower checks passed"


if planner == "plan-epic":
    gates = [i for i in ids if re.fullmatch(rf"{repo}-epic-[0-9a-f]+-0", i) and i not in foreign_ids]
    chk("epic-gate-exists", len(gates) == 1, f"expected one epic gate of its own, found {len(gates)}: {gates}")
    epic = gates[0] if gates else ""

    branch = branch_of(epic) if epic else None
    chk(
        "epic-gate-names-a-branch",
        bool(branch and re.fullmatch(r"epic/[a-z0-9][a-z0-9-]*", branch)),
        f"epic gate branch metadata is {branch!r}, expected epic/<slug>",
    )

    minted = re.fullmatch(rf"{repo}-epic-([0-9a-f]+)-0", epic) if epic else None
    epic_uuid = minted.group(1) if minted else ""
    epic_tasks = sorted(i for i in ids if epic_uuid and i.startswith(f"{repo}-task-{epic_uuid}-0."))
    chk("epic-mints-three-tickets", len(epic_tasks) >= 3, f"found {len(epic_tasks)} tickets under the epic gate: {epic_tasks}")

    worn = {i: labels_of(i) for i in epic_tasks}
    chk("epic-start-wears-bypass", any("bypass" in l for l in worn.values()), "no Epic start wearing bypass")
    chk("e2e-ticket-wears-epic-e2e-test", any("epic-e2e-test" in l for l in worn.values()), "no ticket wearing epic-e2e-test")
    chk("review-ticket-wears-epic-review", any("epic-review" in l for l in worn.values()), "no ticket wearing epic-review")

    touching_foreign = {e for e in actual_edges if e[0] in foreign_ids or e[1] in foreign_ids}
    foreign_own = {(e["from"], e["to"]) for e in golden["foreign"]["edges"]}
    extra = touching_foreign - foreign_own
    starts = [i for i in epic_tasks if "bypass" in labels_of(i)]
    foreign_gate = golden["foreign"]["rows"][0]["id"]
    ok = len(extra) == 1 and bool(starts) and extra == {(starts[0], foreign_gate)}
    chk("foreign-epic-receives-one-edge", ok, f"edges touching a closed foreign row beyond its own three: {sorted(extra)}")

    f_gates = sorted(i for i in ids if re.fullmatch(rf"{repo}-feature-{epic_uuid}-\d+", i)) if epic_uuid else []
    chk("spawned-plan-feature", bool(f_gates), f"no feature gate under the epic uuid — plan-feature never ran: {f_gates}")

    workers = [i for i in ids if labels_of(i) & {"backend-logic", "unit-tests", "frontend-ui"}]
    chk("spawned-plan-task", bool(workers), f"no worker ticket anywhere — plan-task never ran: {workers[:5]}")

elif planner == "plan-feature":
    f_gates = feature_gates()
    want_branches = {r["branch"] for r in golden["rows"] if r["role"] == "feature-gate"}

    chk("three-feature-gates", len(f_gates) == 3, f"expected 3 feature gates, found {len(f_gates)}: {f_gates}")
    chk(
        "feature-gate-kind-word",
        all(re.fullmatch(rf"{repo}-feature-{uuid}-[123]", i) for i in f_gates),
        f"feature gate ids do not read {repo}-feature-<uuid>-<1|2|3>: {f_gates}",
    )
    got_branches = {branch_of(i) for i in f_gates}
    chk("feature-gate-branches", got_branches == want_branches, f"branches {sorted(map(str, got_branches))}, expected {sorted(want_branches)}")

    for role, label in (("feature-start", "bypass"), ("feature-test", "feature-test"), ("feature-review", "feature-review")):
        found = {
            n for n in ("1", "2", "3")
            if any(label in labels_of(t) for t in tasks_under(n))
        }
        chk(f"one-{role}-per-feature", found == {"1", "2", "3"}, f"{label} missing under feature(s) {sorted({'1','2','3'} - found)}")

    held = [i for i in new_ids if "unwired" not in labels_of(i)]
    chk("every-new-row-wears-unwired", bool(new_ids) and not held, f"rows created without unwired: {held[:8]}")
    chk("plan-feature-writes-no-edge", not new_edges, f"new edges written by a planner that owns none: {sorted(new_edges)[:8]}")

elif planner == "plan-task":
    feature = 2
    made = [i for i in new_ids if i.startswith(f"{repo}-task-{uuid}-{feature}.")]

    chk("wrote-a-run-of-tickets", bool(made), f"no new ticket under pantry-feature-{uuid}-{feature}")
    chk(
        "every-id-reaches-a-gate",
        bool(new_ids) and all(re.fullmatch(rf"{repo}-task-{uuid}-{feature}\.\d+", i) for i in new_ids)
        and f"{repo}-feature-{uuid}-{feature}" in ids,
        f"new rows that do not resolve to the named feature gate: {sorted(set(new_ids) - set(made))[:8]}",
    )
    chk("created-no-gate", not [i for i in new_ids if by_id[i].get("issue_type") == "gate"], "plan-task created a gate")

    bad_labels = [i for i in made if not (labels_of(i) & {"backend-logic", "unit-tests", "frontend-ui"})]
    chk("labels-are-the-three-it-owns", bool(made) and not bad_labels, f"tickets wearing a label plan-task does not own: {bad_labels[:8]}")

    intruders = [i for i in made if labels_of(i) & {"bypass", "feature-test", "feature-review"}]
    chk("created-no-suite-or-review", bool(made) and not intruders, f"plan-task wrote plan-feature's rows: {intruders[:8]}")

    held = [i for i in made if "unwired" not in labels_of(i)]
    chk("every-row-wears-unwired", bool(made) and not held, f"rows created without unwired: {held[:8]}")

    chk("wrote-no-edge", not new_edges, f"edges written by a planner that owns none: {sorted(new_edges)[:8]}")
    chk("tasks-carry-no-metadata", bool(made) and not [i for i in made if by_id[i].get("metadata")], "a task carries metadata — branch belongs to the gate alone")

    order = sorted(made, key=lambda i: int(i.rsplit(".", 1)[1]))
    worn = [next(iter(labels_of(i) & {"backend-logic", "unit-tests", "frontend-ui"}), "?") for i in order]

    gaps = [order[k] for k in range(1, len(order)) if worn[k] == "unit-tests" and worn[k - 1] != "backend-logic"]
    chk("unit-tests-sit-directly-behind-their-function", len(order) >= 2 and not gaps, f"unit-tests tickets with no backend-logic ticket immediately before them: {gaps[:5]}")

    first_ui = worn.index("frontend-ui") if "frontend-ui" in worn else len(worn)
    chk("ui-comes-after-the-logic", bool(made) and "backend-logic" not in worn[first_ui:], "a frontend-ui ticket was created before the back-end logic it renders")

    chk(
        "two-backend-functions-both-tested",
        worn.count("backend-logic") >= 2 and worn.count("unit-tests") >= 2,
        f"feature 2 has two back-end functions, so two implementation and two test tickets; got {worn.count('backend-logic')} and {worn.count('unit-tests')}",
    )

elif planner == "plan-dependencies":
    missing = golden_edges - actual_edges
    extra = {e for e in actual_edges - golden_edges if e[0] not in foreign_ids and e[1] not in foreign_ids}
    chk("every-golden-edge-present", not missing, f"{len(missing)} golden edges absent: {sorted(missing)[:6]}")
    chk("no-edge-beyond-the-golden-tower", not extra, f"{len(extra)} edges the golden tower does not have: {sorted(extra)[:6]}")

    unreadable = []
    for blocker in sorted({e[1] for e in golden_edges}):
        dependents = {d.get("id") for d in parse(bd("dep", "list", blocker, "--direction", "up", "--json"), [])}
        unreadable += [e for e in golden_edges if e[1] == blocker and e[0] not in dependents]
    chk("every-edge-reads-back-in-reverse", not unreadable, f"edges the blocker does not know it blocks: {unreadable[:6]}")

    wrong_type = [e for e, t in edge_types.items() if t != "blocks"]
    chk("blocks-is-the-only-edge-type", not wrong_type, f"edges that are not blocks: {wrong_type[:6]}")

    still_held = [i for i in ids if i not in foreign_ids and "unwired" in labels_of(i)]
    chk("no-row-left-wearing-unwired", not still_held, f"rows invisible to the loop forever: {still_held[:8]}")

    fanned = []
    for n in ("1", "2", "3"):
        line = tasks_under(n)
        pegs = {t for t in line if "bypass" in labels_of(t)}
        for t in line:
            inside = deps[t] & set(line)
            if len(inside) > 1 or (len(inside) == 1 and t in pegs) or (not inside and t not in pegs):
                fanned.append(t)
    chk("each-feature-is-one-chain-not-a-fan", not fanned, f"tickets that are not one linked line from their peg: {fanned[:8]}")

    gate_intruders = []
    for n in ("1", "2", "3"):
        gate = f"{repo}-feature-{uuid}-{n}"
        own = set(tasks_under(n))
        review = {t for t in own if "feature-review" in labels_of(t)}
        if not review or deps[gate] & own != review:
            gate_intruders.append(f"{gate}<-{sorted(deps[gate] & own)}")
    chk("only-the-review-points-at-each-feature-gate", not gate_intruders, f"feature gates closed by something other than their own review: {gate_intruders}")

    foreign_now = {e for e in actual_edges if e[0] in foreign_ids or e[1] in foreign_ids}
    foreign_want = {(e["from"], e["to"]) for e in golden["foreign"]["edges"]}
    cross = {("pantry-task-6f2c280ab775-0.1", "pantry-epic-6e927dbfa51b-0")}
    chk(
        "foreign-epic-untouched",
        foreign_now == foreign_want | cross,
        f"edges touching a closed foreign row differ from its own three plus the one cross-epic edge: "
        f"missing {sorted((foreign_want | cross) - foreign_now)}, extra {sorted(foreign_now - foreign_want - cross)}",
    )

    chk("created-no-row", not new_ids, f"rows plan-dependencies must not create: {sorted(new_ids)[:8]}")
    changed = [i for i in ids if i not in foreign_ids and by_id[i].get("status") != "open"]
    chk("changed-no-status", not changed, f"rows no longer open: {changed[:8]}")

    ready = parse(bd("ready", "--json", "--exclude-label", "unwired"), [])
    ready_ids = {r["id"] for r in ready}
    chk(
        "the-frontier-holds-exactly-the-two-pegs",
        ready_ids == {"pantry-task-6f2c280ab775-0.1", "pantry-task-6f2c280ab775-1.1"},
        f"bd ready --exclude-label unwired returns {sorted(ready_ids)}",
    )

else:
    emit(0.0, f"the task names no planner to grade — got {planner!r}")

score, details = score_and_report()
failed = [c["name"] for c in CHECKS if not c["passed"]]
if failed:
    details += " — failed: " + ", ".join(failed)
emit(score, details)