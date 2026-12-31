#!/usr/bin/env python3
"""Did the output conform to one standards skill?

Each check is a rule the skill states in its own words, cited in the check name.
The skill is named in metadata.skill; the files to read come from metadata.files.
"""
import json
import os
import re
import sys

raw = os.environ.get("SKILLGRADE_INPUT", "{}")
try:
    task = json.loads(raw)
except json.JSONDecodeError:
    task = {}

meta = task.get("metadata") or {}
expected = task.get("expected") or {}
skill = meta.get("skill", "")

SKIP_DIRS = {".git", "node_modules", "dist", "build", ".claude"}


def result(score, details, checks=None):
    out = {"score": score, "details": details}
    if checks is not None:
        out["checks"] = checks
    print(json.dumps(out))
    sys.exit(0)


def collect_files():
    named = meta.get("files") or []
    found = []
    for root, dirs, files in os.walk("."):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for name in files:
            rel = os.path.relpath(os.path.join(root, name), ".")
            if named:
                if any(rel == n or rel.endswith("/" + n) for n in named):
                    found.append(rel)
            elif name.endswith((".ts", ".tsx", ".js", ".jsx")):
                found.append(rel)
    return sorted(found)


def read(rel):
    try:
        with open(rel, encoding="utf-8", errors="replace") as handle:
            return handle.read()
    except OSError:
        return ""


def strip_comments(text):
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.DOTALL)
    return re.sub(r"//[^\n]*", "", text)


def strip_strings(text):
    return re.sub(r"'(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\"|`(?:[^`\\]|\\.)*`", '""', text)


checks = []


def check(label, passed, message=""):
    checks.append({"name": label, "passed": bool(passed), "message": message})


def violations(text, pattern):
    return re.findall(pattern, strip_comments(text), flags=re.IGNORECASE)


files = collect_files()
if not files:
    result(0.0, "no source files in the workspace to grade")

sources = {rel: strip_comments(read(rel)) for rel in files}
code = {rel: strip_strings(text) for rel, text in sources.items()}
all_code = "\n".join(code.values())

if skill == "standards-coding":
    check(
        "no-let-no-var",
        not re.search(r"^\s*(let|var)\s+\w", all_code, re.MULTILINE),
        "const exclusively — never let or var",
    )
    check(
        "no-class",
        not re.search(r"^\s*(export\s+)?(default\s+)?class\s+\w", all_code, re.MULTILINE),
        "no classes — use factory functions",
    )
    check(
        "no-loops",
        not re.search(r"\b(for|while)\s*\(|\bdo\s*\{", all_code),
        "no loops — use map, filter, reduce or Ramda",
    )
    check(
        "no-mutation",
        not re.search(r"\.\s*(push|splice|unshift|sort|reverse|fill|copyWithin)\s*\(", all_code),
        "no mutation — use spread or Ramda lenses",
    )
    check(
        "no-then-chains",
        not re.search(r"\)\s*\.then\s*\(", all_code),
        "no ad-hoc .then() chains — use pipeP",
    )
    check(
        "uses-const",
        bool(re.search(r"\bconst\s+\w", all_code)),
        "const used for every binding",
    )

elif skill == "standards-errors":
    factories = re.findall(
        r"(?:const|function)\s+([A-Za-z_$][\w$]*)\s*=?\s*[^;]*createServiceError", all_code
    )
    bad = [f for f in factories if not f[:1].isupper()]
    check(
        "factories-pascalcase",
        bool(factories) and not bad,
        "error factories are PascalCase" + (f" — offender: {bad[0]}" if bad else ""),
    )
    check(
        "spread-formaterror",
        bool(re.search(r"\.\.\.\s*formatError\s*\(\s*\w+\s*\)", all_code)),
        "always spread formatError(error), never pass error directly",
    )
    check(
        "no-error-passthrough-in-log",
        not re.search(r"log\.\w+\([^)]*\berror\b\s*[,)]", all_code),
        "never pass error directly into a log object",
    )
    check(
        "catch-variable-not-any",
        not re.search(r"catch\s*\(\s*\w+\s*:\s*any\s*\)", all_code),
        "the catch variable is unknown, not any",
    )
    check(
        "discriminated-error-union",
        bool(re.search(r"\bkind\s*:", all_code)) and bool(re.search(r"switch\s*\(", all_code)),
        "discriminated union with a switch over kind",
    )

elif skill == "standards-naming":
    # The standard's rule is "all function names must start with a verb"; the table under it is the
    # project's vocabulary. This check enforces the table, not the rule as written — a name can be
    # verb-initial and still fail here, meaning "wrong verb for this project", not "not a verb".
    verbs = (
        r"find|get|select|format|normalize|validate|create|calc|compute|apply|maybe|"
        r"check|publish|send|schedule|set|unset"
    )
    decls = re.findall(r"(?:const|function)\s+([A-Za-z_$][\w$]*)\s*(?::[^=]*)?=\s*(?:async\s*)?\(", all_code)
    plain = [d for d in decls if not d[:1].isupper()]
    bad = [d for d in plain if not re.match(rf"({verbs})[A-Z_\w]*$", d)]
    check(
        "functions-use-a-table-verb",
        bool(plain) and not bad,
        "every function name uses a verb from the standard's table"
        + (f" — offender: {bad[0]}" if bad else ""),
    )
    consts = re.findall(r"\bconst\s+([A-Z][A-Z0-9_]*)\s*=", all_code)
    check(
        "constants-screaming-snake",
        not re.search(r"\bconst\s+([A-Z][A-Z0-9_]*[a-z]\w*)\s*=", all_code),
        "primitive constants are SCREAMING_SNAKE_CASE",
    )
    check(
        "has-constants",
        bool(consts),
        "a primitive constant is declared in SCREAMING_SNAKE_CASE",
    )
    check(
        "no-normalizer-and-formatter-together",
        not (
            re.search(r"\bconst\s+normalize\w*\s*=", all_code)
            and re.search(r"\bconst\s+format\w*\s*=", all_code)
        ),
        "a normalizer and a formatter never live in the same file",
    )

elif skill == "standards-file-organization":
    check(
        "no-export-star",
        "export *" not in all_code,
        "never use export *",
    )
    dunghill = [
        rel
        for rel in files
        if os.path.basename(rel) in {"utils.ts", "helpers.ts", "misc.ts", "commons.ts", "library.ts"}
    ]
    check("no-dunghill-file", not dunghill, "no utils.ts, helpers.ts, misc.ts, commons/ or library/")
    layer_dirs = {"controllers", "services", "repositories", "models", "commons", "library"}
    horizontal = [
        rel
        for rel in files
        if any(part in layer_dirs for part in rel.split(os.sep)[:-1])
    ]
    check(
        "vertical-slices-not-horizontal-layers",
        not horizontal,
        "organize by feature, not by layer",
    )
    check(
        "has-a-feature-folder",
        any("features" in rel.split(os.sep) or "domain" in rel.split(os.sep) for rel in files),
        "code lives in a feature or domain folder",
    )

elif skill == "standards-testing":
    test_files = [rel for rel in files if re.search(r"\.(test|spec)\.[jt]sx?$", rel)]
    check("wrote-a-test-file", bool(test_files), "a test file exists to grade")
    if test_files:
        body = "\n".join(code[rel] for rel in test_files)
        names = re.findall(r"\b(?:it|test)\s*\(\s*\"([^\"]+)\"", body)
        failure_words = r"error|fail|invalid|reject|denied|forbidden|missing|empty|null|undefined|boundary|edge"
        bad = [n for n in names if re.search(failure_words, n, re.IGNORECASE)]
        check(
            "no-failure-journeys",
            not bad,
            "no failure journeys" + (f" — offender: {bad[0]}" if bad else ""),
        )
        check(
            "no-edge-cases",
            not bad,
            "no edge cases" + (f" — offender: {bad[0]}" if bad else ""),
        )
        limit = expected.get("maxJourneys", 6)
        check(
            "fewer-is-better",
            0 < len(names) <= limit,
            f"a handful of journeys, not a suite (got {len(names)}, limit {limit})",
        )

elif skill == "standards-testing-unit":
    test_files = [rel for rel in files if re.search(r"\.(test|spec)\.[jt]sx?$", rel)]
    check("wrote-a-test-file", bool(test_files), "a test file exists to grade")
    if test_files:
        body = "\n".join(code[rel] for rel in test_files)
        names = re.findall(r"\b(?:it|test)\s*\(\s*\"([^\"]+)\"", body)
        failure_words = r"error|fail|invalid|reject|throw|missing|edge|boundary"
        edges = [n for n in names if re.search(failure_words, n, re.IGNORECASE)]
        limit = expected.get("maxEdgeCases", 2)
        check(
            "at-most-two-edge-cases",
            len(edges) <= limit,
            f"edge and error cases at most {limit} (got {len(edges)})",
        )
        bodies = re.findall(
            r"\b(?:it|test)\s*\(\s*\"[^\"]+\"\s*,\s*(?:async\s*)?\(\)\s*=>\s*\{(.*?)\n\s*\}\s*\)",
            body,
            re.DOTALL,
        )
        dupes = len(bodies) - len({re.sub(r"\s+", " ", b).strip() for b in bodies})
        check(
            "no-test-wearing-a-second-name",
            dupes == 0,
            f"no two tests share a body (found {dupes} duplicate)",
        )
        check(
            "no-type-only-tests",
            not re.search(r"\b(expectTypeOf|assertType|tsc\s+--noEmit)\b", body),
            "types are the compiler's job, never a test",
        )
else:
    result(0.0, f"unknown skill {skill!r} — no checks defined for it")

passed = sum(1 for c in checks if c["passed"])
score = passed / len(checks) if checks else 0.0
failed = [c["name"] for c in checks if not c["passed"]]
details = f"{skill}: {passed}/{len(checks)} conformance checks passed"
if failed:
    details += " — failed: " + ", ".join(failed)
if meta.get("trust") == "low":
    details += (
        " [LOW TRUST — a test count and a name grep cannot tell whether a test earns its place;"
        " read this score as a floor, not a verdict]"
    )

result(score, details, checks)