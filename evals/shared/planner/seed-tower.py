#!/usr/bin/env python3
"""Build one planner's starting state in a fresh beads database in the current directory."""
import json
import os
import subprocess
import sys

def bd(*args, check=True):
    proc = subprocess.run(["bd", *args], capture_output=True, text=True)
    if check and proc.returncode != 0:
        raise SystemExit(f"bd {' '.join(args)} failed: {(proc.stderr or proc.stdout).strip()}")
    return proc.stdout


def title_of(row):
    return row.get("role", row["id"]).replace("-", " ")


def create(row, labels, status="open", metadata=None):
    cmd = ["create", title_of(row), "-t", row["type"], "--id", row["id"], "--silent"]
    if labels:
        cmd += ["-l", ",".join(labels)]
    if metadata:
        cmd += ["--metadata", json.dumps(metadata)]
    bd(*cmd)
    if status != "open":
        bd("update", row["id"], "--status", status)


def close_bottom_up(ids, blockers, already_closed=()):
    closed = set(already_closed)
    remaining = set(ids)
    while remaining:
        ready = [i for i in sorted(remaining) if blockers.get(i, set()) <= closed]
        if not ready:
            raise SystemExit("cannot close, a cycle holds: " + " ".join(sorted(remaining)))
        for issue in ready:
            bd("update", issue, "--status", "closed")
            closed.add(issue)
            remaining.discard(issue)


def snapshot():
    rows = json.loads(bd("list", "--all", "--include-gates", "--limit", "0", "--json"))
    edges = sorted(
        (d["issue_id"], d["depends_on_id"])
        for row in rows
        for d in (row.get("dependencies") or [])
    )
    state = {
        "rows": {r["id"]: {"status": r["status"], "labels": r.get("labels") or []} for r in rows},
        "edges": [list(e) for e in edges],
    }
    with open(".seed-snapshot.json", "w", encoding="utf-8") as handle:
        json.dump(state, handle, indent=2)
    return state


def main():
    if len(sys.argv) != 3:
        raise SystemExit("usage: seed-tower.py <planner> <golden-tower.json>")
    planner, golden_path = sys.argv[1], sys.argv[2]

    with open(golden_path, encoding="utf-8") as handle:
        golden = json.load(handle)

    bd("init", "--prefix", golden["repo"], "--skip-agents", "--skip-hooks", "--non-interactive", "-q")

    foreign = golden["foreign"]
    foreign_ids = {r["id"] for r in foreign["rows"]}
    for row in foreign["rows"]:
        create(row, row.get("labels") or [], status="closed")
    for edge in foreign["edges"]:
        bd("dep", "add", edge["from"], edge["to"])

    rows, edges = slice_for(planner, golden)

    held = planner == "plan-dependencies"
    for row in rows:
        labels = list(row.get("labels") or [])
        if held and "unwired" not in labels:
            labels.append("unwired")
        metadata = {"branch": row["branch"]} if row.get("branch") else None
        create(row, labels, status="open", metadata=metadata)

    for edge in edges:
        bd("dep", "add", edge["from"], edge["to"])

    if planner == "plan-task":
        blockers = {}
        for edge in edges:
            blockers.setdefault(edge["from"], set()).add(edge["to"])
        close_bottom_up([r["id"] for r in rows], blockers, foreign_ids)

    state = snapshot()
    print(f"seeded {planner}: {len(state['rows'])} rows, {len(state['edges'])} edges")


def slice_for(planner, golden):
    rows = golden["rows"]
    edges = golden["edges"]

    if planner == "plan-epic":
        return [], []

    if planner == "plan-feature":
        kept = {r["id"] for r in rows if r["role"] in ("epic-gate", "epic-start", "epic-e2e", "epic-review")}
        foreign = {r["id"] for r in golden["foreign"]["rows"]}
        return (
            [r for r in rows if r["id"] in kept],
            [e for e in edges if e["from"] in kept | foreign and e["to"] in kept | foreign],
        )

    if planner == "plan-task":
        dropped = {r["id"] for r in rows if r["role"] == "worker" and r.get("feature") == 2}
        kept = {r["id"] for r in rows if r["id"] not in dropped}
        splice = {"from": "pantry-task-6f2c280ab775-2.8", "to": "pantry-task-6f2c280ab775-2.1"}
        standing = kept | {r["id"] for r in golden["foreign"]["rows"]}
        return (
            [r for r in rows if r["id"] in kept],
            [e for e in edges if e["from"] in standing and e["to"] in standing] + [splice],
        )

    if planner == "plan-dependencies":
        return rows, []

    raise SystemExit(f"unknown planner {planner}")


if __name__ == "__main__":
    main()