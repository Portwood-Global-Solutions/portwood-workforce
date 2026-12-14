#!/usr/bin/env bash
# The org gate: every check, including the org-backed ones, on the maintainer's machine.
#
#   npm run ci:local                          fresh scratch org; touched cards' regression scripts
#   npm run ci:local -- --full                fresh scratch org; the full regression suite
#   npm run ci:local -- --keep                keep the scratch org afterwards (for a re-run or a look)
#   npm run ci:local -- --org <alias>         an org you already have (a re-run; not the gate)
#   npm run ci:local -- --base <ref>          compare with <ref> (default: origin/main, else main)
#   npm run ci:local -- --dev-hub <alias>     Dev Hub to lease from (default: $PW_DEV_HUB, else the CLI default)
#
# GitHub CI runs the static checks only and never signs in to a Salesforce org: the Dev Hub is the
# maintainer's production org, and no standing credential to it exists outside the maintainer's
# machine. So this run, with the Dev Hub sign-in already on this Mac, is the judge for the
# org-backed checks (docs/build/org-checks.md). It runs the static checks, then leases a fresh
# scratch org (config/project-scratch-def.json, one day), builds the Console, deploys every package,
# runs every local Apex test with the coverage gate (classes changed since the base ref; every class
# with --full), the guest security suite, and the regression scripts of the touched cards (or the
# full suite), then deletes the org unless --keep. Every step runs; the summary at the end lists
# what failed. Exits non-zero if any step failed. No step prints a session or a login address.

set -uo pipefail
cd "$(dirname "$0")/.."

ORG=""
BASE=""
FULL=0
KEEP=0
DEV_HUB=""
usage() {
    echo "Usage: npm run ci:local -- [--full] [--keep] [--org <alias>] [--base <ref>] [--dev-hub <alias>]" >&2
    exit 2
}
while [ $# -gt 0 ]; do
    case "$1" in
        --full) FULL=1 ;;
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

# --- Static checks (the same ones GitHub CI runs)
step "Prettier" npm run --silent format:check
step "ESLint" npm run --silent lint
step "TypeScript" npm run --silent typecheck
step "Generators (--check)" npm run --silent generate:check
step "Contracts and task cards" npm run --silent contracts:validate
step "Acceptance scenarios" npm run --silent acceptance:check
step "Generator tests" npm run --silent test:tokens
step "Regression generator and helper tests" npm run --silent test:regression-tools
step "CI script tests" npm run --silent test:ci-scripts
step "Contracts generator tests" npm run --silent test:contracts
step "Model generator tests" npm run --silent test:model
step "Sample data tests" npm run --silent test:sample-data
step "Security script check tests" npm run --silent test:security-todo
step "Regression scripts cover every scenario" node tools/generators/regression/index.ts --check
step "Docs lint" npm run --silent docs:lint
step "Console: install, Vitest, and build" bash -c 'cd force-app/core/main/default/uiBundles/PW_Console && npm ci --no-audit --no-fund >/dev/null && npm test && npm run build'
step "Portal: install, Vitest, and build" bash -c 'cd force-app/portal/main/default/uiBundles/PW_Portal && npm ci --no-audit --no-fund >/dev/null && npm test && npm run build'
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

    CHANGED="$(git diff --name-only "$BASE...HEAD" 2>/dev/null; git status --porcelain | cut -c4-)"
    GUEST_PATTERN='^force-app/portal/|/classes/PW_(Guest|Identity|MagicLink|LoginChallenge|RateLimit|Digest|PortalSession)|/(sites|experiences|networks|profiles)/|^tests/guest-security/'
    # A here-string, not a pipe: with pipefail, grep -q closing the pipe early would fail echo.
    if [ "$FULL" = 1 ] || grep -Eq "$GUEST_PATTERN" <<<"$CHANGED"; then
        if node -e "process.exit(require('./package.json').scripts?.['test:guest-security'] ? 0 : 1)"; then
            step "Guest security suite" npm run --silent test:guest-security -- --org "$ORG"
        else
            echo
            echo "=== Guest security suite: not built yet (npm run test:guest-security). This change touches guest-facing code."
        fi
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
