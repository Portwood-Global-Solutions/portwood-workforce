---
name: add-a-field-through-the-score
description: Add or change a field on a Portwood object by editing the score and regenerating, never by hand-editing object metadata. Use when a task needs a new field, picklist value, relationship, or field permission.
---

# Add a field through the score

Fields are never added by hand in `force-app/`. The score is the source of truth; generators write the metadata, the test data factory, the fixtures, and the TypeScript types.

## Recipe

1. **Check ownership.** Your task card must list the `score/model/<module>.yaml` file (or its slice). If it does not, ask the conductor.
2. **Edit the model.** In `score/model/<module>.yaml`, add the field under its object. Schema: see `score/model/README.md` and the model generator under `tools/generators/` (owned by the data architect). Rules:
    - API name `PW_<Words_With_Underscores>__c`. Avoid the sensitive words Code Analyzer flags as substrings (Sign, Key, Code, Pass, Access, Public, Token, Hash, and more); use names like `PW_Session_Digest__c`; see `CLAUDE.md` rule 9 for the full word list.
    - Enterprise Edition field types only.
    - Set field access per permission set in the same file; never edit a permission set XML.
    - Add sample-data rules if the field needs values in sample data and the factory.
3. **Add its labels.** The field label, help text, and any picklist labels go in `score/labels/<module>.yaml`, in plain words (grade 6 or lower).
4. **Regenerate.** From the repo root: `npm run generate`. Commit the score change and every generated file in the same commit. Never edit a file with a `GENERATED` header.
5. **Check for drift.** Run `npm run generate` again; `git status` must show no changes.
6. **Deploy and test.** `sf project deploy start --target-org <your scratch org>`, then run the tests your card names. Tests get records from `PW_TestDataFactory` only.
7. **Code Analyzer.** `sf code-analyzer run --workspace . --view table` must report zero, with no suppressions.
8. **Docs.** If users see the field, update the how-to article that covers its screen (see the `write-a-how-to-article` skill) and retake its screenshots.
9. **Commit** with `git commit -s`.

## Do not

- Do not create `force-app/**/objects/**` files by hand.
- Do not reference NPSP, Nonprofit Cloud, or Volunteers for Salesforce fields.
- Do not add field history tracking beyond what the model allows (Salesforce allows 20 tracked fields per object).
