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
| `optOut` | yes | `urgent` (sent at once to anyone with an address: no opt-out and no quiet hours; only for sign-in and email-change mail, which PortalIdentity sends through `PW_MessagingSendsService.sendUrgent`; `sendTemplated` refuses it, and the Code Analyzer rule `PW_UrgentMailOnlyFromIdentity` fails a call to `sendUrgent` outside `force-app/core/identity` (A29)), `transactional` (always sent: confirmations, links a person asked for, safety), `reminder` (skipped when the person turned reminders off), `operational` (skipped for Email Opt Out and Preferred Channel Portal Only; quiet hours apply; a News bulk send also needs News Email Opt-In, checked by the Broadcasts part), or `news` (skipped unless the person opted in to email). |
| `merge` | yes | The merge values the sender passes in `mergeValues`. Every `{name}` in the subject and body must be listed. An entry is a name, or `{ name: loginLink, secret: true }` for a value that signs someone in or proves who they are. |
| `conversation` | no | `true` for one person writing to another (A21: `PW_Staff_Reply`). The logged Message body is the `message` merge value only, not the built email; it is never held for quiet hours or the daily limit, and at the daily limit its row fails with `PW_Error_Msg_Daily_Limit`. Like `urgent` mail, it is sent even when the person has Email Opt Out or Preferred Channel Portal Only (A22), because it answers their own message. It lists `message` under `merge`, has no secret value, and is `transactional`. The sender passes `TemplatedSend.threadRef` so the Message joins its thread. |
| `subject`, `body` | yes | Label keys in `score/labels/email-<contract>.yaml`. Each label needs a `customLabel` (`PW_Email_<Words>_Subject`, `PW_Email_<Words>_Body`), because Apex reads it. The body is one short paragraph of plain text with no line breaks (the validator rejects them: a line break in a catalog string leaves part of the built Console bundle without a source map); Messaging adds the greeting, the organization's logo and name, and the footer with the unsubscribe link. |

**Secret merge values reach only the sent email.** Messaging puts a secret value into the email it
sends and nowhere else: the Message it logs (`PW_Message__c.PW_Body__c`), the error log, and debug
output get the label `email.hiddenValue` ("(hidden for security)") in its place, so nobody who can
read Messages can sign in as the person or approve their email change (RT-18). An email that carries a
secret value is never held for quiet hours or the daily limit: it is sent at once, or its row fails.

The secret names are `loginLink`, `loginDigits`, `joinLink`, `approveLink`, `verifyLink`, `myDataLink`,
`manageLink`, `actionKey`, `confirmLink`, `cancelLink`, `formLink` (the single-use reference form), and
`inviteLink` (a one-click shift invite) (`SECRET_MERGE_NAMES` in `tools/generators/contracts/lib/score.ts`;
Messaging keeps the same list until a generated catalog replaces it). Each is marked secret wherever it
appears, and only these may be. A value named like a key or code (ending in `Digits`, `Key`, `Token`,
`Code`, or `Secret`), and every link (ending in `Link`) in a template PortalIdentity sends or one that
is `urgent`, must be secret, so a new one goes on the list first.

**Merge values are text, never markup.** Messaging HTML-escapes every merge value. A value a person
typed, the merge value `note`, also loses its links (http, https, www, and mailto addresses, and any
anchor), so a message can carry only the links its template puts there.

`npm run contracts:validate` checks every template: the key's shape, the audience and opt-out
values, that each `sentBy` operation exists, the secret rules above (and that only PortalIdentity
sends `urgent` templates), that both labels exist with a custom label, that every
placeholder is listed under `merge`, and that every `templateKey` an acceptance scenario uses is
defined here.
