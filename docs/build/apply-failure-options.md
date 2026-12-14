# Failed public applications: the options (A59 draft)

This page is a draft for the maintainer. It sets out what the Apply page should answer when a public application cannot be saved. It lives on `m0/a59-apply-failure-draft` until the maintainer picks.

## The question

Today `Intake.submitApplication` answers the usual thank-you when the save fails after the checks (RT-30). The thank-you hides whether the email belongs to someone already in the org. But it also tells a person whose application was lost that it went through. INT-017 and INT-018 show staff every loss within a day, whichever option is picked.

Two fixes hold for every option and are already on `m0/slice-plan` as A59 (both options). A PW_Exception raised after the email match answers the thank-you, like any other failure. And the warning for a question mapped to a field answers may not fill is logged in `checkAnswers`, for every applicant.

## Option 1: keep the thank-you

Nothing changes. Every failure from the email match on answers the thank-you. A failure before the match answers today's bare 500 (`PW_Error_Unexpected`).

## Option 2: say so, before the email match only

The draft on this branch. submitApplication splits at the email match.

- **Before the match**: the shape check, the network count, the form read, the answer and file checks, and the email count. Nothing here reads a Contact, so an unexpected failure answers `PW_Error_Int_Not_Saved`: "Your application didn't go through. Please try again, or contact us."
- **From the match on**: the candidates, the link, the new Contact, the application, the As sent answer, the files, the answers, and the outbox row. Every failure answers the thank-you.

The file save cannot answer Not Saved in this order. It touches only the new application, but it runs after the Contact steps. A known person whose application insert fails answers the thank-you and never reaches the files. The same form with a new email reaches them. If a file failure answered Not Saved, that pair would answer differently, and the answer would tell a known email from a new one.

So option 2 mostly turns today's bare 500 into a clear message. It would not have told INT-013's applicants that their files were lost.

## Option 2b: save the application and its files before the match

2b moves every step that does not need the person to before the email match, so a file failure can answer Not Saved too.

### The order

1. The shape check, the network count, the form read, the answer and file checks, and the email count, as in option 2.
2. Set the savepoint.
3. Insert the application with no Applicant. It gets its form, program, chapter, Status Submitted, Source Portal, and Submitted On.
4. Read the application number. Insert the files, published to the application, and read their ContentDocumentLinks (A58).
5. Insert the answers. They point only at the application and its files.
6. The email match: the candidates, the waiting check, the link, and a new Contact when the email is new.
7. Update the application: Applicant, Matched an Existing Person, and Possible Duplicate.
8. The As sent answer (a known person only; a new person's Contact insert balances it, A41) and the outbox row.

A failure in steps 3 to 5 rolls back and answers `PW_Error_Int_Not_Saved`. A failure in steps 6 to 8 rolls back to the savepoint, so the application, its files, and its answers go too, and answers the thank-you. Every failure logs the ERROR entry INT-017 counts, with its step.

### What changes in the score

On top of option 2's changes:

- `score/model/intake.yaml`: `PW_Application__c.PW_Contact__c` (Applicant) drops `required: true`. The database no longer requires it. The help text says Portwood always sets it. Relaxing a required lookup is allowed in an unlocked package upgrade.
- `score/contracts/intake.yaml`: submitApplication's DML budget goes from 8 to 9, the same for known and new emails. SOQL stays at 13: the number read and the link read move earlier and nothing is added. The summary gives the new order. submitPaperApplication keeps today's order.
- INT-013's card: the new order, the update in step 7, and these tests:
    - a file, answer, or application failure answers Not Saved for both emails;
    - a failure after the match leaves no application, file, or answer.
- `score/acceptance/int.feature`: the pair scenario expects Not Saved, not the thank-you, when the file, the answers, or the application cannot be saved. A new scenario checks that no committed application lacks an Applicant.
- INT-017: the Lost part also counts committed applications with no Applicant. The review queue's warning then shows any that slip in from outside Portwood.

### Security consequences

- **No new way to tell emails apart.** Steps 3 to 5 depend only on the form and what was typed. Every step that reads or locks a Contact still comes after them and still answers the thank-you.
- **An application row with no Applicant, for a moment.** It exists only inside the guest's transaction. Salesforce never shows uncommitted rows to anyone else, and a failure after the match rolls it back.
- **The database guard is gone for everyone.** Anyone with Create on applications through the API or the standard record page could save one with no Applicant. A validation rule cannot put the guard back, because it would also stop step 3. Mitigations: Applicant stays required on the page layouts and in every Portwood write path, and INT-017 counts any committed application with no Applicant.
- **The org's own automation sees the gap.** A flow or trigger the org adds on application insert now runs on a row with no Applicant. If it assumes one, it fails. That happens before the match, so it answers Not Saved for everyone: loud, not silent. Automation on application update now also runs once per public application, when step 7 sets the Applicant.

### Data consequences

- **Field history.** Applicant tracks history, so every public application records one change from blank to the person, made by the site's user. Staff will see that line on every public application.
- **Application numbers.** The number is taken at step 3. A rollback leaves a gap, as failures do today.
- **Files and answers** belong to the application from the start, as today. Their sharing follows the application.
- **Matched an Existing Person and Possible Duplicate** are set by the update, not the insert. Nothing reads them before the commit.

### Work and timing

Everyone does one more DML statement, so known and new emails still match (INT-014). What stays from both other options: when another transaction holds a known Contact's row, or the org refuses every new Contact, one request stops early. Both answer the thank-you, but the stopped one does less work and may take longer (a row lock waits up to about 10 seconds).

### What 2b buys

A failure in the application, its files, or its answers, such as INT-013's file bug, tells every applicant alike to try again. A failure in the Contact steps still answers the thank-you, and staff still see it on the review queue.
