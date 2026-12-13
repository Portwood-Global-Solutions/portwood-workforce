# Email templates

Every email Portwood sends has a key, a reason, and its words. The key is what services pass to
`Messaging.sendTemplated` (`TemplatedSend.templateKey`); the words live in `score/labels`, in English
and Spanish, so the Console, the portal, and Apex share them. Portwood does not use Salesforce email
template records: Messaging builds each email from the two labels below, fills the merge values, and
sends it in the volunteer's language.

One file per contract, named like the contract (`score/templates/assignment.yaml`). The services in
that contract send the templates in it.

```yaml
templates:
  PW_Shift_Confirmation:
    audience: volunteer
    when: A volunteer books a shift, or a coordinator books one for them.
    sentBy: [Assignment.bookShifts, Assignment.bookMyShifts]
    optOut: transactional
    merge: [firstName, shiftName, shiftStart, locationName, manageLink]
    subject: email.shiftConfirmation.subject
    body: email.shiftConfirmation.body
```

| Key | Required | What |
| --- | --- | --- |
| the map key | yes | `PW_` and words joined by underscores, at most 80 characters. Unique across every file. |
| `audience` | yes | Who gets it: `volunteer`, `guardian`, `staff`, `referee`, `supervisor`, `contact`, or `requester`. |
| `when` | yes | One sentence: what makes Portwood send it. |
| `sentBy` | yes | The operations (`Service.operation`) that send it. |
| `optOut` | yes | `transactional` (always sent: confirmations, links a person asked for, safety), `reminder` (skipped when the person turned reminders off), `operational` (skipped for Email Opt Out and Preferred Channel Portal Only; quiet hours apply; a News bulk send also needs News Email Opt-In, checked by the Broadcasts part), or `news` (skipped unless the person opted in to email). |
| `merge` | yes | The merge values the sender passes in `mergeValues`. Every `{name}` in the subject and body must be listed. |
| `subject`, `body` | yes | Label keys in `score/labels/email-<contract>.yaml`. Each label needs a `customLabel` (`PW_Email_<Words>_Subject`, `PW_Email_<Words>_Body`), because Apex reads it. The body is one short paragraph of plain text with no line breaks (the validator rejects them: a line break in a catalog string leaves part of the built Console bundle without a source map); Messaging adds the greeting, the organization's logo and name, and the footer with the unsubscribe link. |

**Merge values are text, never markup.** Messaging HTML-escapes every merge value. A value a person
typed, the merge value `note`, also loses its links (http, https, www, and mailto addresses, and any
anchor), so a message can carry only the links its template puts there.

`npm run contracts:validate` checks every template: the key's shape, the audience and opt-out
values, that each `sentBy` operation exists, that both labels exist with a custom label, that every
placeholder is listed under `merge`, and that every `templateKey` an acceptance scenario uses is
defined here.
