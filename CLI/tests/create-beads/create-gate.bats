#!/usr/bin/env bats

load ../helpers

# bd answers three shapes: the config listing that names the prefix, the array that proves a database
# exists, and the row listing the feature numbers are counted off. One stub dispatches on its argv.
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

@test "create-gate mints a fresh uuid at hierarchy 0 for a new tower" {
    run bash "$CLI_ROOT/src/create-beads/create-gate.sh" foobar
    [ "$status" -eq 0 ]
    [[ "$output" =~ ^foobar-epic-[0-9a-f]+-0$ ]]
}

@test "create-gate copies the epic's uuid and hands back the next free feature number" {
    seedBd '[{"id":"foobar-epic-a7f3c9-0","issue_type":"gate"},{"id":"foobar-feature-a7f3c9-1","issue_type":"gate"},{"id":"foobar-feature-a7f3c9-3","issue_type":"gate"},{"id":"foobar-task-a7f3c9-1.1","issue_type":"task"}]' list
    seedBd '{"id":"foobar-epic-a7f3c9-0","issue_type":"gate"}' show
    run bash "$CLI_ROOT/src/create-beads/create-gate.sh" foobar foobar-epic-a7f3c9-0
    [ "$status" -eq 0 ]
    [ "$output" = "foobar-feature-a7f3c9-4" ]
}

@test "create-gate refuses a feature gate as the gate above, which has no gates under it" {
    seedBd '{"id":"foobar-feature-a7f3c9-1","issue_type":"gate"}' show
    run bash "$CLI_ROOT/src/create-beads/create-gate.sh" foobar foobar-feature-a7f3c9-1
    [ "$status" -eq 1 ]
    [ "$output" = "create-gate: 'foobar-feature-a7f3c9-1' is a feature gate — a feature has no gates under it, only tasks; name the epic gate above it" ]
}

@test "create-gate refuses a repo that is not this database's issue prefix" {
    run bash "$CLI_ROOT/src/create-beads/create-gate.sh" coins_that_stack
    [ "$status" -eq 1 ]
    [ "$output" = "create-gate: 'coins_that_stack' is not this database's prefix — beads writes ids as 'foobar-…', so it would refuse every id this prints" ]
}