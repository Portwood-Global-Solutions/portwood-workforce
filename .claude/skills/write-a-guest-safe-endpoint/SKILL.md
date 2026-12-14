---
name: write-a-guest-safe-endpoint
description: Write an Apex method the volunteer portal calls as a guest user, following Portwood's guest security rules. Use for any PW_Guest*Controller method or other code reachable without a Salesforce login.
---

# Write a guest-safe endpoint

Guest code is the riskiest code in Portwood. Follow every step; the red team reviews every portal pull request.

## Recipe

1. **Start from the contract.** The operation must exist in `score/contracts/<module>.yaml` with `callers` including the guest token (or lead token). Its inputs, outputs, errors, and governor budget come from there. No contract, no code: ask the conductor.
2. **Name and header.** The class is `PW_Guest<Thing>Controller`, declared `without sharing`, with a header comment that says why it runs in system mode and what it may touch.
3. **Resolve the volunteer first.** Every method, except the published-content reads (opportunities, events, the apply form), begins with:

    ```apex
    PW_Identity identity = PW_IdentityResolver.resolve(sessionKey);
    ```

    It throws `PW_Exception.NotAuthorized` on a missing, expired, revoked, or forged key. Let it fail closed. Never check which identity mode is on. API: see `force-app/core/main/default/classes/PW_IdentityResolver.cls`.
4. **Validate every input.** Check type, length, and format. Never trust an Id from the client: confirm each Id belongs to `identity.contactId` or to a group, household, or led shift it may act for, using a selector query with bind variables.
5. **Rate-limit.** Call `PW_RateLimiter.check(key, max, windowSeconds)` per email and per IP where the contract says so. See `force-app/core/main/default/classes/PW_RateLimiter.cls`.
6. **Same answer for everyone.** For email-based requests, return the same content and take the same time for known and unknown emails.
7. **Return DTOs only.** Build an inner DTO class with an explicit allow-list of fields. Never return an SObject or a map built from one.
8. **Queries and DML** go through a `PW_*Selector` and the service layer, with binds only. No dynamic SOQL from input.
9. **Files.** A file the site guest saves belongs to the site's default owner at once (A58). After that the guest cannot read it or change it, even `WITH SYSTEM_MODE` in a `without sharing` class: a query of `ContentVersion` or `ContentDocument` answers no rows, and an update fails with INSUFFICIENT_ACCESS. A file someone else saved, such as the logo, is the same. So guest code never queries or updates a file:
    - Set `Title` and `PathOnClient` at insert, in Portwood's words, never the uploaded name. Read anything the title needs, such as the record number, before the insert.
    - Keep the new `ContentVersion` Id from the insert. When you need the `ContentDocumentId`, read `ContentDocumentLink` by `LinkedEntityId`, the record the file was published to.
    - Keep what a later page shows, such as the file Id and its name, on the parent record.
    - Apex tests run as a user who owns the file, so they cannot catch this. Every guest file path, and every download link the portal shows, also gets a regression step through the real site.
10. **Errors.** Throw `PW_Exception` subtypes with label keys; unexpected errors go to `PW_ErrorLog.log(...)`. Never return a stack trace or record Id in a message.
11. **Permissions.** The guest profile and `PW_Guest` permission set get Apex class access only, never object permissions. Add class access through the permission set fragment for your module (see `tools/generators/` for how fragments assemble).
12. **Tests.** Records from `PW_TestDataFactory`. Cover: valid session; expired, revoked, and forged keys; another volunteer's Id; over-long and malformed input; rate limit hit; and 200-record bulk where the method takes lists. Add the guest security suite cases the card lists (see `tests/` and `score/acceptance/`).
13. **Code Analyzer** at zero with no suppressions, then `git commit -s`.
