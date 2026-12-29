#!/usr/bin/env bats

load ../helpers

# bd answers three shapes: the config listing that names the prefix, the array that proves a database
# exists, and the row listing the numbers already taken under the gate. One stub dispatches on its argv.
setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    mkdir -p "$SF_SCRATCH/bin"
    cat >"$SF_SCRATCH/bin/bd" <<EOS
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$SF_STUB_LOG/bd.argv"
case "\$1" in
    list) printf '%s\n' "\$(cat "$SF_STUB_FIXTURES/list.out" 2>/dev/null)" ;;
    config) printf '%s\n' "\$(cat "$SF_STUB_FIXTURES/config.out" 2>/dev/null)" ;;
    *) printf '%s\n' "\$(cat "$SF_STUB_FIXTURES/show.out" 2>/dev/null)" ;;
esac
[[ -f "$SF_STUB_FIXTURES/bd.exit" ]] && exit "\$(cat "$SF_STUB_FIXTURES/bd.exit")"
exit 0
EOS
    chmod +x "$SF_SCRATCH/bin/bd"
    PATH="$SF_SCRATCH/bin:$PATH"
    export PATH
    mkdir -p "$SF_STUB_FIXTURES"
    printf 'issue_prefix = foobar\n' >"$SF_STUB_FIXTURES/config.out"
    printf '[]\n' >"$SF_STUB_FIXTURES/list.out"
    printf '[]\n' >"$SF_STUB_FIXTURES/show.out"
    sf_quiet_logs
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

seedBd() {
    printf '%s\n' "$1" >"$SF_STUB_FIXTURES/$2.out"
}

@test "create-task takes the uuid off the gate and opens the first number under it" {
    seedBd '{"id":"foobar-feature-a7f3c9-1","issue_type":"gate"}' show
    run bash "$CLI_ROOT/src/create-beads/create-task.sh" foobar foobar-feature-a7f3c9-1
    [ "$status" -eq 0 ]
    [ "$output" = "foobar-task-a7f3c9-1.1" ]
}

@test "create-task counts the numbers already taken under that gate and hands back the next" {
    seedBd '{"id":"foobar-feature-a7f3c9-1","issue_type":"gate"}' show
    seedBd '[{"id":"foobar-task-a7f3c9-1.1","issue_type":"task"},{"id":"foobar-task-a7f3c9-1.2","issue_type":"task"},{"id":"foobar-task-a7f3c9-2.9","issue_type":"task"}]' list
    run bash "$CLI_ROOT/src/create-beads/create-task.sh" foobar foobar-feature-a7f3c9-1
    [ "$status" -eq 0 ]
    [ "$output" = "foobar-task-a7f3c9-1.3" ]
}

@test "create-task refuses a third argument, whose number would name a role the graph does not" {
    run bash "$CLI_ROOT/src/create-beads/create-task.sh" foobar foobar-feature-a7f3c9-1 2
    [ "$status" -eq 1 ]
    [ "$output" = "create-task: 2 is a third argument and there are two: a repo and a gate. The number this prints names no role — the blocks graph says what runs when" ]
}

@test "create-task refuses a gate that is no row in this database" {
    seedBd '[]' show
    run bash "$CLI_ROOT/src/create-beads/create-task.sh" foobar foobar-feature-a7f3c9-1
    [ "$status" -eq 1 ]
    [ "$output" = "create-task: 'foobar-feature-a7f3c9-1' is not a ticket in this database — create the gate first, or check the id" ]
}