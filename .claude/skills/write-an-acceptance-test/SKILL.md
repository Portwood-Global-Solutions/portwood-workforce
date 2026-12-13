---
name: write-an-acceptance-test
description: Turn a task card's acceptance scenarios into failing tests before the feature is built. Use when you are the test writer for a card, or when adding a Given/When/Then scenario to score/acceptance.
---

# Write an acceptance test

Tests come before code and are written by a different agent than the builder. Builders may add tests but never weaken one.

## Recipe

1. **Find the scenarios.** The card names them, in `score/acceptance/<module>.feature` (Given/When/Then). If a scenario is missing or vague, add or fix it in the `.feature` file first, in plain words, and get it into the card.
2. **Pick the layer.**
    - Business rules: an Apex test class `PW_<Service>Test` against the service contract.
    - A Console or portal screen: Vitest and Testing Library against generated mocks and fixtures.
    - A golden journey across screens: Playwright in `tests/journeys/golden/<journey>.spec.ts`, using `tests/journeys/lib/fixtures.ts` for the logged-in org page.
    The acceptance runner and step bindings: see the acceptance test generator under `tools/generators/` (owned by the acceptance track).
3. **Name each test after its scenario** so a failure points straight back to the `.feature` line.
4. **Data from one place.** Apex records come only from `PW_TestDataFactory`; React data only from the shared fixtures in `force-app/core/main/default/uiBundles/PW_Console/src/test/fixtures`. No `insert` in any other test class (a Code Analyzer rule enforces this).
5. **Cover the edges** the card's test plan lists, plus a 200-record bulk case for every service method, and permission cases (a user without the permission set is refused).
6. **Guest code** also gets the guest security cases: expired, revoked, and forged session keys, and another volunteer's Id.
7. **Run it and watch it fail** for the right reason (the feature is missing), not because of a setup error.
8. **Never skip.** No `@isTest(SeeAllData=true)`, no `.skip`, no `test.fixme`, no commented-out asserts.
9. **Code Analyzer** at zero with no suppressions, then `git commit -s`.
