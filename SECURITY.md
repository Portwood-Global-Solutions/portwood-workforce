# Security policy

Portwood Workforce holds volunteer data, including data about minors, so we take security reports seriously.

## Report a problem privately

**Please do not open a public issue, discussion, or pull request for a security problem.**

Report it through GitHub's private vulnerability reporting:

1. Go to the [Security tab](../../security) of this repository.
2. Click **Report a vulnerability**.
3. Tell us the steps to reproduce it, the version or commit, and what someone could do with it.

If you cannot use GitHub, email **security@portwood.dev** with `[SECURITY] Portwood Workforce` in the subject.

Use made-up data in your report. Never send real volunteer records.

## What happens next

- We confirm we got your report within 3 business days.
- We work with you to understand and fix it, and we keep you updated.
- We fix it in a patch release and publish a GitHub security advisory.
- We credit you in the advisory and release notes, unless you would rather stay anonymous.

We will not take legal action against anyone who reports a problem in good faith and follows this policy.

## Supported versions

Portwood Workforce is in development and has no release yet. Once it does, this table lists which versions get security fixes.

| Version | Supported |
| --- | --- |
| Unreleased (`main`) | Yes |

## How Portwood is built to be safe

- **No outside connections.** No callouts and no telemetry; data stays in the org. The optional Email Connectors package is the only exception, and it is off by default.
- **User mode.** Queries and changes run in user mode, so object and field permissions and sharing apply. Sharing filters the records a query reads, not the records their lookups point at: a user-mode query still answers a lookup's parent fields, such as a person's name, for a parent the user cannot open. So Portwood shows a lookup parent's fields only after the shared check `PW_ReadableRecords` says the user can read that parent; otherwise the field is blank (finding RT-45). Never use `UserRecordAccess` to decide whether a user can read a record: PLC-006 found that `HasReadAccess` is true for a record a restriction rule hides. Use `PW_ReadableRecords` or a user-mode query of the records themselves (A52).
- **Guest portal.** Guest pages get no object permissions. Every guest request is checked against a signed-in volunteer's session key, which is stored only as a SHA-256 digest, expires, and can be revoked. A volunteer can only see and change their own records. Requests are rate-limited, and unknown and known email addresses get the same answer.
- **Files from the portal.** Portwood titles a file sent from the portal itself, never with the uploaded name. The portal's code never reads a saved file back or changes it; staff open it from the record it belongs to.
- **Code Analyzer at zero.** Every pull request must pass Salesforce Code Analyzer with zero violations and no suppressions.
- **Security tests.** An automated suite tries to read or change other volunteers' records with stolen, expired, and forged sessions on every portal change.
