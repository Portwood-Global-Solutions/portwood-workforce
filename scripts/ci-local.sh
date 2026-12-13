#!/usr/bin/env bash
# Runs the CI checks on your machine against a scratch org you already have.
#
#   scripts/ci-local.sh <org alias> [base ref]      (or: npm run ci:local -- <org alias> [base ref])
#
# The base ref (default: origin/main, else main) decides which Apex classes the coverage gate
# checks and which cards' regression scripts run, the same way the pull request workflow does.
# Every step runs; the summary at the end lists what failed. Exits non-zero if any step failed.

set -uo pipefail

if [ $# -lt 1 ]; then
    echo "Usage: scripts/ci-local.sh <org alias> [base ref]" >&2
    exit 2
fi

ORG="$1"
BASE="${2:-}"
cd "$(dirname "$0")/.."

if [ -z "$BASE" ]; then
    if git rev-parse --verify --quiet origin/main >/dev/null; then BASE=origin/main; else BASE=main; fi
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
step "Docs lint" npm run --silent docs:lint
step "Code Analyzer" npm run --silent scan
step "Code Analyzer custom rules" npm run --silent scan:test-rules
step "Deploy to $ORG" sf project deploy start --target-org "$ORG" --wait 60
step "Apex tests and coverage gate" npm run --silent test:apex -- --org "$ORG" --base "$BASE"

CARDS="$(node scripts/ci/changed-cards.ts --base "$BASE" 2>/dev/null || true)"
if [ -z "$CARDS" ]; then
    echo
    echo "=== Regression: no cards touched since $BASE"
else
    step "Regression $(echo $CARDS | tr ' ' ',')" npm run --silent regression -- --card "$(echo $CARDS | tr ' ' ',')" --org "$ORG"
fi

echo
if [ ${#FAILED[@]} -eq 0 ]; then
    echo "All CI checks passed against $ORG."
    exit 0
fi
echo "${#FAILED[@]} check(s) failed:"
printf '  %s\n' "${FAILED[@]}"
exit 1
