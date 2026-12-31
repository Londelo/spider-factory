#!/usr/bin/env bats

load ../helpers

# bd answers two shapes: the array that proves a database exists, and the export the whole picture is
# drawn from. One stub dispatches on its argv; the export comes from a fixture the test writes.
setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    mkdir -p "$SF_SCRATCH/bin"
    cat >"$SF_SCRATCH/bin/bd" <<EOS
#!/usr/bin/env bash
case "\$1" in
    list) printf '%s\n' '[]' ;;
    ready) cat "$SF_STUB_FIXTURES/ready.out" ;;
    *) cat "$SF_STUB_FIXTURES/export.out" ;;
esac
EOS
    chmod +x "$SF_SCRATCH/bin/bd"
    PATH="$SF_SCRATCH/bin:$PATH"
    export PATH
    mkdir -p "$SF_STUB_FIXTURES"
    sf_quiet_logs
}

teardown() {
    cd /
    rm -rf "$SF_SCRATCH"
}

seedExport() {
    printf '%s\n' "$1" >"$SF_STUB_FIXTURES/export.out"
}

seedReady() {
    printf '%s\n' "$1" >"$SF_STUB_FIXTURES/ready.out"
}

oneTower='[
 {"id":"foobar-epic-a7f3c9-0","status":"open","title":"The record box","issue_type":"gate","labels":["epic-review"],"created_at":"2026-01-01T00:00:00Z","dependencies":[{"type":"blocks","depends_on_id":"foobar-task-a7f3c9-0.2"}]},
 {"id":"foobar-task-a7f3c9-0.1","status":"closed","title":"Epic start","issue_type":"task","labels":["bypass"],"created_at":"2026-01-01T00:00:00Z","closed_at":"2026-01-02T00:00:00Z","dependencies":[]},
 {"id":"foobar-task-a7f3c9-0.2","status":"open","title":"The e2e suite","issue_type":"task","labels":["epic-e2e-test"],"created_at":"2026-01-01T00:00:00Z","dependencies":[{"type":"blocks","depends_on_id":"foobar-task-a7f3c9-0.1"}]}
]'

@test "tower draws one tree, every ticket after the one it waits on and the gate last" {
    seedExport "$oneTower"
    seedReady '[{"id":"foobar-task-a7f3c9-0.2"}]'
    cd "$SF_SCRATCH"
    run bash "$CLI_ROOT/src/tower/index.sh"
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "1 towers  3 tickets" ]
    [ "${lines[1]}" = "── a7f3c9  3 tickets  1 closed  0 running  1 ready  1 waiting" ]
    [ "${lines[2]}" = "   3 foobar-epic-a7f3c9-0   · gate:epic      -  The record box" ]
    [ "${lines[3]}" = "   1 └─ foobar-task-a7f3c9-0.1 ✓ bypass         2026-01-02  Epic start" ]
    [ "${lines[4]}" = "   2    └─ foobar-task-a7f3c9-0.2 ◆ epic-e2e-test  -  The e2e suite" ]
}

@test "tower counts a finished epic instead of drawing it, until --all" {
    seedExport '[
 {"id":"foobar-epic-a7f3c9-0","status":"closed","title":"The record box","issue_type":"gate","labels":[],"created_at":"2026-01-01T00:00:00Z","closed_at":"2026-01-02T00:00:00Z","dependencies":[]}
]'
    seedReady '[]'
    cd "$SF_SCRATCH"
    run bash "$CLI_ROOT/src/tower/index.sh"
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "0 towers  0 tickets  1 complete hidden (--all)" ]
    [ "${#lines[@]}" -eq 1 ]
}

@test "tower --all draws the finished epic the default view counts and hides" {
    seedExport '[
 {"id":"foobar-epic-a7f3c9-0","status":"closed","title":"The record box","issue_type":"gate","labels":[],"created_at":"2026-01-01T00:00:00Z","closed_at":"2026-01-02T00:00:00Z","dependencies":[]}
]'
    seedReady '[]'
    cd "$SF_SCRATCH"
    run bash "$CLI_ROOT/src/tower/index.sh" --all
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "1 towers  1 tickets" ]
    [ "${lines[1]}" = "── a7f3c9  1 tickets  1 closed  0 running  0 ready  0 waiting" ]
    [ "${lines[2]}" = "   1 foobar-epic-a7f3c9-0 ✓ gate:epic      2026-01-02  The record box" ]
}

@test "tower counts an id that names no tower and lists it last, unnumbered, under its own heading" {
    seedExport '[
 {"id":"foobar-epic-a7f3c9-0","status":"open","title":"The record box","issue_type":"gate","labels":[],"created_at":"2026-01-01T00:00:00Z","dependencies":[]},
 {"id":"foobar-3f9a","status":"open","title":"A bare create","issue_type":"task","labels":["backend-logic"],"created_at":"2026-01-01T00:00:00Z","dependencies":[]}
]'
    seedReady '[]'
    cd "$SF_SCRATCH"
    run bash "$CLI_ROOT/src/tower/index.sh"
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "1 towers  2 tickets  1 unfiled" ]
    [ "${lines[3]}" = "── unfiled  ids that do not read <repo>-<kind>-<uuid>-<hierarchy>" ]
    [ "${lines[4]}" = "   -     foobar-3f9a          · backend-logic  -  A bare create" ]
}

@test "tower refuses to draw when the export carries edges it cannot read" {
    seedExport '[{"id":"foobar-epic-a7f3c9-0","status":"open","title":"The record box","issue_type":"gate","labels":[],"created_at":"2026-01-01T00:00:00Z","dependency_count":2}]'
    seedReady '[]'
    cd "$SF_SCRATCH"
    run bash "$CLI_ROOT/src/tower/index.sh"
    [ "$status" -eq 1 ]
    [ "$output" = "tower: the blocks edges would not read out of bd export — the picture would draw in creation order and look right" ]
}