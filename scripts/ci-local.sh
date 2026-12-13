#!/usr/bin/env bash
# The org gate: every check, including the org-backed ones, on the maintainer's machine.
#
#   npm run ci:local                          fresh scratch org; touched cards' regression scripts
#   npm run ci:local -- --full                fresh scratch org; every Apex class gated; the full regression suite
#   npm run ci:local -- --fast --org <alias>  the Movement 1 fast lane: one card's check against a shared org
#   npm run ci:local -- --keep                keep the scratch org afterwards (for a re-run or a look)
#   npm run ci:local -- --org <alias>         an org you already have (a re-run; not the gate)
#   npm run ci:local -- --base <ref>          compare with <ref> (default: origin/main, else main)
#   npm run ci:local -- --dev-hub <alias>     Dev Hub to lease from (default: $PW_DEV_HUB, else the CLI default)
#
# Fast lane options (docs/build/org-checks.md, "The Movement 1 fast lane"):
#   --fast (or --slice)       quick static checks, Vitest of a touched UI bundle, the scan at zero, then,
#                             holding the org's deploy lock: deploy only what changed since the base ref,
#                             run the touched cards' own Apex test classes, and the guest security suite
#                             when guest-facing code changed. No scratch org, no coverage gate, no
#                             regression scripts: those run in the --full run after each merge round.
#   --card <ID>[,<ID>...]     the cards to check (default: the cards the change touches)
#   --deploy-all              with --fast, deploy every package instead of the changed files (after a
#                             merge round, or when the change deletes files)
#   --lock-wait <minutes>     how long --fast waits for the org's deploy lock (default 60)
#   PW_DEPLOY_LOCK=<folder>   environment: take this lock folder instead of the clone's own lock for
#                             the org, so --fast and other tools that deploy to it wait for each other
#   PW_DEPLOY_QUEUE=<folder>  environment: wait in line for the lock. --fast puts a ticket in this
#                             folder and tries the lock only once its ticket sorts first, so runs and
#                             other tools sharing the queue take the lock in the order they asked
#
# GitHub CI runs the static checks only and never signs in to a Salesforce org: the Dev Hub is the
# maintainer's production org, and no standing credential to it exists outside the maintainer's
# machine. So this run, with the Dev Hub sign-in already on this Mac, is the judge for the
# org-backed checks (docs/build/org-checks.md). It runs the static checks, then leases a fresh
# scratch org (config/project-scratch-def.json, one day), builds the Console (and the portal once it
# is in the repository), deploys every package,
# runs every local Apex test with the coverage gate (classes changed since the base ref; every class
# with --full), the guest security suite, and the regression scripts of the touched cards (or the
# full suite), then deletes the org unless --keep. Every step runs; the summary at the end lists
# what failed. Exits non-zero if any step failed. No step prints a session or a login address.

set -uo pipefail
cd "$(dirname "$0")/.."

ORG=""
BASE=""
FULL=0
FAST=0
KEEP=0
DEV_HUB=""
CARD_LIST=""
DEPLOY_ALL=0
LOCK_WAIT=60
usage() {
    echo "Usage: npm run ci:local -- [--full | --fast] [--card <ID,...>] [--deploy-all] [--lock-wait <minutes>]" >&2
    echo "                           [--keep] [--org <alias>] [--base <ref>] [--dev-hub <alias>]" >&2
    exit 2
}
while [ $# -gt 0 ]; do
    case "$1" in
        --full) FULL=1 ;;
        --fast | --slice) FAST=1 ;;
        --card) [ $# -ge 2 ] || usage; CARD_LIST="${CARD_LIST:+$CARD_LIST,}$2"; shift ;;
        --deploy-all) DEPLOY_ALL=1 ;;
        --lock-wait) [ $# -ge 2 ] || usage; LOCK_WAIT="$2"; shift ;;
        --keep) KEEP=1 ;;
        --org) [ $# -ge 2 ] || usage; ORG="$2"; shift ;;
        --base) [ $# -ge 2 ] || usage; BASE="$2"; shift ;;
        --dev-hub) [ $# -ge 2 ] || usage; DEV_HUB="$2"; shift ;;
        -h | --help) usage ;;
        *) echo "Unknown option: $1" >&2; usage ;;
    esac
    shift
done

if [ -z "$BASE" ]; then
    if git rev-parse --verify --quiet origin/main >/dev/null; then BASE=origin/main; else BASE=main; fi
fi
if [ -n "$DEV_HUB" ]; then export PW_DEV_HUB="$DEV_HUB"; fi
if [ "$FAST" = 1 ] && [ "$FULL" = 1 ]; then
    echo "--fast and --full are different runs; pick one." >&2
    usage
fi
if [ "$FAST" = 1 ] && [ -z "$ORG" ]; then
    echo "--fast checks against an org you already have (the shared preview org): add --org <alias>." >&2
    usage
fi
if [ "$FAST" = 0 ] && { [ -n "$CARD_LIST" ] || [ "$DEPLOY_ALL" = 1 ]; }; then
    echo "--card and --deploy-all go with --fast; the gate and --full pick their own cards." >&2
    usage
fi
case "$LOCK_WAIT" in '' | *[!0-9]*) echo "--lock-wait takes whole minutes." >&2; usage ;; esac
if [ -n "$CARD_LIST" ] && ! [[ "$CARD_LIST" =~ ^[A-Z][A-Z0-9]*-[0-9]{3}(,[A-Z][A-Z0-9]*-[0-9]{3})*$ ]]; then
    echo "--card takes card IDs such as SHF-007, joined with commas." >&2
    usage
fi

FAILED=()
step() {
    local name="$1"
    shift
    echo
    echo "=== $name"
    if "$@"; then
        echo "--- ok: $name"
    else
        echo "--- FAILED: $name"
        FAILED+=("$name")
    fi
}

# Git keeps no empty folders; sfdx-project.json lists all four package folders.
for dir in force-app/core force-app/portal force-app/docgen-bridge force-app/email-connectors; do
    mkdir -p "$dir/main/default"
done

# Every file the change touches since the base ref, committed or not.
CHANGED="$(git diff --name-only "$BASE...HEAD" 2>/dev/null; git status --porcelain | cut -c4-)"
GUEST_PATTERN='^force-app/portal/|/classes/PW_(Guest|Identity|MagicLink|LoginChallenge|RateLimit|Digest|PortalSession)|/(sites|experiences|networks|profiles)/|^tests/guest-security/'
CONSOLE=force-app/core/main/default/uiBundles/PW_Console
PORTAL=force-app/portal/main/default/uiBundles/PW_Portal

guest_suite() {
    if node -e "process.exit(require('./package.json').scripts?.['test:guest-security'] ? 0 : 1)"; then
        step "Guest security suite" npm run --silent test:guest-security -- --org "$ORG"
    else
        echo
        echo "=== Guest security suite: not built yet (npm run test:guest-security). This change touches guest-facing code."
    fi
}

# --- The Movement 1 fast lane: one card against the shared org, holding its deploy lock
if [ "$FAST" = 1 ]; then
    if [ -z "$CARD_LIST" ]; then
        CARD_LIST="$(node scripts/ci/changed-cards.ts --base "$BASE" 2>/dev/null | paste -sd, -)"
    fi
    echo "Fast lane against $ORG for: ${CARD_LIST:-no card} (not the merge gate; --full runs after each merge round)"

    step "Prettier" npm run --silent format:check
    step "ESLint" npm run --silent lint
    step "TypeScript" npm run --silent typecheck
    step "Generators (--check)" npm run --silent generate:check
    step "Contracts and task cards" npm run --silent contracts:validate
    step "Acceptance scenarios" npm run --silent acceptance:check
    for BUNDLE in "$CONSOLE" "$PORTAL"; do
        if [ -f "$BUNDLE/package.json" ] && { [ "$DEPLOY_ALL" = 1 ] || grep -q "^$BUNDLE/" <<<"$CHANGED"; }; then
            step "$(basename "$BUNDLE"): install, Vitest, and build" bash -c 'cd "$1" && { [ -d node_modules ] || npm ci --no-audit --no-fund >/dev/null; } && npm test && npm run build' _ "$BUNDLE"
        fi
    done
    step "Code Analyzer" npm run --silent scan

    # Only the changed metadata that still exists, as the component it belongs to (a bundle folder, or a
    # class for its -meta.xml). TypeScript, docs, and other files are not deployed. A deleted file needs
    # --deploy-all.
    deployable() {
        local path
        while IFS= read -r path; do
            case "$path" in
                "$CONSOLE"/* | "$PORTAL"/*) ;;
                force-app/*/lwc/*/* | force-app/*/aura/*/*) sed -E 's#(/(lwc|aura)/[^/]+)/.*#\1#' <<<"$path" ;;
                force-app/*/digitalExperiences/site/*/*) sed -E 's#(/digitalExperiences/site/[^/]+)/.*#\1#' <<<"$path" ;;
                force-app/*.cls-meta.xml | force-app/*.trigger-meta.xml) echo "${path%-meta.xml}" ;;
                force-app/*.cls | force-app/*.trigger | force-app/*-meta.xml) echo "$path" ;;
            esac
        done <<<"$CHANGED" | sort -u
    }
    DEPLOY_ARGS=()
    if [ "$DEPLOY_ALL" = 0 ]; then
        while IFS= read -r path; do
            if [ -n "$path" ] && [ -e "$path" ]; then DEPLOY_ARGS+=(--source-dir "$path"); fi
        done < <(deployable)
        for BUNDLE in "$CONSOLE" "$PORTAL"; do
            if [ -d "$BUNDLE" ] && grep -q "^$BUNDLE/" <<<"$CHANGED"; then DEPLOY_ARGS+=(--source-dir "$BUNDLE"); fi
        done
    fi
    # The touched cards' own Apex test classes that exist, and any changed test class.
    TEST_CLASSES="$(node -e '
        const { loadCards } = require("./tools/generators/contracts/lib/tasks.ts");
        const { existsSync } = require("node:fs");
        const ids = (process.argv[1] || "").split(",").filter(Boolean);
        const set = loadCards(process.cwd());
        const files = ids.flatMap((id) => set.byId.get(id)?.test_files ?? []);
        const changed = (process.argv[2] || "").split("\n");
        const names = new Set([...files, ...changed]
            .filter((f) => /Test\.cls$/.test(f) && existsSync(f))
            .map((f) => f.replace(/^.*\//, "").replace(/\.cls$/, "")));
        process.stdout.write([...names].sort().join(" "));
    ' "$CARD_LIST" "$CHANGED" 2>/dev/null)"

    # One lock per org, shared by every worktree of this clone, so two runs never deploy at once.
    # PW_DEPLOY_LOCK names another lock folder to take instead, one that other tools deploying to the
    # same org also take.
    if [ -n "${PW_DEPLOY_LOCK:-}" ]; then
        LOCK_DIR="$PW_DEPLOY_LOCK"
        mkdir -p "$(dirname "$LOCK_DIR")"
    else
        LOCK_DIR="$(git rev-parse --git-common-dir)/pw-deploy-lock-$(printf '%s' "$ORG" | tr -c 'A-Za-z0-9._-' '_')"
    fi
    LOCKED=0
    OWNER="$(git rev-parse --abbrev-ref HEAD) (${CARD_LIST:-no card}) since $(date +%H:%M)"
    # A ticket is named for when it was taken, in nanoseconds, so tickets sort in the order taken.
    TICKET=""
    if [ -n "${PW_DEPLOY_QUEUE:-}" ]; then
        STAMP="$(date +%s%N)"
        case "$STAMP" in *[!0-9]*) STAMP="$(date +%s)000000000" ;; esac
        mkdir -p "$PW_DEPLOY_QUEUE"
        TICKET="$PW_DEPLOY_QUEUE/$STAMP-ci-local-$$"
        touch "$TICKET"
    fi
    # Remove the lock only while it still names this run, then leave the line.
    release_lock() {
        if [ "$LOCKED" = 1 ] && [ "$(cat "$LOCK_DIR/owner" 2>/dev/null)" = "$OWNER" ]; then rm -rf "$LOCK_DIR"; fi
        LOCKED=0
        if [ -n "$TICKET" ]; then rm -f "$TICKET"; TICKET=""; fi
    }
    first_in_line() { [ -z "$TICKET" ] || [ "$(ls "$PW_DEPLOY_QUEUE" | head -1)" = "$(basename "$TICKET")" ]; }
    trap release_lock EXIT INT TERM
    echo
    echo "=== Wait for the deploy lock on $ORG"
    WAITED=0
    GOT_LOCK=0
    while :; do
        if first_in_line && mkdir "$LOCK_DIR" 2>/dev/null; then
            GOT_LOCK=1
            break
        fi
        if [ "$WAITED" -ge $((LOCK_WAIT * 60)) ]; then
            echo "--- FAILED: $ORG is still locked by $(cat "$LOCK_DIR/owner" 2>/dev/null || echo another run in line)."
            if [ -z "${PW_DEPLOY_LOCK:-}" ]; then
                echo "    If no run holds it any more, remove the lock: rm -rf \"$LOCK_DIR\""
            fi
            release_lock
            FAILED+=("Deploy lock on $ORG")
            break
        fi
        if [ $((WAITED % 300)) -eq 0 ]; then
            echo "    held by $(cat "$LOCK_DIR/owner" 2>/dev/null || echo nobody)${TICKET:+; tickets ahead: $(ls "$PW_DEPLOY_QUEUE" | awk -v t="$(basename "$TICKET")" '$0 == t { print NR - 1; exit }')}"
        fi
        sleep 10
        WAITED=$((WAITED + 10))
    done
    if [ "$GOT_LOCK" = 1 ]; then
        LOCKED=1
        echo "$OWNER" >"$LOCK_DIR/owner"
        echo "--- ok: holding the deploy lock on $ORG"
        if [ "$DEPLOY_ALL" = 1 ]; then
            step "Deploy every package to $ORG" sf project deploy start --target-org "$ORG" --wait 60
        elif [ ${#DEPLOY_ARGS[@]} -gt 0 ]; then
            step "Deploy the changed files to $ORG" sf project deploy start --target-org "$ORG" --wait 60 "${DEPLOY_ARGS[@]}"
        else
            echo
            echo "=== Deploy: nothing under force-app changed since $BASE"
        fi
        if [ -n "$TEST_CLASSES" ]; then
            CLASS_ARGS=()
            for CLASS in $TEST_CLASSES; do CLASS_ARGS+=(--class-names "$CLASS"); done
            step "Apex tests: $TEST_CLASSES" sf apex run test --target-org "$ORG" --wait 60 --result-format human "${CLASS_ARGS[@]}"
        else
            echo
            echo "=== Apex tests: the cards have no test class in the repository yet"
        fi
        if grep -Eq "$GUEST_PATTERN" <<<"$CHANGED"; then guest_suite; fi
        release_lock
        echo "=== Released the deploy lock on $ORG"
    fi
    echo
    echo "=== Regression scripts, articles, separately written tests, red team: deferred to the module's catch-up card"

    echo
    if [ ${#FAILED[@]} -eq 0 ]; then
        echo "Fast lane checks passed against $ORG. This is not the merge gate: the round's --full run is."
        exit 0
    fi
    echo "${#FAILED[@]} check(s) failed:"
    printf '  %s\n' "${FAILED[@]}"
    exit 1
fi

# --- Static checks (the same ones GitHub CI runs)
step "Prettier" npm run --silent format:check
step "ESLint" npm run --silent lint
step "TypeScript" npm run --silent typecheck
step "Generators (--check)" npm run --silent generate:check
step "Contracts and task cards" npm run --silent contracts:validate
step "Acceptance scenarios" npm run --silent acceptance:check
step "Generator tests" npm run --silent test:tokens
step "Regression generator tests" npm run --silent test:regression-tools
step "CI script tests" npm run --silent test:ci-scripts
step "Model generator tests" npm run --silent test:model
step "Sample data tests" npm run --silent test:sample-data
step "Security script check tests" npm run --silent test:security-todo
step "Regression scripts cover every scenario" node tools/generators/regression/index.ts --check
step "Docs lint" npm run --silent docs:lint
step "Console: install, Vitest, and build" bash -c 'cd force-app/core/main/default/uiBundles/PW_Console && npm ci --no-audit --no-fund >/dev/null && npm test && npm run build'
# The portal bundle joins once its scaffold is in the repository (card POR-002).
if [ -f "$PORTAL/package.json" ]; then
    step "Portal: install, Vitest, and build" bash -c 'cd "$1" && npm ci --no-audit --no-fund >/dev/null && npm test && npm run build' _ "$PORTAL"
fi
step "Code Analyzer" npm run --silent scan
step "Code Analyzer custom rules" npm run --silent scan:test-rules

# --- Org checks, in a fresh scratch org unless --org names one
LEASE=""
if [ -z "$ORG" ]; then
    LEASE="local-$(date +%Y%m%d%H%M%S)"
    echo
    echo "=== Lease a fresh scratch org"
    if ORG="$(npm run --silent pool:lease -- --name "$LEASE" --duration-days 1)"; then
        echo "--- ok: leased $ORG"
    else
        echo "--- FAILED: could not lease a scratch org (is the Dev Hub signed in on this machine?)"
        FAILED+=("Lease a fresh scratch org")
        ORG=""
    fi
fi

if [ -n "$ORG" ]; then
    step "Deploy every package to $ORG" sf project deploy start --target-org "$ORG" --wait 60
    if [ "$FULL" = 1 ]; then
        step "Apex tests and coverage gate (every class)" npm run --silent test:apex -- --org "$ORG"
    else
        step "Apex tests and coverage gate (changed since $BASE)" npm run --silent test:apex -- --org "$ORG" --base "$BASE"
    fi

    # A here-string, not a pipe: with pipefail, grep -q closing the pipe early would fail echo.
    if [ "$FULL" = 1 ] || grep -Eq "$GUEST_PATTERN" <<<"$CHANGED"; then
        guest_suite
    else
        echo
        echo "=== Guest security suite: no guest-facing code changed since $BASE"
    fi

    if [ "$FULL" = 1 ]; then
        step "Regression: the full suite" npm run --silent regression -- --org "$ORG"
    else
        CARDS="$(node scripts/ci/changed-cards.ts --base "$BASE" 2>/dev/null || true)"
        if [ -z "$CARDS" ]; then
            echo
            echo "=== Regression: no cards touched since $BASE"
        else
            step "Regression $(echo $CARDS | tr ' ' ',')" npm run --silent regression -- --card "$(echo $CARDS | tr ' ' ',')" --org "$ORG"
        fi
    fi
fi

if [ -n "$LEASE" ] && [ -n "$ORG" ]; then
    echo
    if [ "$KEEP" = 1 ]; then
        echo "=== Kept $ORG. Re-run with: npm run ci:local -- --org $ORG; release with: npm run pool:release -- --name $LEASE"
    else
        echo "=== Delete the scratch org"
        npm run --silent pool:release -- --name "$LEASE" || echo "Could not delete $ORG; it expires in one day."
    fi
fi

echo
if [ ${#FAILED[@]} -eq 0 ]; then
    if [ -n "$LEASE" ]; then
        echo "All checks passed, including the org checks in a fresh scratch org."
    else
        echo "All checks passed against $ORG (an existing org: re-run with no --org for the gate)."
    fi
    exit 0
fi
echo "${#FAILED[@]} check(s) failed:"
printf '  %s\n' "${FAILED[@]}"
exit 1
