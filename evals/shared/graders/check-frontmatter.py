#!/usr/bin/env python3
"""Did the harness get a loadable agent file? Bad frontmatter or a missing skill means the
agent runs as the default template and never notices."""
import json
import os
import sys

import yaml

raw = os.environ.get("SKILLGRADE_INPUT", "{}")
try:
    task = json.loads(raw)
except json.JSONDecodeError:
    task = {}

meta = task.get("metadata") or {}
name = meta.get("agent", "")
factory = os.environ.get("SF_FACTORY_ROOT") or meta.get("factoryRoot", "")


def result(score, details, checks=None):
    out = {"score": score, "details": details}
    if checks is not None:
        out["checks"] = checks
    print(json.dumps(out))
    sys.exit(0)


if not name or not factory:
    result(0.0, "the task names no agent or no factory root")

path = os.path.join(factory, ".claude", "agents", f"{name}.md")
if not os.path.isfile(path):
    result(0.0, f"no agent file at .claude/agents/{name}.md")

with open(path, encoding="utf-8") as handle:
    text = handle.read()

if not text.startswith("---"):
    result(0.0, f"{name} has no frontmatter")

end = text.find("\n---", 3)
if end == -1:
    result(0.0, f"{name} frontmatter is never closed")

try:
    body = yaml.safe_load(text[3:end]) or {}
except yaml.YAMLError as exc:
    result(0.0, f"{name} frontmatter does not parse: {exc}")

checks = []


def check(label, passed):
    checks.append({"name": label, "passed": bool(passed)})


check("name-matches-file", body.get("name") == name)
check("has-description", bool(body.get("description")))

skills = body.get("skills") or []
missing = [s for s in skills if not os.path.isfile(os.path.join(factory, ".claude", "skills", s, "SKILL.md"))]
check("names-skills", not missing)

passed = sum(1 for c in checks if c["passed"])
score = passed / len(checks) if checks else 0.0
details = f"frontmatter checks {passed}/{len(checks)} passed"
if missing:
    details += " — missing skills: " + " ".join(missing)

result(score, details, checks)