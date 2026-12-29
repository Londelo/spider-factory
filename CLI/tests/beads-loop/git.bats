#!/usr/bin/env bats

load ../helpers

setup() {
    SF_SCRATCH="$(sf_scratch)"
    SF_STUB_LOG="$SF_SCRATCH/stub-log"
    SF_STUB_FIXTURES="$SF_SCRATCH/stub-fixtures"
    export SF_SCRATCH SF_STUB_LOG SF_STUB_FIXTURES
    export PATH="$(sf_stub_bin):$PATH"
    sf_quiet_logs
    sf_init_repo
    sf_load utils/console.sh
    sf_load utils/logging.sh
    sf_load utils/forge.sh
    sf_load src/beads-loop/logs.sh
    sf_loop_globals
    logDir="$SF_SCRATCH/logs"
    mkdir -p "$logDir"
    blankLogFields
    sf_load src/beads-loop/tower-id.sh
    sf_load src/beads-loop/git.sh
    towerDir="$SF_SCRATCH/repo"
    worktreesRoot="$SF_SCRATCH/worktrees"
    remoteUrl=""
}

teardown() {
    rm -rf "$SF_SCRATCH"
}

# A bare origin whose own path names the forge, so detectForge reads github off the remote url and no test
# here ever reaches the network.
sf_seed_origin() {
    sf_git init --quiet --bare "$SF_SCRATCH/github-origin.git"
    sf_git remote add origin "$SF_SCRATCH/github-origin.git"
}

sf_stub_bd() {
    sf_stub bd
    sf_seed_stub bd "$1"
}

# gh answers `pr list` and `pr create` out of two different fixtures, because the same stub has to serve
# both and the harness's one-fixture stub cannot tell them apart.
sf_stub_gh() {
    mkdir -p "$SF_SCRATCH/bin" "$SF_STUB_LOG" "$SF_STUB_FIXTURES"
    cat >"$(sf_stub_bin)/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$SF_STUB_LOG/gh.argv"
if [[ "$2" == list ]]; then
    [[ -f "$SF_STUB_FIXTURES/gh.list.out" ]] && cat "$SF_STUB_FIXTURES/gh.list.out"
else
    [[ -f "$SF_STUB_FIXTURES/gh.create.out" ]] && cat "$SF_STUB_FIXTURES/gh.create.out"
fi
exit 0
STUB
    chmod +x "$(sf_stub_bin)/gh"
}

@test "worktreePathFor turns a branch's slash into a plus, because the folder belongs to the branch" {
    run worktreePathFor "feature/one"
    [ "$output" = "$SF_SCRATCH/worktrees/feature+one" ]
}

@test "ensureWorktree builds the branch folder off origin's copy of the branch" {
    sf_seed_origin
    sf_git push --quiet origin main
    sf_git branch feature/one main
    sf_git push --quiet origin feature/one

    sf_call ensureWorktree "feature/one" main
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$worktreeFailure" = "" ]
    [ "$worktreePath" = "$SF_SCRATCH/worktrees/feature+one" ]
    [ -f "$worktreePath/.git" ]
    [ "$(git -C "$worktreePath" rev-parse --abbrev-ref HEAD)" = "feature/one" ]
}

@test "ensureWorktree reuses the folder a branch is already checked out in, rather than building a second one" {
    sf_seed_origin
    sf_git push --quiet origin main
    sf_git branch feature/one main
    sf_git push --quiet origin feature/one
    sf_git worktree add --quiet -B feature/one "$SF_SCRATCH/loose" feature/one

    sf_call ensureWorktree "feature/one" main
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$worktreePath" = "$SF_SCRATCH/loose" ]
    [ ! -e "$SF_SCRATCH/worktrees/feature+one" ]
}

@test "ensureWorktree refuses a branch holding commits origin has never seen, and touches nothing" {
    sf_seed_origin
    sf_git push --quiet origin main
    sf_git checkout --quiet -b feature/one
    printf 'stray\n' >"$towerDir/stray.txt"
    sf_git add -A
    sf_git commit --quiet -m stray
    sf_git checkout --quiet main

    sf_call ensureWorktree "feature/one" main
    [ "$SF_CALL_STATUS" -eq 1 ]
    [ "$worktreeFailure" = "unpushed-commits" ]
    [ ! -e "$SF_SCRATCH/worktrees/feature+one" ]
}

@test "ensureBranchAheadOfTarget gives a branch origin holds no copy of its own first commit off the target" {
    sf_seed_origin
    sf_git push --quiet origin main
    targetSha="$(sf_git rev-parse main)"

    sf_call ensureBranchAheadOfTarget "feature/one" "$targetSha"
    sf_git fetch --quiet origin
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$branchSeedFailure" = "" ]
    [ "$(sf_git log --format=%s -1 origin/feature/one)" = "chore: open feature/one" ]
    [ "$(sf_git rev-parse origin/feature/one^)" = "$targetSha" ]
}

@test "ensureBranchAheadOfTarget leaves a branch origin already holds ahead of the target alone" {
    sf_seed_origin
    sf_git push --quiet origin main
    sf_git checkout --quiet -b feature/one
    printf 'ahead\n' >"$towerDir/ahead.txt"
    sf_git add -A
    sf_git commit --quiet -m ahead
    sf_git push --quiet origin feature/one
    sf_git checkout --quiet main
    beforeSha="$(sf_git rev-parse origin/feature/one)"

    sf_call ensureBranchAheadOfTarget "feature/one" "$(sf_git rev-parse main)"
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ "$branchSeedFailure" = "" ]
    [ "$(sf_git rev-parse origin/feature/one)" = "$beforeSha" ]
}

@test "ensureEpicGatePr opens the pull request off main and writes its url onto the gate" {
    sf_seed_origin
    sf_git push --quiet origin main
    sf_stub_bd '{"metadata":{"branch":"repo-epic"}}'
    sf_stub_gh
    sf_seed_stub gh.create "https://github.com/Londelo/repo/pull/1"

    sf_call ensureEpicGatePr "repo-epic-a7f3c9-0"
    [ "$SF_CALL_STATUS" -eq 0 ]
    grep -q "update repo-epic-a7f3c9-0 --set-metadata pr=https://github.com/Londelo/repo/pull/1" "$(sf_stubbed bd)"
    grep -q "reason=epic-published" "$logDir/claims"
}

@test "ensureEpicGatePr reuses the pull request the branch already has instead of opening a second one" {
    sf_seed_origin
    sf_git push --quiet origin main
    sf_stub_bd '{"metadata":{"branch":"repo-epic"}}'
    sf_stub_gh
    sf_seed_stub gh.list "https://github.com/Londelo/repo/pull/3"

    sf_call ensureEpicGatePr "repo-epic-a7f3c9-0"
    [ "$SF_CALL_STATUS" -eq 0 ]
    grep -q "update repo-epic-a7f3c9-0 --set-metadata pr=https://github.com/Londelo/repo/pull/3" "$(sf_stubbed bd)"
    ! grep -q " create " "$(sf_stubbed gh)"
}

@test "ensureEpicGatePr does nothing at all for a gate already carrying a pull request" {
    sf_seed_origin
    sf_git push --quiet origin main
    sf_stub_bd '{"metadata":{"branch":"repo-epic","pr":"https://github.com/Londelo/repo/pull/9"}}'
    sf_stub_gh

    sf_call ensureEpicGatePr "repo-epic-a7f3c9-0"
    [ "$SF_CALL_STATUS" -eq 0 ]
    [ ! -f "$(sf_stubbed gh)" ]
    ! grep -q " update " "$(sf_stubbed bd)"
}

@test "ensureEpicGatePr refuses a gate that carries no branch, and names it on the log" {
    sf_seed_origin
    sf_git push --quiet origin main
    sf_stub_bd '{}'

    sf_call ensureEpicGatePr "repo-epic-a7f3c9-0"
    [ "$SF_CALL_STATUS" -eq 1 ]
    grep -q "reason=epic-pr-failed step=gate-branch" "$logDir/errors"
}