# Labels: every user-facing string

Every word a person sees in Portwood lives here, in English and Spanish. One generator turns these files into:

| Output | Path | Who reads it |
| --- | --- | --- |
| Custom labels (English) | `force-app/core/main/default/labels/CustomLabels.labels-meta.xml` | Apex (`System.Label`), LWC (`@salesforce/label/c.PW_...`) |
| Spanish for the custom labels | `force-app/core/main/default/translations/es.translation-meta.xml` | Salesforce, for users whose language is Spanish |
| Portal-only labels and their Spanish | `force-app/portal/main/default/labels/`, `.../translations/` (only when an entry says `package: portal`) | Portal Apex |
| Message catalog | `force-app/core/main/default/uiBundles/PW_Console/src/i18n/generated/` | The Console (`useI18n().t(key)`) |
| The same catalog | `force-app/portal/main/default/uiBundles/PW_Portal/src/i18n/generated/` | The portal |

Each catalog folder holds `messages.json` (the words), `catalog.ts` (exports `en`, `es`, `MessageKey`, and `keyByCustomLabel`), and a `tsconfig.json` so the catalog type-checks before the bundle has its own. The words sit in JSON so two bundles can carry the same catalog without tripping Code Analyzer's copy-paste check.

```bash
node tools/generators/labels/index.ts           # write the files (npm run generate runs it too)
node tools/generators/labels/index.ts --check   # fail if a file is out of date (CI)
```

Never edit the generated files. Change the YAML, run the generator, and commit both.

## Files

Each file groups the strings of one module or one screen. The file name only groups; keys are unique across all files.

| File | What | Owner |
| --- | --- | --- |
| `common.yaml` | The Console shell, the component library, and the wizard engine | design |
| `errors-common.yaml` | Errors any service may raise (`score/contracts/_common.yaml`) | labels |
| `errors-<module>.yaml` | The errors of one contract (`score/contracts/<module>.yaml`) | labels; a service card that adds an error adds it here |
| `platform.yaml` | Strings the platform Apex reads (sign-in email, email format) | labels |
| `<screen-key>.yaml` | The strings of one Console screen or portal page | the screen's task card |

## Format

A file is a map from a key to an entry:

```yaml
hours.approval.title:
  en: Hours to approve
  es: Horas por aprobar
  es_review: true
  description: Heading of the hours approval page.

hours.error.badCode:
  customLabel: PW_Error_Hrs_Bad_Code
  en: That code didn't work. Ask the shift lead for the code.
  es: Ese código no funcionó. Pide el código al líder del turno.
  es_review: true
  description: The self check-in code was wrong.

hours.approval.waiting:
  plural:
    one: { en: 1 entry is waiting for you., es: 1 registro te está esperando. }
    other: { en: '{count} entries are waiting for you.', es: '{count} registros te están esperando.' }
  es_review: true
  description: Count above the approval list.
```

| Field | Required | What |
| --- | --- | --- |
| key (the map key) | yes | The catalog key React uses: `module.area.name`, dot-separated lower camel case words, such as `hours.approval.title`. Unique across every file. `common.*` keys belong to `common.yaml`. |
| `en` | yes | English. Plain words, grade 6 or lower (see below). |
| `es` | yes | Spanish. Spanish ships with English from day one. Use `tú`, as the rest of the app does. |
| `es_review` | no | `true` while a fluent reviewer has not checked the Spanish. Reviewers search for `es_review: true`, fix the text, and delete the line. |
| `customLabel` | when Apex or LWC reads it | The custom label API name: `PW_` and words joined by underscores, at most 80 characters. Errors use `PW_Error_<Module>_<Reason>` (`score/contracts/README.md`). React-only strings leave it out. |
| `description` | with `customLabel` | For translators, and the label's Salesforce short description, so at most 80 characters. `note` means the same (`common.yaml` uses it); use one or the other. |
| `plural` | no | Instead of `en` and `es`: `one` and `other`, each with `en` and `es`. Makes the keys `<key>.one` and `<key>.other`; `t.plural(key, count)` picks one and fills `{count}`. With a `customLabel`, it makes two custom labels, `<customLabel>_One` and `<customLabel>_Other`. You may also write the two keys yourself, as `common.yaml` does. |
| `protected` | no | Defaults to `false`. Leave it out. |
| `package` | no | `core` (default) or `portal`, for a custom label only the portal package uses. |

### Placeholders

- React strings name them: `{count}`, `{name}`. The translator fills them from `t(key, { name })`.
- Strings Apex fills with `String.format` number them: `{0}`, `{1}`. `String.format` drops a straight single quote `'`, so the generator rejects one in such a label; write `’` instead.
- English and Spanish must use the same placeholders.

## What the generator rejects

It lists every problem and writes nothing when:

- a key or a custom label is defined twice, in one file or across files;
- an entry has no `en` or no `es`, or a field it does not know (a typo such as `descripton`);
- English and Spanish use different placeholders;
- English reads above grade 6. Each file is graded as a whole, and each entry of 12 words or more is graded on its own, with the same Flesch-Kincaid counter the how-to lint uses (`tools/docs/article-parser.ts`). Short entries count toward their file; a two-word button cannot be graded fairly on its own. If an entry fails, use shorter sentences and shorter words;
- a `.one` key has no `.other` key;
- a custom label breaks a Salesforce limit (name over 80 characters, value over 1,000, description missing or over 80).

## For screen builders

- Add your strings to your card's `score/labels/<screen-key>.yaml`, run the generator, and use the keys through `useI18n().t(key)`. Never write words in JSX.
- Show a server error in the chosen language: the portal answers with `labelKey` (such as `PW_Error_Asg_Shift_Full`); `keyByCustomLabel[labelKey]` in the catalog gives the catalog key for `t()`. The Console receives the message already in the user's language.
- LWC import a string with a `customLabel`: `import shiftFull from '@salesforce/label/c.PW_Error_Asg_Shift_Full';`.
