# Movement 0 red team: portal sign-in and the guest spike

- **Date**: 2026-12-13
- **Scope**: the identity code on `m0/platform` (`PW_IdentityResolver`, `PW_IdentitySystem`, `PW_MagicLinkService`, `PW_LoginChallengeDomain`, `PW_PortalSessionSelector`, `PW_RateLimiter`, `PW_RateLimitSystem`, `PW_Digest`, `PW_MagicLinkEmailJob`, plus `PW_ErrorLog` and `PW_Admin` where the attacks led there) and the portal spike on `m0/spike` (`force-app/portal`, `tests/spike`, decision record 0001).
- **Method**: code review against the guest attack list, then live attacks on a throwaway Enterprise scratch org holding both branches and a small harness (below), through the portal site's API proxy as the site guest user. The reviewer had the code, not the builders' reasoning.
- **Field names**: judged on logic. Some branch field names predate the rename (`Code_Digest` is becoming `Otp_Digest`); the tests use the names on `m0/platform` and must follow the rename.

## Findings

Severity is security severity. Type says what kind of harm. "Live" means the attack was run against the scratch org and worked.

| ID | Severity | Type | Title | Where | Proven | Status |
| --- | --- | --- | --- | --- | --- | --- |
| RT-01 | **High** | Account takeover | Sign-in codes can be brute-forced: code checks have no per-source limit, every live code is tried on each guess, and limits reset every 15 minutes forever | `PW_MagicLinkService.cls` L106-125, L53-76; `PW_LoginChallengeDomain.cls` L72-95; `PW_RateLimiter.cls` L85-95 | Live + Apex | Fixed, verified (live + Apex); the org-wide part is RT-11 |
| RT-02 | **High** | Account takeover | Portal sessions follow a merged duplicate Contact onto the surviving record, and survive an email change | `PW_Portal_Session__c.PW_Contact__c` (lookup); `PW_IdentityResolver.cls` L66-83; `PW_IdentitySystem.cls` L20-33 | Live + Apex | Fixed, verified (live + Apex) |
| RT-03 | **High** | Availability | Sign-in emails never send: the email job runs as the site guest user, who cannot target the Contact | `PW_MagicLinkService.cls` L74; `PW_MagicLinkEmailJob.cls` L45, L59 | Live | Fixed, verified (live) |
| RT-04 | Medium | Insider impersonation | Portwood Admin can read code digests (reversed offline in 0.3 s) and create or edit sessions and challenges, so staff can sign in as any volunteer | `PW_Admin.permissionset-meta.xml` L44, L69, L74, L104, L139, L148; `PW_LoginChallengeDomain.cls` L37-39 | Live + Apex | Fixed, verified (live + Apex) |
| RT-05 | Medium | Monitoring | Errors raised as the site guest user are silently dropped from the error log | `PW_ErrorLog.cls` L60-69; `PW_JobFinalizer.cls` L22-24; `PW_Guest.permissionset-meta.xml` (spike) | Live + Apex | Fixed, verified (live + Apex) |
| RT-06 | Medium | Account takeover | The large org mode login endpoint has no rate limit, and hands the session-starting frontdoor URL to page script | `PW_GuestSpikeLoginController.cls` L31-58 (spike); `App.tsx` L119-122 (spike) | Live (rate limit) | Open: spike only; rules F1 in decision record 0001; card IDN-006 builds the fix (`PortalIdentity.loginLargeOrg`, `PW_GuestLoginResource`); its scripts are `test.todo` for card IDN-006, and still fail against the spike |
| RT-07 | Medium | Abuse | Sign-in requests can flood one volunteer's inbox (up to 480 emails a day) and use up the org's daily email allowance | `PW_MagicLinkService.cls` L26-29, L70-74; `PW_MagicLinkEmailJob.cls` L45 | Apex (latent until RT-03 is fixed) | Fixed, verified (Apex) |
| RT-08 | Medium | Functional | The emailed sign-in link opens `/volunteervforcesite/sign-in`, which answers 404; outside a site it opens the internal org domain | `PW_MagicLinkService.cls` L163-170 | Live + Apex | Fixed, verified (live + Apex) |
| RT-09 | Low | Robustness | `PW_RateLimiter` throws a raw `DmlException` (duplicate bucket) on concurrent first use of a key; an endpoint that does not catch it answers 500 with a stack trace | `PW_RateLimiter.cls` L45-64; `PW_RateLimitSystem.cls` L31-33 | Live | Fixed, verified (live) |
| RT-10 | Low | Rate-limit bypass | The per-IP request limit is skipped when no IP is passed, and an IPv6 host gets a fresh limit for every address in its /64 | `PW_MagicLinkService.cls` L62-64 | Apex | Fixed, verified (Apex) |
| RT-11 | Medium | Account takeover | Re-test: nothing caps wrong codes across the org, so guesses spread over many volunteers and networks still add up (the org-wide part of RT-01's fix) | `PW_MagicLinkService.cls` L141-174 (fixed branch) | Apex | Fixed, verified (Apex): capped at 4,800 code checks a day for the org; trade-off in note R8 |
| RT-12 | Medium | Availability | Re-test: every anonymous sign-in request, even for a made-up address, uses one of the org's daily async Apex executions | `PW_MagicLinkService.cls` L103-107; `PW_MagicLinkEmailJob.cls` L48-52 (fixed branch) | Apex | Fixed, verified (live + Apex) |
| RT-13 | Low | Account enumeration | Re-test 2: a sign-in request for a volunteer's address locks and writes a row that one for a made-up address does not, so overlapping requests tell the two apart, and single requests still differ by about 8 ms | `PW_SignInLimits.cls` L57-66; `PW_MagicLinkService.cls` L63-68, L91-113 (`106e81b`) | Live + Apex | Fixed, verified (live + Apex) in re-test 3; the fix caused RT-14. Still fixed in re-test 4 |
| RT-14 | **High** | Availability | Re-test 3: every sign-in request, even one its own address or network limit refuses, now locks one org-wide row, so a flood of refused requests from one network slows or fails sign-in from every network and can use up the org's limit on long-running requests | `PW_SignInLimits.cls` L57-74; `PW_RateLimiter.cls` L64-67; `PW_RateLimitSystem.cls` L24 (`9aebdb8`) | Live | Fixed, verified (live + Apex) in re-test 4; requests their own limits allow still queue: RT-15 |
| RT-15 | Medium | Availability | Re-test 4: every sign-in request its own limits allow still holds one org-wide row while it makes its challenge, so a flood spread over a few hundred IPv4 addresses slows sign-in for everyone and can use up the org's limit on long-running requests | `PW_RateLimiter.cls` L80-90; `PW_SignInLimits.cls` L73-76; `PW_MagicLinkService.cls` L95-121, L243-249 (`57cfefa`) | Live (simulated networks) | Fixed, verified (live + Apex) in re-test 5, except while the org's email count sits just under a warning threshold: RT-16 |
| RT-16 | Medium | Availability | Re-test 5: while the org's daily email count is within 16 of the 80% mark or of the cap, every sign-in request locks one warning-marker row as it ends, so a flood of made-up addresses spread over many networks queues again and can use up the org's limit on long-running requests | `PW_SharedLimit.cls` L98-116; `PW_SignInLimits.cls` L96-109, L201-205 (`20d60ba`) | Live (simulated networks) | Open: needs a fix, or the product owner's written acceptance, before a portal goes live |
| RT-17 | Low | Account takeover | Re-test 5: a wrong code compared just as the org's wrong-code limit fills is refused and undone, its try on the code included, so the limit bounds counted wrong codes but not compared ones: each address with a live code gets one uncounted guess each time the limit fills | `PW_MagicLinkService.cls` L165-186; `PW_SignInLimits.cls` L119-168; `PW_SharedLimit.cls` L80-86 (`20d60ba`) | Live (simulated networks) | Open: Low; raises note R8's ceiling by up to about half |
| RT-18 | Medium | Insider impersonation | Planned identity mail would log its secrets: sign-in codes and links, and email-change links, would be stored in the Message log staff can read, and a held send would keep them until it went out; the address-change mail could wait for quiet hours or be skipped for an opt-out | `score/templates/portal-identity.yaml`; `PW_MessagingSendsComposer.cls` (MSG-001 branch, before merge) | Review | Open: owner MSG-001. Secret merge values and the `urgent` class are in the score, and the template validator checks them. A29: MSG-013 enforces in code that only PortalIdentity sends urgent mail |
| RT-19 | **High** | Fraud | A portal login can approve and re-price its own expense claim, and clear its payout link to be paid again: portal had Create, Read, and Edit on claims, and Status, Person, Date, and Category are required fields that field permissions can't lock | `score/model/provider-slots.yaml` (`portal: CRE` on `PW_Expense_Claim__c`); no trigger or validation rule on the object | Review | Open: the score now gives the portal Read only and makes Amount, the receipt, Approved By, and Payout system-managed; owner PRV-016 (`PW_ExpenseClaimGuard`) |
| RT-20 | **High** | Double payment | Shift stipends and claims can be paid twice: a Failed or deleted batch no longer counts as covering its period, one failed payout fails the whole batch, coordinators could edit and delete batches and payouts, and two builds at once both pay | `PW_ProviderSlotsStipendsSelector.cls` L132; `PW_ProviderSlotsStipendsService.cls` L469-475; `PW_ProviderSlotsStipendsSystem.cls` L334-339 (PRV-004 and PRV-012 branches) | Review | Open: the score makes Payout Batch and Payout read-only to people, adds the unique Covered Period and Stipend Paid In on Assignment; owner PRV-017 |
| RT-21 | **High** (Medium today) | Forgery | Staff and portal users could create and read `PW_Provider_Request__e`, so they could forge a pay request an adapter acts on, and read every request in the org; events carried no signature | `score/model/provider-slots.yaml` (event access, PRV-002 branch); `PW_Grants_Admin_Coord_Event_Safety_Portal.permissionset-meta.xml` L7-11 (branch) | Review | Open: the score gives no person Create or Read on the event and adds Signature; owner PRV-013 (outbox, signed publish from its change-event trigger as the Automated Process user, A33; the admin turns on Change Data Capture for the outbox through Set up Portwood, SET-013 and SET-014, A34) |
| RT-22 | Medium | Fraud | A Mileage claim takes the client's amount when no mileage rule is in effect on its date, needs no receipt, and has no earliest date | `PW_ProviderSlotsStipendsService.cls` L241, L246-248; `PW_ProviderSlotsStipendsSystem.cls` L55-56, L84-98 (PRV-004 branch) | Review | Open: owner PRV-016; the contract bounds dates, miles, and amounts |
| RT-23 | Medium | Control bypass | The yearly-limit note can be dodged by approving claims one call at a time: approved, unpaid claims don't count, and the year is today's, not the claim's | `PW_ProviderSlotsStipendsService.cls` L345, L384-390; `PW_ProviderSlotsStipendsSelector.cls` L169-184 (PRV-004 branch) | Review | Open: owner PRV-016 |
| RT-24 | Medium | Missing approval | Payout requests go out while the batch is still Draft, flagged payouts included; Approved, Approved By, and Approved On are never checked | `PW_ProviderSlotsStipendsService.cls` L409-436; `PW_ProviderSlotsStipendsSystem.cls` L161-183 (PRV-004 branch) | Review | Open: owners PRV-017 (`approvePayoutBatch`) and PRV-018 (the Approve button) |
| RT-25 | Medium | Payment integrity | A Paid payment result of any amount, even 0.01 or negative, confirms the registration and overwrites Amount; refunds have no upper bound | `PW_ProviderSlotsPaymentsSystem.cls` L321-344 (PRV-003 branch) | Review | Open: the score adds Amount Received and makes Refunded Amount system-managed; owner PRV-014 |
| RT-26 | Medium | Abuse | The portal expense-claim endpoint has no rate limit, checks a receipt by its file name only, and uses the uploaded name as the file title | `PW_ProviderSlotsStipendsService.cls` L31-32, L70-92; `PW_ProviderSlotsStipendsSystem.cls` L129-152 (PRV-004 branch) | Review | Open: owner PRV-016 |
| RT-27 | Medium | Control bypass | Safety officers can set a check's Status without a provider result or the notice wait, and stamp consent; consent from any earlier check or package counts forever | `score/model/provider-slots.yaml` (`safetyOfficer: CREV` on `PW_Background_Check__c`); `PW_ProviderSlotsChecksService.cls` L287 (PRV-002 branch) | Review | Open: the score makes consent, package, provider, and dates system-managed; owner PRV-015 (`PW_BackgroundCheckGuard`) |
| RT-28 | Medium | Insider fraud | Coordinators can edit a payout's amount, person, or status after the yearly-limit check, or create one by hand, and the CSV pays the edited values | `score/model/provider-slots.yaml` (`coordinator: CRED` on `PW_Payout__c`); `PW_ProviderSlotsStipendsService.cls` L157-197 (branch) | Review | Open: the score makes Payout read-only to people; owner PRV-017 checks it |
| RT-29 | Low | Hardening | `requestCheckout` publishes directly (against A22) and doesn't scope Registration Ids to a person (A14); the payout CSV holds Correlation IDs; `sendTestRequest` has no admin check | `PW_ProviderSlotsPaymentsSystem.cls` L139; `PW_ProviderSlotsPaymentsService.cls` L34-39; `PW_ProviderSlotsSlotsService.cls` L96-110 (branches) | Review | Open: owners PRV-014 (checkout, test request) and PRV-017 (CSV); the EVT-003 caller must check the Registrations are the person's own |
| RT-30 | **High** | Availability, enumeration | A public application from someone the org's duplicate rules see as a near match (the same name, a shared phone) fails with DUPLICATES_DETECTED: the application is lost, and the guest's 500 says a similar person is in the org | `PW_IntakeApplicationsSubmission.cls`, the new Contact insert, with no DMLOptions (INT-010 branch) | Live (INT-RT-07) | Open: owner INT-012 (allowSave, Possible Duplicate, a Block rule links to the matched person, any other failure answers the usual thank-you) |
| RT-31 | Medium | Stored content | A File answer is saved whatever it is (an HTML page, an SVG with script, a program) as a file on the application that reviewers open, titled with the uploaded name | `PW_IntakeApplicationsSubmission.cls` (`saveFiles`) and `PW_IntakeApplicationsAnswers.cls` (INT-010 branch) | Test (INT-RT-01) | Open: owner INT-013 (PDF, PNG, JPEG, GIF, and HEIC only, by their first bytes; Portwood sets the title) |
| RT-32 | Medium | Validation bypass | A file sent on a question that is not a File question is saved, and counts as the answer to a required text question | `PW_IntakeApplicationsAnswers.cls` (INT-010 branch) | Test (INT-RT-02) | Open: owner INT-013 |
| RT-33 | Medium | Integrity | The applicant's Contacts are read with Email OR Phone OR Last Name, oldest first, LIMIT 1000, so 1,000 namesakes push the Contact with the applicant's own email out, and a second Contact is made | `PW_IntakeApplicationsSelector.cls` (`MAX_CANDIDATES` and the candidates query; INT-010 branch) | Test (INT-RT-04) | Open: owner INT-012 (the email match is its own query, first) |
| RT-34 | Low-Medium | Enumeration (timing) | An unknown email inserts a Contact and runs the household step; a known one does neither, so the time to answer tells whether an email is in the org | `PW_IntakeApplicationsSubmission.cls`; `PW_ContactTriggerHandler.cls` (household step) | Test (INT-RT-03) | Open: owner INT-014 (the household step moves to the follow-up; a known applicant's application saves an As sent answer in its place) |
| RT-35 | Medium | Integrity | A paper application matched Contacts in user mode, so a staff member who could not open the existing person made a second Contact for the same email | `PW_IntakeApplicationsService.cls` (`submitPaperApplication`) (INT-002) | Test (INT-RT-06) | Fixed by INT-008 (live); re-run `rtAPaperApplicationNeverMakesASecondContactForTheSameEmail` there |
| RT-36 | Medium | Control bypass | Approving a person whose Volunteer Status is Do Not Place approved them and sent the welcome email, against contract A36 | `PW_IntakeApplicationsDecisions.cls` (INT-002) | Test (INT-RT-05) | Fixed by INT-008 (live); re-run `rtADoNotPlacePersonIsNotApproved` there |
| RT-37 | Low | Abuse | The per-network and per-email limits are counted before the form is read, so a stranger can use up a person's applications for the day with a closed or made-up form; the per-email key ignores plus-addressing; a second application while one waits is saved as new | `PW_IntakeApplicationsService.cls` (`countTry`) (INT-010 branch) | Review | Open: owner INT-015 |
| RT-38 | Low | Bot check bypass | Fastest Human Form is timed from `startedAt`, which the page sends, so a script sets it to two minutes ago; the honeypot path answers before any query, so its speed tells a bot it was caught | `PW_IntakeApplicationsService.cls` (`looksAutomated`) (INT-010 branch) | Review | Open: owner INT-016 (a server-made `formStamp` with a keyed check) |
| RT-39 | High | Account takeover | A portal group leader's Add member made a Contact with any email, an existing volunteer's included; sign-in took the most recently changed Contact for an email, so the volunteer's own link then signed in to the leader-made Contact | `PW_GroupsGroupsService.cls` (`addMyGroupMembers`) (GRP-001); `PW_IdentitySystem.cls` (`contactIdsByEmail`) | Test (GRP-RT-01) | Open: owners GRP-017 (refuse a used email, 5 tries a day) and IDN-014 (the oldest Contact wins) |
| RT-40 | High | Safeguarding | A group leader who is a minor became the Guardian of each child they added (`guardianForNewMinors` used the leader's Contact with no age check) | `PW_GroupsGroupsPlan.cls` (GRP-001) | Test (GRP-RT-02) | Open: owner GRP-017 (only an adult leader is made a guardian) |
| RT-41 | Medium | Information leak | An Id outside the leader's group (or a requirement that is not the volunteer's) answered 401 Not_Authorized, which signed the person out and told them the Id exists; staff `saveGroup` and `addMembers` answered Validation for Ids sharing hides | `PW_GroupsGroupsService.cls`, `PW_GroupsGroupsSystem.cls` (`memberOf`), `PW_GroupsRequirementsService.cls` (GRP-001, GRP-003) | Test (GRP-RT-03) | Open: owners GRP-017 and GRP-019 (404 Not_Found, the same as a missing Id, A21) |
| RT-42 | Medium | Abuse | A portal leader could make 20 Contacts a call with no daily limit, and `getMyGroup` read every member with no cap | `PW_GroupsGroupsService.cls`, `PW_GroupsGroupsSystem.cls` (GRP-001) | Review | Open: owner GRP-018 (10 calls a day that make people; 200 members answered, all counted) |
| RT-43 | Medium | Safeguarding | A child added with no birthdate skipped the under-13 and guardian rules | `PW_GroupsGroupsRules.cls` (GRP-001) | Review | Open: owner GRP-018 (the portal needs a birthdate for each new person) |
| RT-44 | Low | Privilege | A portal leader could add someone with role Leader | `PW_GroupsGroupsRules.cls` (GRP-001) | Review | Open: owner GRP-018 (the portal takes Member or Minor only) |
| RT-45 | Medium | Information leak | A user-mode query answers a lookup's parent fields (such as `PW_Contact__r.Name`) for a parent the caller cannot open: sharing filters the rows of the object queried, not the records its lookups point at | 25 selectors in 19 areas (Details) | Test (PRV-021) | Open: owner PLT-019 (`PW_ReadableRecords`), then each area's catch-up |
| RT-46 | Medium | Weak secret | The calendar feed key was HMAC(Contact Id, pepper): one fixed key per volunteer that could not be revoked or replaced, on a class the guest user calls | `PW_MessagingPreferencesService.cls` (`getMyCalendarFeed`, `renderCalendarFeed`) (MSG-003) | Review + Apex | Fixed (MSG-003, A47): `PW_RedTeamCalendarFeedTest` rt46a-rt46i pass; the conductor runs `scripts/migrations/a47-clear-old-calendar-feeds.apex` to clear old digests |
| RT-47 | Low | Input handling | The feed took the key from the last path segment only, so `/calendar/<anything>/<key>.ics` and other extra segments served the feed, and keys of any shape reached the Contact lookup | `PW_GuestCalendarFeedResource.cls` (`feed`) (MSG-003) | Apex | Fixed (MSG-003): the key is everything after `/portwood/v1/calendar/` and must be 43 base64url characters; `rt47MalformedOversizedAndTraversingKeysAnswerNotFound` passes |

**Gate 0**: at first report, RT-01, RT-02, and RT-03 were open highs and blocked the gate. **Re-test (below): all three are fixed and verified; no high or critical is open, so the red team no longer blocks Gate 0.** **Re-test 2: RT-11 and RT-12 are fixed and verified, so no medium is open in shipped code. At that point nothing blocked merging `m0/security-fixes` into main.** Open: RT-06 (spike only, carried as rules for the portal card) and RT-13 (Low, found in re-test 2). **Re-test 3: RT-13 is fixed, but its fix introduced RT-14, a High: one network can slow or stop sign-in for the whole org, and with enough concurrent requests hit the org's limit on long-running requests, which refuses everyone's requests. RT-14 blocks merging `m0/security-fixes` into main until it is fixed.** **Re-test 4: RT-14 is fixed and verified, and no high is open, so no finding blocks merging `m0/security-fixes` into main.** The risk the builder accepted with the fix is RT-15 (Medium): requests that pass their own limits still go through the org one at a time, so a flood from a few hundred IPv4 addresses does what RT-14 did from one. It needs a fix, or the product owner's written acceptance, before a portal goes live. **Re-test 5 (`20d60ba`): RT-15 is fixed and RT-13 and RT-14 stay fixed, and no high is open. One medium is open: RT-16, which brings RT-15's queue back while the org's email count sits in one of two 16-email bands just under a warning threshold. Under the rule used so far it does not block the merge; it needs a fix (small) or the product owner's written acceptance before a portal goes live.** Also open: RT-17 (Low), RT-06 (portal card), and the choice of 8-digit codes (note R8).

Paths are relative to `force-app/core/main/default/` on `m0/platform` (classes under `classes/`, objects under `objects/`, permission sets under `permissionsets/`) and to `force-app/portal/main/default/` on `m0/spike` for spike files. Line numbers are from `m0/platform` at `341bdab` and `m0/spike` at `59fd079`, except RT-11 and RT-12, which are from `m0/security-fixes` at `001c236`, RT-13, from `106e81b`, RT-14, from `9aebdb8`, RT-15, from `57cfefa`, and RT-16 and RT-17, from `20d60ba`.

## Re-test: `m0/security-fixes` (2026-12-13)

**Scope.** The fix commit `001c236` on `m0/security-fixes`, read as a diff from the merge of `m0/redteam` (`3dba632`), with the code and not the builder's reasoning. The branch's `force-app/core`, the red team harness, and the red team tests were deployed to the original red team scratch org (keeping the spike portal there) and then to a fresh scratch org set up the same way. Both suites ran on both.

**Changes the builder made to the red team tests.** None weakens what a test proves.

| Change | Verdict |
| --- | --- |
| `PW_Code_Digest__c` renamed `PW_Otp_Digest__c` in the tests | Rename only. |
| `rt02...` merges into `new Contact(Id = ...)` instead of the factory's record | Same merge, same assertion. |
| `rt01CodeChecksAreLimitedPerSourceNotOnlyPerAddress` sets `RestContext.request.remoteAddress` | What the test asked a fix to do: the source comes from the platform. |
| `[RT-05]` logs through `PW_ErrorLog` as the guest and looks for the `PW_Error_Log__c` row, instead of a raw `EventBus.publish` | Stronger: it checks the row staff read. The raw publish is still refused for the guest, by design. |
| `[RT-08]` asks the harness for the link `signInUrl` builds in guest Apex, fetches it, and refuses the Visualforce path and the org domain | Stronger: it tests the real link, not a copy of its old formula. |
| Guards seed through `PW_RedTeamSeed` and revoke through `PW_MagicLinkService.revokeForContacts` | Same checks; anonymous Apex can no longer write sessions (RT-04). |
| New `[RT-06] ... must not hand a frontdoor URL to page script` | Adds coverage. Red against the spike, as it should be. |

The red team then tightened its own tests: `[RT-03]` also requires the org's email count to rise and the email job to log no problem (a job that completes but skips the send passed the old check), the guest API guard also tries to read the pepper, `rt04StaffCannotReadThePepperOrRestampOrRestoreSessions` was added, and the harness copy of the email labels was removed (it would have replaced the real text in core).

**Results.**

| Suite | Original red team org | Fresh scratch org |
| --- | --- | --- |
| Apex (`PW_RedTeamSignInTest`, `PW_RedTeamSessionTest`) | 13 of 15 pass; `rt11` and `rt12` fail (new findings) | 13 of 15 pass; `rt11` and `rt12` fail (new findings) |
| Live (`tests/security/api`) | 18 of 20 pass; the two `[RT-06]` scripts fail against the spike; the tightened `[RT-03]` could not run after the org's daily email allowance was used up (see below) | 18 of 20 pass, including the tightened `[RT-03]` (the org's email count rose and the job logged nothing); the two `[RT-06]` scripts fail against the spike |

In the original org, before the tightened check, the `[RT-03]` script passed and the org's daily email count went from 0 to 18 during the run, where every job before the fix had failed and sent nothing.

**Variants tried against the fixes.**

| Variant | Result | Evidence |
| --- | --- | --- |
| Spread code guesses over many addresses from one network | Holds: 30 checks per network per 15 minutes, across all addresses, and only the newest code of an address is tried | `[RT-01]` scripts; `rt01...` tests |
| Spread code guesses over many addresses and many networks | **Not capped: RT-11** (capped in re-test 2) | `rt11WrongCodesAreCappedAcrossTheWholeOrg` |
| Read the pepper as a Portwood Admin or through the guest API | Holds: refused in user mode and through the site API. A System Administrator can read it (note R1) | `rt04StaffCannotReadThePepperOrRestampOrRestoreSessions`; standard-API guard |
| Copy a code digest out and reverse it | Holds: the digest is an HMAC keyed with the pepper, and staff cannot read digests | `[RT-04]` script; `rt04...` tests |
| Bring back a revoked session | Holds: no permission set may edit sessions; the session touch writes only Last Used, so a revoke made at the same moment is never undone | `rt04StaffCannot...`; revoked guard |
| Restamp a session onto another volunteer | Holds: staff cannot edit sessions, and a session moved by a merge (or with its trigger bypassed) still fails the check against the Contact and email address it was issued for | `rt04StaffCannot...`; `rt02...` tests and scripts |
| The guest still sends the email as itself (RT-03) | Holds: the job still runs as the guest, but addresses the email to an address read in system mode, only when it still matches what was typed; the guest still cannot read Contacts | `[RT-03]` script; `rt03Guard...` |
| Email caps | Hold: 5 per 15 minutes and 10 a day per address, 1,000 a day for the org, and a reserve before sending. The caps can be used to stop sign-in email (note R3) | `rt07...`; review |
| Point Portal Address elsewhere | Possible only with Customize Application, which can already rewrite the email labels. Any https host is accepted (note R2; fixed in re-test 2) | Review |

## Re-test 2: `m0/security-fixes` at `106e81b` (2026-12-13)

**Scope.** The builder's answer to RT-11, RT-12, R2, and the RT-06 scripts: commit `106e81b`, read as a diff from `69ffd62`, with the code and not the builder's reasoning. New pieces: `PW_SignInLimits` (the two org-wide limits), `PW_RateLimiter` rules that count only after every other rule allows (`afterOthers`) and can be given back (`refund`), `PW_PortalAddress`, a fixed 14 ms wait for requests that send no email, and `tools/generators/security-todo`. The branch's `force-app/core`, the spike portal, the harness, and the red team tests went to a fresh scratch org (the earlier orgs had used up their 15 emails for the day). Both suites ran there.

**Changes to tests.** None weakens what a test proves.

| Change | Verdict |
| --- | --- |
| `knownAndUnknownAddressesGetTheSameResult` expects 1 queued job instead of 2 | Not a weakening. The 2 was the old design (a job for every request, the cause of RT-12). The test still needs byte-identical answers and a stored challenge for both addresses. It never checked timing, and nothing checks the new 14 ms wait; `rt13...` now checks that both paths do the same database work. |
| The two `[RT-06]` scripts are `test.todo`, tagged `@card:IDN-006` (first `@card:POR-001`) | Accepted. They still run and still fail against the spike (node reports them as TODO), and RT-06 stays Open in this report. `npm run generate:check` fails if IDN-006 is marked `status: done` while they are todo. Gaps in that check are in note R9. |
| `PW_MagicLinkServiceAbuseTest` header; new tests in it, `PW_RateLimiterTest`, and `PW_PortalAddressTest` | Coverage added; no assertion removed. |

**Results (fresh scratch org).**

| Suite | Result |
| --- | --- |
| Red team Apex (`PW_RedTeamSignInTest`, `PW_RedTeamSessionTest`) | 16 of 17 pass. `rt11` and `rt12` now pass. `rt13` fails (new finding). The new guard `r2PortalAddressStaysOnTheOrgsOwnSiteHosts` passes. |
| The builder's sign-in tests (`PW_MagicLinkServiceTest`, `PW_MagicLinkServiceAbuseTest`, `PW_PortalAddressTest`, `PW_RateLimiterTest`, `PW_MagicLinkEmailJobTest`) | 44 of 44 pass. |
| Live (`tests/security/api`) | 18 pass, 0 fail, 2 todo. The todo pair is `[RT-06]`, still red against the spike. The tightened `[RT-03]` passed: the org's email count rose and the job logged nothing. |

After the live runs the org held 257 challenges with no Contact and 281 with one, against 279 completed email jobs (two challenges were seeded without a request). So no job ran for a made-up address (RT-12).

**Timing (is the 14 ms wait enough?).** No; see RT-13.

| Check | Result |
| --- | --- |
| Single requests, from outside, through the site | Two runs of 120 known and 120 unknown addresses in random order: known was slower by 6.9 ms (95% interval 2.6 to 13.1) and 8.8 ms (3.0 to 14.8), on medians near 230 ms. The wait was tuned on Apex time; it does not cover saving the queued job when the request commits, or the extra row the known path writes. The live `[guard]` (14 pairs, 40 ms bound) is too coarse to see this. Hard to use alone: an address can be asked 10 times a day, each ask for a real volunteer emails them, and telling 8 ms apart in a 30 ms spread takes on the order of 70 asks per address. |
| Overlapping requests | A known address locks the org's daily email row (`request:all:day`); a made-up address never touches it. With one known-address request held open for 7 s (anonymous Apex, scratch org), a second known address waited 3,132 and 3,274 ms, and a made-up address answered in 115 and 108 ms. In real traffic each request holds the row for about 100 ms, and an attacker can keep it busy from a second network with addresses they own. |
| Email cap reached | A known address then issues a challenge with no Contact and waits, like a made-up one, but still locks and counts the org row, so the overlap test above still separates them. The answer does not change. |
| Cost of the wait | 14 ms of CPU for each request that sends no email. Harmless. |

**Lockout trade-offs.** Both org-wide limits fail closed for everyone, which is the safe direction for takeover but cheap to trigger. Neither blocks the merge; notes R8 and R3 have the numbers and suggestions.

- *Wrong Codes per 15 Minutes (50).* Two networks (two IPv4 addresses, or two IPv6 /64s) and made-up addresses keep code sign-in off for the whole org around the clock: about 50 requests every 15 minutes, no knowledge needed. Links and existing sessions keep working.
- *Sign-In Emails per Day (1,000).* About 100 real volunteer addresses, asked 10 times each, use it up; then no one gets a new code or link until the window ends, up to 24 hours later. Each of those asks emails a real volunteer, so it is loud.

**Portal Address (R2).** Holds. Each address below was refused by `isOrgSiteAddress` (Apex guard) and, where marked live, set as Portal Address in the scratch org, after which guest Apex built no sign-in link. The org's own site address was accepted, and guest Apex built the link from it, which also shows the guest can read the `Domain` table in system mode.

| Attempt | Result |
| --- | --- |
| `http://` downgrade | Refused (live + Apex) |
| Subdomain `evil.<site-host>` | Refused (live + Apex) |
| Look-alike `<my-domain>-evil.<shared domain>`, or another org's site on the same shared domain | Refused (live + Apex) |
| Suffix `<site-host>.evil.example` | Refused (Apex) |
| Trailing dot `<site-host>.` | Refused (live + Apex) |
| Port, user name (`<site-host>@evil.example`), backslash, `%2F@`, a line break | Refused (Apex) |
| The org's Salesforce Sites domain (`<my-domain>.scratch.my.salesforce-sites.com`) | Accepted (live). It is the org's own host, so no link value leaves the org, but it does not serve the portal, so links would break (RT-08's symptom). See note R2. |

## Re-test 3: `m0/security-fixes` at `9aebdb8` (2026-12-13)

**Scope.** The builder's answer to RT-13 and notes R2, R3, and R9: commit `9aebdb8`, read as a diff from `939719d`, with the code and not the builder's reasoning. Every sign-in request now locks and saves the org's daily email row, and an unknown address saves it with nothing added (`countNothing`). The wait is 18 ms, tuned end to end. Portal Address accepts only the domains of the portal site (`DomainSite`). 20% of Sign-In Emails per Day is kept for each address's first email of the day; requests the cap refuses are not counted; past the cap no challenge is made, so nothing already sent is cancelled. The `test.todo` check now parses TypeScript and ties each todo to an Open finding. Everything ran in a fresh scratch org.

**Changes to tests.** None weakens what a test proves.

| Change | Verdict |
| --- | --- |
| `[RT-04]`: the early `return` when the digest cannot be read is gone. The script now goes on with empty digests, skips the reversal, and signs in with an empty code, then makes the same final assertion | Proves the same thing. In the secure case the empty code can never sign in (`exchangeCode` refused anything that was not 6 digits, before any count; since IDN-009 a code that is not 8 digits, the empty one included, is counted as a wrong code and still matches nothing), so the test passes as before. If a digest is readable, the reversal runs as before and a recovered code fails the test. It passed live. |
| `onceTheOrgsEmailsAreUsedUpNoChallengeOrJobIsIssued` replaced by `onceTheOrgsEmailsAreUsedUpNothingChangesAndSentCodesStayOpen`, plus `theLastFifthOfTheDailyEmailsIsKeptForFirstEmails` and `knownAndUnknownAddressesDoTheSameDatabaseWork` | The old assertions described the behavior note R3 asked to change; the new ones check the new behavior. |
| `PW_RateLimiterTest` expects 8 refused bad rules instead of 4; `security-todo.test.ts` rewritten for the parser | Coverage added for the new options and checks. |

The red team added `[RT-14]` to `tests/security/api` and a helper, `adminApexWhileBusy`, to `lib.ts` (it runs anonymous Apex without stopping the script's own requests).

**Results (fresh scratch org).**

| Suite | Result |
| --- | --- |
| Red team Apex (`PW_RedTeamSignInTest`, `PW_RedTeamSessionTest`) | 17 of 17 pass, `rt13` included. |
| The builder's sign-in tests (same five classes) | 48 of 48 pass. |
| Live (`tests/security/api`), before `[RT-14]` was added | 18 pass, 0 fail, 2 todo (`[RT-06]`, still red against the spike). `[RT-03]` and the rewritten `[RT-04]` passed. |
| `[RT-14]` | Fails on `9aebdb8` (twice: other networks' sign-ins took 2,208 to 2,485 ms, and in the other run one failed outright, against 121 to 134 ms quiet). Passes on `106e81b` (twice). |

**RT-13: fixed.** End to end through the site, three runs of 120 known and 120 unknown addresses in random order gave median differences (known minus unknown) of -8.8 ms (95% interval -21.6 to 7.8), +4.5 ms (-5.2 to 12.8), and +3.0 ms (-7.4 to 11.2). Every interval includes 0. In the held-lock test, a second known address now waited 3,179 and 3,218 ms and a made-up address 3,334 and 3,208 ms: both wait the same, so the wait no longer tells them apart.

**RT-14: the same lock, from the other side.** The held-lock test also shows the cost of the fix. Every sign-in request in the org now waits for every other one, including requests that their own address or network limit refuses, since the row is locked before any limit answers. A flood from one network, made-up addresses only, with concurrent requests timed from other networks (anonymous Apex as the admin, each with its own source IP):

| Concurrent requests from one network | Sign-in from other networks, quiet | During the flood | Other effects |
| --- | --- | --- | --- |
| 10 | 101 to 118 ms | 522 to 580 ms | 187 of 217 flood requests refused (429), as they should be |
| 40 | 104 to 151 ms | 2,050 to 2,202 ms in one run; in another, one failed with `Record Currently Unavailable` and the rest took 137 to 1,354 ms | In the second run, 80 of 170 flood requests failed with the same lock error |
| 120 | 101 to 157 ms | 6,565 to 7,273 ms in one run; in another, one failed with the lock error and two of the admin's runs returned nothing at all | The org's limit on long-running requests (`ConcurrentPerOrgLongTxn Limit exceeded`) refused 2, then 127, requests |
| 120, on `106e81b` | 75 to 192 ms | 72 to 100 ms | None |

**Notes R2, R3, R9: closed as written.**

- *R2.* `siteHosts()` now reads `DomainSite` for the active portal site only. Live: the portal's domain was accepted; the org's Salesforce Sites domain and a subdomain were refused, and guest Apex built no link. The re-test 2 Apex guard still passes.
- *R3.* By review and the builder's tests: past 80% of the cap only an address's first request of the day may send; a request the cap refuses adds nothing; past the cap no challenge is made, so codes and links already sent stay open; a request for an unknown address counts nothing but gets the same answer. One small edge: an address's daily count also counts requests that a network limit refused, so a volunteer whose first try came from a flooded shared network loses the first-email share for that day.
- *R9.* Every form named in R9 is now caught: a skip option set from a variable, an early `return`, `t.skip()`, and command lines with a name or skip pattern. A `test.todo` must name a finding that this report lists as Open, and that finding's row must name the card. Deliberate dodges still get through: a destructured `const { skip } = test`, or `process.exit()` at the top of a file. The README says changes to the folder still need review; that is the right backstop.

## Re-test 4: `m0/security-fixes` at `57cfefa` (2026-12-13)

**Scope.** The builder's answer to RT-14 and the edge left in note R3: commit `57cfefa`, read as a diff from `8869ffc`, with the code and not the builder's reasoning. `PW_RateLimiter.tryAcquire` now counts in two steps. It locks, counts, and saves the request's own rows first: the address and network limits, then the address's requests per day (a new `ifOthersAllow` option, counted only when those allow). Only when all of them allow does it lock the shared `afterOthers` row: the org's daily emails, or the org's wrong codes. A request that loses a race to make one of its own rows counts again on the saved row before it can reach the shared one. The checks ran in the re-test 3 scratch org and in a fresh one.

**Changes to tests.** None weakens what a test proves.

| Change | Verdict |
| --- | --- |
| `knownAndUnknownAddressesDoTheSameDatabaseWork` sends the known and the unknown address from networks of their own instead of one shared network | Proves the same thing. With a shared network the second request updates the network row the first one made, and since `57cfefa` saves its own rows and the org row in separate statements, that shows up as one extra write that has nothing to do with the address. The red team's `rt13` already used a network per request. |
| New: `aRequestItsNetworkRefusesLeavesTheAddressDayAndTheOrgRowAlone`, `aRequestThatRacedForItsOwnRowReachesNoSharedRowUnlessItsRecountAllows`, `aSharedRowIsLockedOnlyOnceTheOtherRulesAllow`, `aRuleThatCountsIfOthersAllowSkipsWhatTheyRefuse` | Coverage added. Nothing was removed or loosened. |

The red team added an Apex guard for note R3, `r3ARequestItsNetworkRefusesKeepsTheAddresssFirstEmail`. Past 80% of the daily emails, a volunteer's first try comes from a network over its limit, and the next try comes from another network. It fails on `8869ffc` (no email: the refused try used up the first-email share) and passes on `57cfefa`.

**Results.**

| Suite | Result |
| --- | --- |
| Red team Apex (`PW_RedTeamSignInTest`, `PW_RedTeamSessionTest`) | 18 of 18 pass in both orgs, `r3` included. |
| The builder's sign-in tests (same five classes) | 52 of 52 pass in both orgs. |
| Live (`tests/security/api`, fresh org) | 19 pass, 0 fail, 2 todo (`[RT-06]`, still red against the spike). `[RT-03]`, `[RT-09]`, and `[RT-14]` pass. |
| `[RT-14]` | Passes 3 of 3 (twice in the re-test 3 org, once in the full run). |

**RT-14: fixed.** The same one-network flood as in re-test 3, made-up addresses only, with sign-ins from other networks timed as before:

| Concurrent requests from one network | Sign-in from other networks, quiet | During the flood | Other effects |
| --- | --- | --- | --- |
| 40 | 104 to 141 ms | 99 to 142 ms | Flood answers were 200 or 429 only |
| 120 | 107 to 153 ms | 107 to 168 ms | The same; no lock errors, no refusals by the long-running limit |

**RT-15: the queue is still there for requests that are allowed.** The scripts can send from only one address, so these floods went through a scratch-only endpoint that sets the source address the sign-in service sees (see How to reproduce). Each IPv4 address is its own network to the per-network limit. Every flood used made-up `example.org` addresses, so no email went out.

| Flood | Sign-in from other networks, quiet | During the flood | Other effects |
| --- | --- | --- | --- |
| 10 concurrent, each request from a new address | 122 to 144 ms | 635 to 767 ms | None |
| 40 concurrent, each from a new address | 104 to 296 ms | 3,018 to 3,288 ms | None |
| 40 concurrent over 20 addresses (about 10 requests each) | 115 to 218 ms | 1,497 to 1,790 ms | None |
| 120 concurrent over 20 addresses | 111 to 137 ms | 1,542 and 1,699 ms; the other three were refused | `ConcurrentPerOrgLongTxn Limit exceeded` refused 3 of the 5 sign-ins and 13 flood requests |
| 80 concurrent over 400 addresses for a minute (fresh org) | 127 to 277 ms | 5,556 to 8,595 ms, every probe, the whole minute | The long-running limit refused 59 requests. Each address sent about 2 requests; its limit is 30 per 15 minutes. About 14 requests a second got through |
| The same, with the org's daily emails already used up (45 s) | 104 to 131 ms | 3,574 to 6,107 ms | None refused. With no challenge to make, each request holds the row for less, so about 22 a second got through |
| 80 concurrent wrong-code checks over 400 addresses (45 s) | 115 to 133 ms | 101 to 221 ms | After 50 wrong codes the org-wide cap refused the rest, as designed. Sign-in requests were not slowed |

So the builder's accepted risk is real and cheaper than "many networks" sounds; see RT-15.

**RT-13: still fixed.** End to end through the site, three runs of 120 known and 120 unknown addresses in random order gave median differences (known minus unknown) of -2.6 ms (95% interval -19.2 to 8.0), -9.8 ms (-22.4 to 0.5), and -3.9 ms (-14.9 to 14.9). In the held-lock test a second known address waited 3,284 and 3,248 ms and a made-up address 3,280 and 3,273 ms. The builder's run whose interval excluded 0 does not matter. Across eight runs (the builder's five and these three) the median difference went from -9.8 to +13.7 ms and changed sign. With eight 95% intervals, one that misses 0 happens about one time in three by chance alone. Each run's interval also ignores network drift during the run, so it is too narrow. An attacker gets at most 10 requests a day per address, against the hundreds it would take to see a 10 ms shift in about 50 ms of noise, and the shift does not even keep its sign. The held-lock test, the sharper probe, shows no difference. Past the daily cap, known and unknown addresses are both refused the same way: a rule that counts nothing still answers against the count.

**Note R3: its last edge is closed.** An address's requests per day now count only requests that its 15-minute limit and its network allowed (`ifOthersAllow`). The red team's `r3` guard and the builder's `aRequestItsNetworkRefusesLeavesTheAddressDayAndTheOrgRowAlone` both cover it.

**No new regression in the races.** `[RT-09]` (concurrent first use of one key) passes. All but one spread flood started from cleared rate limits, so dozens of requests raced to make the org's row in their first moment. Across about 2,800 spread sign-in requests, 1,500 spread code checks, and 530 one-network flood requests, no answer was a 500 or a lock error. By review: a request that loses the race for one of its own rows counts again on the saved row before it can reach the shared row, and is refused if that count refuses it. A shared or per-day rule counted on the first try stays counted if the recount then refuses, so a race can only count more, never let more through. The remembered set of shared rows a transaction holds only matters to callers that count many requests in one transaction, never to a guest request.

## Re-test 5: `m0/security-fixes` at `20d60ba` (2026-12-13)

**Scope.** The builder's answer to RT-15: commit `20d60ba`, read as a diff from `6893a29`, with the code and not the builder's reasoning. A new class, `PW_SharedLimit`, spreads each of the org's two limits over several rows: 16 for Sign-In Emails per Day, 5 for Wrong Codes per 15 Minutes. A request counts as its last step: it locks one row picked at random, reads the others without a lock, and checks the cap against the sum. Past the cap it rolls back to a savepoint taken just after its own limits were counted, which undoes its challenge and its queued email job. Requests counting at the same moment can pass the cap by at most one per row less one. Code checks now check the org's wrong codes without a lock before the code is compared, and count a wrong code last; the refund for a right code is gone. The email job's daily count uses the same class. The checks ran in the re-test 3 and re-test 4 scratch orgs and in a fresh one.

**Changes to tests.** None weakens what a test proves.

| Change | Verdict |
| --- | --- |
| The wrong-code limit test fills the org's count to one short of the cap and sends one more wrong code, instead of filling it to the cap | Proves the same thing (past the limit even a right code is refused) and also covers reaching the limit and its warning. |
| Email jobs are counted from `AsyncApexJob` instead of `Limits.getQueueableJobs()` | Correct: a job queued and then rolled back still counts in `Limits`. |
| Tests for `afterOthers` and `refund` removed; `PW_SharedLimitTest` (9 methods) and `aWrongCodeThatRacesPastTheOrgLimitIsRefusedAndUndone` added | The removed tests covered options that no longer exist. Coverage added. |

**Results.**

| Suite | Result |
| --- | --- |
| Red team Apex (`PW_RedTeamSignInTest`, `PW_RedTeamSessionTest`) | 18 of 18 pass. |
| The builder's sign-in tests (the five classes, plus `PW_SharedLimitTest`) | 59 of 59 pass. |
| Live (`tests/security/api`, fresh org) | 19 pass, 0 fail, 2 todo (`[RT-06]`, still red against the spike). `[RT-03]`, `[RT-09]`, and `[RT-14]` pass. |

**RT-15: fixed.** The re-test 4 floods again, through the same kind of scratch-only endpoint, made-up addresses only:

| Flood | Sign-in from other networks, quiet | During the flood | Other effects |
| --- | --- | --- | --- |
| 80 concurrent over 400 addresses, 60 s | 128 to 184 ms | 98 to 152 ms | The flood reused 320 made-up email addresses, whose 5 requests per 15 minutes ran out after 1,600 requests; the rest were refused by those limits |
| 80 concurrent, a new made-up address each time, over 4,000 addresses, 30 s | 136 to 144 ms | 802 ms at 4 s, then 130 to 242 ms | About 280 allowed requests a second (14 in re-test 4) |
| 120 concurrent, the same, with the org's count at 700 | 119 to 172 ms | 131 to 210 ms | About 350 a second |
| 80 concurrent wrong-code checks over 400 addresses, 30 s | 114 to 145 ms | 96 to 149 ms | 54 counted (the cap of 50, plus 4), the rest refused before their code was compared |

The one slow probe came as the flood started, while the rows were first made; the builder's single 906 ms probe looks the same.

**RT-16: the queue comes back just under a warning threshold.** `firstToReach` logs the 80% and 100% warnings once. Every allowed request whose total lands within 16 below a threshold locks and saves one marker row, the same row for all of them, including requests for unknown addresses, which count nothing (so that they do the same work as known ones, RT-13). Since made-up addresses never move the count, the band stays open, and each request takes the one marker row as it ends:

| Flood (a new made-up address each time) | Org's email count | Sign-in from other networks, quiet | During the flood | Other effects |
| --- | --- | --- | --- | --- |
| 80 concurrent, 30 s | 790 (band below 800) | 164 to 234 ms | 674 ms, 803 ms, 3,684 ms, 4,964 ms, 518 ms | About 36 requests a second got through, against 280 outside the band |
| 120 concurrent, 30 s | 990 (band below 1,000) | 141 to 192 ms | 429 to 3,542 ms | About 37 a second |
| 240 concurrent, 25 s | 790 | 145 to 202 ms | 6,979 and 7,293 ms; two refused | The long-running limit (`ConcurrentPerOrgLongTxn`) refused 1,415 requests; 47 failed with a lock error |

**RT-14: still fixed.** One network, 120 concurrent requests: other networks' sign-ins took 119 to 152 ms, against 113 to 168 ms quiet. `[RT-14]` passes.

**RT-13: still fixed.** End to end through the site, three runs of 120 known and 120 unknown addresses in random order gave median differences (known minus unknown) of -8.1 ms (95% interval -22.0 to 17.8), -1.7 ms (-17.7 to 9.3), and +2.3 ms (-11.2 to 12.2). Every interval includes 0. In the held-lock test, a known address and a made-up one both took 163 to 166 ms behind a request holding its org row for 7 seconds: each request now holds one of 16 rows, so neither waited.

**The savepoint rollback.** On the request path it does what it says. With the org's emails used up, five requests for a volunteer with an open code queued no email job and made no challenge, the count stayed at the cap, and the open code still signed in afterwards. A sixth was refused by the address's own limit: counts taken before the savepoint stay. On the code path it undoes too much: see RT-17.

**The overshoot bound holds.** With one email left under the cap, 60 volunteers asking at once got 12, then 10, emails (the bound is 16, the one left plus 15); the org's count ended at 1,011 and 1,009. 300 wrong codes at once from an empty count: 54 counted, the cap plus 4. Counted codes are bounded; compared codes are not (RT-17).

**The builder's remaining risks.** Acceptable as documented: the overshoot of up to 15 emails and 4 wrong codes a window; the email job's own count passing its cap by as much, with the platform's email reserve as the hard stop; a transaction that counts many times reading the other rows once (tests and batch jobs only, never a guest request); and a slow first moment while a flood makes its rows. None is a finding.

## How to reproduce

Everything below runs against your own throwaway scratch org. Nothing here is packaged.

1. Create a scratch org from `config/project-scratch-def.json`.
2. Deploy, in this order: `force-app/core` from the branch under test (`m0/platform` for the first report, `m0/security-fixes` for the re-tests); `force-app/portal` from `m0/spike` (build the bundle first, as decision record 0001 says); then the harness:

   ```sh
   sf project deploy start --source-dir tests/security/harness --target-org <alias>
   sf project deploy start --source-dir tests/security/apex --target-org <alias>
   ```

3. Assign `PW_Guest` and `PW_RedTeam_Guest` to the site guest user (Sites > PW_Volunteer_Portal > Public Access Settings > View Users), and `PW_Admin` to yourself.
4. Apex findings:

   ```sh
   sf apex run test --class-names PW_RedTeamSignInTest --class-names PW_RedTeamSessionTest \
     --synchronous --target-org <alias> --wait 20
   ```

5. Live findings and guards (Node 22.18 or later, no install needed):

   ```sh
   PW_SITE_URL=https://<my-domain>.my.site.com/volunteer PW_TARGET_ORG=<alias> \
     node --test --test-concurrency=1 tests/security/api/
   ```

The harness (`tests/security/harness`) is two small Apex REST classes: a probe that echoes what guest Apex sees (IP address, headers, `Site.getBaseUrl()`), and a thin sign-in wrapper that calls `PW_MagicLinkService` and `PW_IdentityResolver` the way CLAUDE.md says a guest endpoint should (IP from `RestContext.request.remoteAddress`, results returned rather than thrown, one generic body per `PW_Exception`). The real `PW_Guest*Resource` classes do not exist yet; when they land, point the API scripts at them and delete the wrapper. A third class, `PW_RedTeamSeed`, writes sign-in records with known values in system mode for the scripts, since no permission set may write them any more (RT-04). The sign-in email labels now ship in core, so the harness no longer carries its own copy.

Results at first report: every `[RT-nn]` API script and every `rt0n`/`rt10` Apex method failed (the finding reproduced); every `[guard]` script and the Apex guard `rt03GuardTheSiteGuestStillCannotReadContacts` passed. Re-test results are in the Re-test sections above.

The Apex tests (`tests/security/apex`) need the platform identity classes and the generated `PW_TestDataFactory` (`createContacts`, `createLoginChallenges`, `createPortalSessions`, `createUser`). They take every record from the factory and use updates, deletes, and merges only on records it made. The live scripts send sign-in emails only to `example.com` addresses, which are never delivered. A scratch org allows only 15 single emails a day and one full run sends about 20, so the RT-03 script, which now checks that an email really went out, needs a fresh org or a new day.

The `[RT-14]` script makes about 300 requests from your network in about 20 seconds, then clears the rate limits. The flood uses made-up `example.com` addresses, so it sends no email. To repeat the RT-13 lock wait, use two anonymous Apex scripts as the admin. The first calls `PW_MagicLinkService.requestLink` for one volunteer's address, spins for 7 seconds, and ends with an error so nothing commits. While it spins, the second times `requestLink` for another volunteer's address (then, in another round, a made-up one), with its own source IP, and ends with an error the same way. The re-test 4 spread floods (RT-15) need many source addresses, which the scripts do not have. In a scratch org only, deploy a small Apex REST class, open to the site guest, that reads an address from the request body, sets it as `remoteAddress` on a new `RestRequest` in `RestContext`, calls `requestLink` (or `exchangeCode`), and puts the real request back. Never deploy such a class anywhere else: it lets the caller choose its network. Send 80 concurrent requests for made-up `example.org` addresses, each from the next of 400 documentation-range addresses, and time sign-ins from other addresses every few seconds. Clear the rate limits before and after. To start past the daily cap, first count the org's row up to it in anonymous Apex (`tryAcquire` with the `request:all:day` rule and `withCost` of the cap). For RT-16, set the org's count just under a threshold first (anonymous Apex: count `withCost` of, for example, 790 on a `PW_SharedLimit` for the `request:all:day` rule), then flood with a new made-up address for each request. For RT-17, seed open codes for 20 volunteers through `PW_RedTeamSeed`, set the org's wrong codes to one short of the cap, and send one wrong code for each volunteer at once, each from its own address; the endpoint can report `Limits.getQueries()` to tell a refusal before the comparison from one after it. Clear the rate limits in batches of under 10,000 rows. To try Portal Address values, deploy the `PW_Settings.Default` record with the value. To clear it again, deploy the field with `<value xsi:nil="true"/>`; leaving the field out keeps the old value.

The test, harness, and script files scan at zero with the project's Code Analyzer selectors and the no-connections rule, and pass the repo's ESLint, Prettier, and `tsc` settings.

## Details

### RT-01 (High): sign-in codes can be brute-forced

**What is wrong.** Three gaps add up:

1. `exchangeCode` limits code checks per email address only (`'verify:email:' + emailDigest`, L112). There is no per-IP, per-network, or global limit, so one machine can check codes for any number of addresses.
2. `requestLink` never retires the volunteer's older open challenges. Up to five codes are live at once (five requests per 15 minutes), and `matchCode` tries the guess against every one of them (L117-120, `PW_LoginChallengeDomain` L72-80). Each guess is worth five.
3. Every limit is a fixed 15-minute window that resets forever (`PW_RateLimiter.countHit`). Five wrong guesses lock a challenge, but nothing ever locks the volunteer.

**Math.** Per volunteer and window: 5 requests make 5 live codes; 5 wrong guesses each test all 5, so 25 code tries before the challenges lock. That is 2,400 tries a day, about a 0.24% chance a day of guessing a live code, about 7% a month. Requests are limited to 30 per IP per window, so one IP keeps 6 volunteers under attack; code checks need no extra IPs at all. With about 170 IP addresses an attacker keeps 1,000 volunteers under attack and should expect about 2 takeovers a day. A single targeted volunteer (a shift lead, a kiosk owner) falls in months from one IP.

**Reproduction (live).** From one IP address, 120 wrong codes spread over 12 addresses (10 each): all 120 were checked, none refused. Two sign-in requests for one volunteer left 2 codes open at once.

**Failing tests.** API: `[RT-01] code checks must be limited per source, not only per address`, `[RT-01] a new sign-in request must retire the older open challenges for that volunteer`. Apex: `rt01CodeChecksAreLimitedPerSourceNotOnlyPerAddress`, `rt01ANewRequestRetiresOlderChallenges`, `rt01WrongCodesAreCappedAcrossWindows`.

**Remediation.**

- Rate-limit `exchangeCode` per source IP as well (take the IP the same way as `requestLink`; for IPv6 key on the /64), and keep a global ceiling on code checks per window.
- When `requestLink` issues a challenge, consume the volunteer's other open challenges, so only one code is ever live.
- Cap wrong codes per volunteer per 24 hours (the tests use 30), after which only the link works (or staff unlock). The link value is 256 bits and needs no such cap.

### RT-02 (High): sessions follow merges and survive email changes

**What is wrong.** A session is tied to a Contact only by the `PW_Contact__c` lookup. When staff merge Contacts, Salesforce moves the losing record's lookups to the survivor, so every live session and open challenge of the duplicate now signs in as the surviving volunteer. Nothing revokes sessions when a Contact's email changes either; a session lasts 30 days.

**Attack.** The attacker signs up with the victim's name and the attacker's own email (any public form that creates a Contact will do, such as the future apply form), signs in with a magic link, and then asks staff to merge "my two records". Volunteer orgs merge duplicates routinely. After the merge the attacker's session reads and acts on the victim's record for up to 30 days. The email-change variant: a volunteer reports an old address was compromised, staff change it, and the old session keeps working.

**Reproduction (live).** Session for the duplicate resolves to the duplicate; after `Database.merge(victim, duplicate)` the same session value resolved to the victim's Contact Id. After an email change, the old session still answered 200.

**Failing tests.** API: `[RT-02] a session must not follow a merged duplicate Contact onto the surviving record`, `[RT-02] changing a volunteer's email address must end their portal sessions`. Apex: `rt02AMergedDuplicateSessionDoesNotMoveToTheSurvivor`, `rt02ChangingTheEmailEndsSessions`.

**Remediation.** Bind each session and challenge to the Contact it was issued for, and fail closed when that changes: for example store the issuing Contact Id and the email digest on the session, and in `resolveSession` refuse a session whose `PW_Contact__c` or the Contact's current email digest no longer matches. Also revoke on the Contact trigger (merge shows up as a delete of the loser with `MasterRecordId` set; email change as an update), and consume open challenges the same way.

### RT-03 (High, availability): sign-in emails never send

**What is wrong.** `requestLink` runs as the site guest user and calls `System.enqueueJob`. A Queueable runs as the user who queued it, so `PW_MagicLinkEmailJob` sends as the site guest, and `setTargetObjectId(contactId)` needs the sender to see that Contact. The guest sees no Contacts by design.

**Reproduction (live).** With the email labels present, a request for a known volunteer queued the job, and the job failed: `SendEmail failed ... INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY ... [targetObjectId, <id>]`. No email went out, and because of RT-05 nothing was logged. The platform's own tests did not catch this because they run as a Minimum Access internal user, not the site guest user.

**Failing test.** API: `[RT-03] the sign-in email for a known volunteer must be sent`. An Apex test cannot reproduce this one: in a test the guest's email to a Contact it cannot see is accepted, so the queued job completes. `rt03GuardTheSiteGuestStillCannotReadContacts` is a guard instead: it passes today and fails if RT-03 is "fixed" by letting the site guest read Contacts.

**Remediation.** Send from a context that is not the guest user: for example publish a platform event from `requestLink` and send from its subscriber (runs as Automated Process; set the subscriber's running user in `PlatformEventSubscriberConfig` if needed), or address the message with `setToAddresses` using the address read in system mode. **Do not** grant the guest user or `PW_Guest` read access to Contact to make this work. Re-run the timing guard after the change, since the known and unknown paths must still do the same visible work.

### RT-04 (Medium): staff can read codes back and forge sessions

**What is wrong.** `PW_Admin` gives read and edit on `PW_Code_Digest__c`, `PW_Link_Digest__c`, `PW_Email_Digest__c`, and `PW_Session_Digest__c`, edit on a session's Contact and expiry, and create, edit, and View All on both objects. The code digest is `SHA-256(emailDigest + ':' + code)` with no secret, and the email digest is stored beside it, so a 6-digit code falls to one million hashes. An admin can also simply insert a session with a digest of a value they chose, for any Contact.

**Why it matters.** Anything a volunteer does in the portal (signing a waiver, a guardian signing for a minor, confirming hours) can be done by a staff member as that volunteer, and the record will say the volunteer did it.

**Reproduction (live).** A sign-in request for a volunteer; reading the challenge in user mode as a `PW_Admin` holder; brute force of the code in 0.3 s on a laptop; `exchangeCode` with the recovered code signed in as the volunteer.

**Failing tests.** API: `[RT-04] staff must not be able to read a live sign-in code back out of its digest`. Apex: `rt04PortwoodAdminCannotReadOrForgeSignInSecrets`.

**Remediation.** No permission set reads or edits the digest fields; only `PW_IdentitySystem` touches them in system mode. Staff keep read on the non-secret fields and edit on `PW_Revoked__c` (to revoke), but not create on either object or edit on `PW_Contact__c` and `PW_Expires_At__c`. Optionally key the code digest with an org secret (HMAC) so a leaked export or backup cannot be reversed; the 15-minute life already limits that case.

### RT-05 (Medium): guest errors vanish

**What is wrong.** The site guest user cannot publish `PW_Error_Log_Event__e` (`Access to entity 'PW_Error_Log_Event__e' denied`). `PW_ErrorLog.log` ignores the result of `EventBus.publish`, so every error logged in guest context, and by `PW_JobFinalizer` for guest-queued jobs, is lost without a trace. The portal is the only internet-facing surface, so this is where the log matters most.

**Reproduction (live).** Publishing one error log event as the site guest was refused with `CANNOT_INSERT_UPDATE_ACTIVATE_ENTITY`; the RT-03 job failure left no `PW_Error_Log__c` row.

**Failing tests.** API: `[RT-05] the guest user must be able to write to the error log`. Apex: `rt05ErrorsLoggedAsTheSiteGuestAreKept`.

**Remediation.** Give the error log a guest-safe path (create on the platform event is not an object permission on data, but if `PW_Guest` must stay empty, publish through a `PW_*System` class or a guest-safe logger the platform allows), and make `PW_ErrorLog` check the publish results and fall back to `System.debug` at ERROR so a failure is at least in the debug log.

### RT-06 (Medium): large org mode login is not rate-limited

**What is wrong.** `PW_GuestSpikeLoginController.login` calls `Site.login` for any username and password with no `PW_RateLimiter` check, against CLAUDE.md's rule for guest endpoints. Salesforce locks a single user after repeated failures, but nothing stops one password being sprayed across many usernames. On success the endpoint returns the frontdoor URL that `Site.login` builds, which carries a session-starting value in its query string, to page script (`window.location.assign`), so it passes through script and browser history.

**Reproduction (live).** Twelve failed logins for one username from one IP all answered 401; none was refused. (The frontdoor URL contents were not checked live: that needs a portal user's password, and the red team did not sign in as one.)

**Failing test.** API: `[RT-06] the large org mode login endpoint must rate-limit repeated failures` (path set by `PW_LOGIN_PATH`, default the spike's). Port it to the real login resource when the spike is removed.

**Remediation.** Limit per username digest and per IP with `PW_RateLimiter` before calling `Site.login`, with the same answer for every failure. Prefer a server-side redirect (`303` with `Location`) over returning the URL in JSON, and send `Cache-Control: no-store`.

### RT-07 (Medium, latent): inbox flooding and email allowance

**What is wrong.** Each request for a known address sends one email. The only per-address limit is 5 per 15 minutes, which allows 480 sign-in emails a day to one volunteer, sent from the org's domain (spam complaints hurt the org's sender reputation). Requests across many known addresses use up the org's daily single-email allowance (5,000 in Enterprise Edition, much less in scratch orgs); after that, every Apex email in the org fails until the next day. The job never calls `Messaging.reserveSingleEmailCapacity`. This cannot happen today only because of RT-03.

**Failing test.** Apex: `rt07AVolunteerGetsAtMostTenSignInEmailsADay` (20 emails in about an hour today).

**Remediation.** A daily cap per volunteer (the test uses 10), a global hourly cap on sign-in emails, and `Messaging.reserveSingleEmailCapacity` before sending so the portal never starves the rest of the org.

### RT-08 (Medium, functional): the sign-in link points at the wrong page

**What is wrong.** `signInUrl` builds the link from `Site.getBaseUrl()`. In guest Apex REST on the React site that returns the Visualforce site path (`.../volunteervforcesite`), and `/volunteervforcesite/sign-in` answers 404. Outside a site (a staff-triggered link, a test) it falls back to the internal `my.salesforce.com` domain.

**Reproduction (live).** The probe reported `Site.getBaseUrl()` as the `volunteervforcesite` path; that path plus `/sign-in` answered 404, while `/volunteer/sign-in` answered 200.

**Failing tests.** API: `[RT-08] the sign-in link base must be a page the portal serves`. Apex: `rt08TheSignInLinkOpensThePortal`.

**Remediation.** Build the link from the portal site itself (for example `Site.getBaseSecureUrl()` when in the site, else the `PW_Volunteer_Portal` site's domain and `volunteer` prefix looked up in system mode), never from the org domain.

### RT-09 (Low): rate limiter fails with a server error under a burst

**What is wrong.** `tryAcquire` reads buckets `FOR UPDATE`, but a bucket that does not exist yet cannot be locked. Parallel first requests for one key all try to insert it, and all but one fail the upsert with `DUPLICATE_VALUE`, thrown as a raw `DmlException`, not a `RateLimitedException`. An endpoint that catches only `PW_Exception` answers 500 with the stack trace (record Ids included).

**Reproduction (live).** Ten parallel code checks for a new address: six of ten, then nine of ten on a second run, answered 500 with `DUPLICATE_VALUE ... PW_Bucket_Digest__c`.

**Failing test.** API: `[RT-09] concurrent first use of a rate-limit key must not fail with a server error`.

**Remediation.** In `tryAcquire`, catch the duplicate on insert, re-read the bucket `FOR UPDATE`, and count again (or treat it as limited). Every guest resource should also catch all exceptions and answer with one generic body.

### RT-10 (Low): the per-IP limit fails open

**What is wrong.** `requestLink` skips the IP limit when `sourceIp` is blank, and keys IPv6 on the full address. An IPv6 host owns at least a /64 (2^64 addresses).

**Failing tests.** Apex: `rt10RequestsWithNoSourceIpAreStillLimited`, `rt10OneIpv6NetworkSharesOneLimit`.

**Remediation.** Treat a blank IP as one shared `unknown` subject rather than no subject, and key IPv6 on its /64.

### RT-11 (Medium, re-test): nothing caps wrong codes across the org

**What is wrong.** After the fix, each address gets 10 code checks per 15 minutes and 30 a day, and each network 30 per 15 minutes. Nothing limits wrong codes across the whole org, which was the third part of RT-01's remediation. An attacker with a list of volunteer addresses and enough networks keeps every address at its daily cap.

**Math.** 30 guesses a day against one live code is 3 in 100,000 per volunteer per day. Against 1,000 volunteers that is about one takeover a month, from about 11 IPv4 addresses; against 5,000, about one a week, from about 52. Each target also gets up to 10 sign-in emails a day until the org's daily sign-in email cap (1,000) is reached. After that, challenges are still issued and can still be guessed, but no email goes out, so the volunteers get no warning.

**Reproduction (Apex).** 80 wrong codes in one window from 8 networks, each for its own address: all 80 were checked.

**Failing test.** Apex: `rt11WrongCodesAreCappedAcrossTheWholeOrg` (passes with any org-wide ceiling under 80 wrong codes per 15 minutes).

**Remediation.** An org-wide ceiling on wrong codes per window (for example 50 per 15 minutes, in Portwood Settings); past it, codes are refused for the rest of the window, links keep working, and a warning goes to the error log. Once the org's daily sign-in email cap is reached, stop issuing challenges (with the same answer), so no live code exists that the volunteer was not told about. Optionally, also stop codes for an address after 100 wrong codes in a row until its next successful sign-in, as NIST SP 800-63B asks.

### RT-12 (Medium, re-test): every anonymous sign-in request uses an async Apex execution

**What is wrong.** `requestLink` queues one `PW_MagicLinkEmailJob` per request, also for addresses that belong to no one, so both cases take the same time. An Enterprise org gets 250,000 async Apex executions a day, shared with every batch, queueable, future, and scheduled job. Requests are limited only per address and per network (30 per 15 minutes), and made-up addresses cost nothing. About 90 IPv4 addresses running for a day use the whole allowance, and every async job in the org fails until it resets. Each request also stores a challenge and up to three rate-limit buckets. `m0/platform` did the same before the fixes; the first report missed it.

**Reproduction (Apex).** 20 requests for addresses that belong to no one queued 20 jobs. Not run live: it needs about 90 source addresses. The site's own usage limits might stop such a flood first; that was not measured.

**Failing test.** Apex: `rt12RequestsForUnknownAddressesDoNotEachQueueAJob`.

**Remediation.** Do not spend an async execution per anonymous request. For example: one job sends every pending sign-in email, so many requests share one execution; or queue a job only for a known address and keep the timing equal another way. Add an org-wide ceiling on sign-in requests per window, well under the async allowance, and refuse sign-in requests (with the usual answer) while `OrgLimits` shows less than a fifth of `DailyAsyncApexExecutions` left. Re-run the timing guard after any change.

### RT-13 (Low, re-test 2): known addresses lock a row that made-up ones do not

**What is wrong.** Since `106e81b`, `PW_SignInLimits.countRequest` adds the org's daily email rule (`request:all:day`) only when the address belongs to a volunteer (L63-65). So a request for a known address locks that one org-wide row with `FOR UPDATE` and writes it, and a request for a made-up address does neither. Every known-address request in the org takes the same row, so a request for a known address waits for any other known-address request that is still running, and a request for a made-up address never does. CLAUDE.md asks that known and unknown addresses get answers identical in content and timing. The fixed 14 ms wait (`PW_MagicLinkService` L63-68, L112) covers the Apex time of queuing the job, not the commit or the extra row, so single requests also still differ a little.

**Reproduction.**

- *Apex:* after one earlier sign-in today, a request for a known address wrote 5 rows in 3 statements and one for a made-up address 4 rows in 2.
- *Lock wait (anonymous Apex as the admin, scratch org):* one known-address request was held open for 7 seconds before rolling back. A request for a second known address, started during the hold, took 3,132 ms and 3,274 ms. A request for a made-up address took 115 ms and 108 ms. All of them rolled back, so nothing was counted or sent.
- *Live, single requests:* known addresses were 6.9 ms and 8.8 ms slower at the median over two runs of 120 pairs (see Re-test 2).

**Impact.** Account enumeration only: no takeover. A practical attack needs a second network and a few addresses the attacker owns (their own volunteer sign-ups) to keep the row busy, and each probe of a real volunteer emails them. That is why this is Low.

**Failing test.** Apex: `rt13KnownAndUnknownAddressesDoTheSameDatabaseWork`.

**Remediation.** Make both paths take the same locks and writes. For example, put the org's daily email rule in every request and count it 0 for an address that belongs to no one (lock and save the row either way). Alternatively, read the org count without a lock in the request and leave the counting to the job's own cap. Then calibrate the wait against end-to-end time, not Apex time, and re-run the timing check in Re-test 2.

### RT-14 (High, re-test 3): one network can stall sign-in for the whole org

**What is wrong.** To fix RT-13, `PW_SignInLimits.countRequest` now puts the org's daily email rule (`request:all:day`) in every request (L57-74). `PW_RateLimiter.tryAcquire` locks every rule's row in one `FOR UPDATE` query (`PW_RateLimitSystem` L24) before any rule answers (L64-67). So every sign-in request in the org, including one its own address or network limit will refuse a moment later, queues for that one row and holds it until its transaction ends. Before `9aebdb8`, only requests for known addresses took it.

**Reproduction (live).** From one network, made-up addresses only, all but the first 30 refused with 429 (see the table in Re-test 3). Sign-in from other networks went from about 110 ms to about 550 ms with 10 concurrent requests, about 2.1 s with 40, and about 6.8 s with 120. Some of those sign-ins failed with `Record Currently Unavailable`. With 120, the org's limit on long-running requests refused requests (`ConcurrentPerOrgLongTxn Limit exceeded`), and two of the admin's own Apex runs returned nothing. That limit counts every synchronous request in the org, not just sign-in. The same 120-request flood against `106e81b` changed nothing (72 to 100 ms).

**Impact.** No knowledge and one IP address: while the flood lasts, sign-in for everyone is slow or fails. With enough concurrent requests, other long requests in the org are refused too, including staff screens. The per-network limit does not help, because refused requests still take the lock.

**Failing test.** Live: `[RT-14] a flood of refused sign-in requests from one network must not slow sign-in from other networks`. It runs 40 concurrent requests from the script's network for about 20 seconds. It times five sign-ins from other networks in Apex, and fails if any fails or takes 500 ms longer than the quiet median.

**Remediation.** Lock the org-wide row only for a request that its own address and network limits allowed. For example, `tryAcquire` locks and counts the other rules first, then locks the `afterOthers` rule's row only when they all allow, for known and unknown addresses alike. RT-13 stays fixed, since both kinds of address still do the same work. A refused request never touches the shared row, and one network can then take it at most 30 times in 15 minutes. Keep the lock short: the 18 ms wait and the job enqueue run while the row is held. Then re-run `[RT-14]`, the held-lock test, and the timing check.

**Fixed in re-test 4** (`57cfefa`): a request its own limits refuse no longer reads or locks the row. See Re-test 4.

### RT-15 (Medium, re-test 4): sign-in requests from many networks still queue on one org-wide row

**What is wrong.** Since `57cfefa`, only a request that its own address and network limits allow locks the org's daily email row (`PW_RateLimiter.cls` L80-90, `PW_SignInLimits.cls` L73-76). It then holds the row until it ends, while it retires the address's open challenges, issues and saves a new one, and queues the email job or spins the 18 ms wait (`PW_MagicLinkService.cls` L95-121, L243-249). So allowed sign-in requests still go through the whole org one at a time: about 14 a second in a scratch org, or 22 a second once the daily emails are used up and no challenge is made. The per-network limit counts one IPv4 address (or IPv6 /64), so every address an attacker controls adds 30 allowed requests every 15 minutes.

**Reproduction (live, simulated networks).** 80 concurrent requests for made-up addresses, spread over 400 addresses (about 2 requests from each, far under every limit), made sign-in from other networks take 5.6 to 8.6 seconds for the whole minute, and the org's limit on long-running requests refused 59 requests. With the daily emails already used up, sign-in took 3.6 to 6.1 seconds. Smaller floods are in the table in Re-test 4. Code-check floods did not slow sign-in.

**Impact.** The harm of RT-14, at a higher price. At 14 to 22 requests a second, about 420 to 660 IPv4 addresses, each sending one request every 30 seconds, keep the queue full for as long as they like; a botnet or a rented proxy pool has that many. While it lasts, sign-in is slow or fails for everyone. Once waits pass 5 seconds, the org's limit on long-running requests refuses every synchronous request in the org, staff screens included. The cap warnings in the error log fire, but nothing stops the flood. The same row also caps genuine sign-in at about 14 requests a second for the whole org, which a large event could reach.

**Failing test.** None committed. The live scripts send from one address, and the harness must not let a caller choose its network. Reproduce with the scratch-only endpoint in How to reproduce. `[RT-14]` stays as the guard for the one-network case.

**Remediation.** Stop making every allowed sign-in in the org wait for one row. For example: count the org's daily emails on several rows (say 16, one picked at random per request), and check the cap against their sum read without a lock, accepting an overshoot of at most the requests in flight. Or count without any lock, from the day's challenges that have a Contact, and leave the hard stop to the email job's own reserve. If a lock stays, take it last, just before the transaction ends, so the challenge work and the 18 ms wait run before it rather than under it. Keep RT-13's rule: known and unknown addresses do the same work. Then re-run `[RT-14]`, the held-lock test, the timing check, and the spread flood. The flood passes when, with 80 concurrent requests over 400 addresses, sign-in from other networks stays within 500 ms of quiet.

**Fixed in re-test 5** (`20d60ba`): the org's counts are spread over several rows and taken last. See Re-test 5; the warning marker is RT-16.

### RT-16 (Medium, re-test 5): one marker row brings the queue back near a warning threshold

**What is wrong.** `PW_SignInLimits.countOrgEmail` asks `PW_SharedLimit.firstToReach` whether this request is the first to reach 80% of the daily emails, and the cap (L96-109, L201-205). For every allowed request whose total lands within 16 (the number of rows) below either threshold, `firstToReach` locks and saves one marker row, `reached:<threshold>:request:all:day`, as the request ends (`PW_SharedLimit.cls` L98-116). The same row serves every request in the band. Requests for unknown addresses do the marker work too, so as to match known ones (RT-13), but count nothing, so they never move the total out of the band.

**Reproduction (live, simulated networks).** With the org's count at 790 or 990, floods of made-up addresses spread over 4,000 addresses slowed sign-in from other networks to 0.4 to 5 seconds with 80 or 120 concurrent requests. With 240, sign-ins took about 7 seconds or were refused, and the org's limit on long-running requests refused 1,415 requests. The same flood with the count at 700 changed nothing. See the table in Re-test 5.

**Impact.** RT-15's outage, for as long as the count stays in a band: until 16 more emails to volunteers go out. An org sending close to its cap passes through both bands every day. An attacker who knows about 80 volunteer addresses can push the count into the lower band with 10 requests each, which note R3 already allows, and then needs only made-up addresses: about 36 requests a second fill the queue, which takes about 1,100 IPv4 addresses for a sustained attack, or far fewer for bursts. Unlike R3, this stops staff screens and existing sessions too, once the long-running limit fills.

**Failing test.** None committed, for the same reason as RT-15. Reproduce with the scratch-only endpoint in How to reproduce.

**Remediation.** Stop every request in the band from locking one row. For example, read the marker without a lock; only a request that counted, and finds the marker not yet taken, locks and sets it, and once it is taken every request only reads it. Known and unknown addresses then do the same work except for the one request a window that takes the marker. Then re-run the band floods: they pass when sign-in from other networks stays within 500 ms of quiet with the count at 790 and at 990.

### RT-17 (Low, re-test 5): wrong codes compared as the limit fills are not counted

**What is wrong.** `exchangeCode` checks the org's wrong codes without a lock (`PW_SignInLimits.cls` L145), compares the code, adds a try to the code (`PW_MagicLinkService.cls` L179), and counts the wrong code last (L185). If the org's limit filled in between, the count refuses and rolls back to the savepoint (`PW_SharedLimit.cls` L80-86), which also takes back the try on the code. The guess was compared all the same.

**Reproduction (live, simulated networks).** With the org's wrong codes one short of the cap, 20 volunteers with open codes each got one wrong code at once: 5 were counted, 13 were compared and then refused and undone, and 2 were refused before the comparison. Afterwards 15 of the 20 codes showed no tries, though 18 had been compared. A second round, and a round of right codes, were all refused before the comparison. From an empty count, 300 wrong codes at once: 54 counted, 246 compared and undone.

**Impact.** Checks for one address run one at a time (its own rate-limit row is locked for the whole check), and the count only rises within a window, so each address with a live code gets at most one uncounted guess each time the limit fills, once a window. Codes come only from sign-in emails, and a code lives 15 minutes, so the uncounted guesses are at most about 2 for each email sent: about 2,000 a day at the default caps, on top of about 5,200 counted (54 a window). That raises note R8's ceiling of 4,800 compared codes a day by up to about half, and lets one code take up to 7 guesses instead of 5. Codes stay 6 digits, so the R8 decision covers it.

**Failing test.** None committed: the race happens inside one request. Reproduce with the scratch-only endpoint in How to reproduce.

**Remediation.** Count the wrong code before the code is compared, on one of the five rows, and take the count back (roll back to a savepoint set just before it) when the code is right. The unlocked check still turns a flood away once the limit is full, so the row is held only by the few checks that count. At the least, save the code's try again after the rollback, so five wrong codes still end a code.
### RT-18 (Medium, Movement 1 review): identity mail would log its secrets

**What is wrong.** Messaging logs every templated email as a Message (`PW_Message__c.PW_Body__c`), and
holds some sends to go out later from that record (quiet hours, the daily limit). The sign-in email
carries the 8-digit code and the sign-in link, and the email-change emails carry the approve and verify
links. Anyone who can read Messages, or the error log when a send fails, could use them to sign in as a
volunteer or approve a change of their email. The address-change emails were also `transactional`, so
quiet hours could hold the approve link past its 30 minutes, an Email Opt Out could skip it, and the
"your address changed" notice could arrive too late to warn the person. Mail to the new address, which is
on no Contact yet, always went in English.

**Found by.** Review of the planned contract and the MSG-001 branch before it merged; no live attack.

**Remediation (in the score).** Merge values can be marked `secret: true` in `score/templates`. A
secret value goes only into the email handed to Salesforce; the Message, the error log, and debug output
get the label `email.hiddenValue`. An email that carries one is never held: it is sent at once, or its
row fails. The secret names are `loginLink`, `loginDigits`, `joinLink`, `approveLink`, `verifyLink`,
`myDataLink`, `manageLink`, and `actionKey`. A new `urgent` class (sign-in and email-change mail, sent only
by PortalIdentity) ignores opt-outs and quiet hours. `TemplatedSend.language` writes mail to a plain
address in the person's language. `npm run contracts:validate` checks each template's secret names and
who may send urgent mail. MSG-001 builds it; IDN-008 sends the address-change mail this way. Its
scenarios are in `score/acceptance/msg.feature` ("Sign-in and email-change mail goes at once, and its
secrets reach only the email").

### RT-14 (High, re-test 3): one network can stall sign-in for the whole org

**What is wrong.** To fix RT-13, `PW_SignInLimits.countRequest` now puts the org's daily email rule (`request:all:day`) in every request (L57-74). `PW_RateLimiter.tryAcquire` locks every rule's row in one `FOR UPDATE` query (`PW_RateLimitSystem` L24) before any rule answers (L64-67). So every sign-in request in the org, including one its own address or network limit will refuse a moment later, queues for that one row and holds it until its transaction ends. Before `9aebdb8`, only requests for known addresses took it.

**Reproduction (live).** From one network, made-up addresses only, all but the first 30 refused with 429 (see the table in Re-test 3). Sign-in from other networks went from about 110 ms to about 550 ms with 10 concurrent requests, about 2.1 s with 40, and about 6.8 s with 120. Some of those sign-ins failed with `Record Currently Unavailable`. With 120, the org's limit on long-running requests refused requests (`ConcurrentPerOrgLongTxn Limit exceeded`), and two of the admin's own Apex runs returned nothing. That limit counts every synchronous request in the org, not just sign-in. The same 120-request flood against `106e81b` changed nothing (72 to 100 ms).

**Impact.** No knowledge and one IP address: while the flood lasts, sign-in for everyone is slow or fails. With enough concurrent requests, other long requests in the org are refused too, including staff screens. The per-network limit does not help, because refused requests still take the lock.

**Failing test.** Live: `[RT-14] a flood of refused sign-in requests from one network must not slow sign-in from other networks`. It runs 40 concurrent requests from the script's network for about 20 seconds. It times five sign-ins from other networks in Apex, and fails if any fails or takes 500 ms longer than the quiet median.

**Remediation.** Lock the org-wide row only for a request that its own address and network limits allowed. For example, `tryAcquire` locks and counts the other rules first, then locks the `afterOthers` rule's row only when they all allow, for known and unknown addresses alike. RT-13 stays fixed, since both kinds of address still do the same work. A refused request never touches the shared row, and one network can then take it at most 30 times in 15 minutes. Keep the lock short: the 18 ms wait and the job enqueue run while the row is held. Then re-run `[RT-14]`, the held-lock test, and the timing check.

**Fixed in re-test 4** (`57cfefa`): a request its own limits refuse no longer reads or locks the row. See Re-test 4.

### RT-15 (Medium, re-test 4): sign-in requests from many networks still queue on one org-wide row

**What is wrong.** Since `57cfefa`, only a request that its own address and network limits allow locks the org's daily email row (`PW_RateLimiter.cls` L80-90, `PW_SignInLimits.cls` L73-76). It then holds the row until it ends, while it retires the address's open challenges, issues and saves a new one, and queues the email job or spins the 18 ms wait (`PW_MagicLinkService.cls` L95-121, L243-249). So allowed sign-in requests still go through the whole org one at a time: about 14 a second in a scratch org, or 22 a second once the daily emails are used up and no challenge is made. The per-network limit counts one IPv4 address (or IPv6 /64), so every address an attacker controls adds 30 allowed requests every 15 minutes.

**Reproduction (live, simulated networks).** 80 concurrent requests for made-up addresses, spread over 400 addresses (about 2 requests from each, far under every limit), made sign-in from other networks take 5.6 to 8.6 seconds for the whole minute, and the org's limit on long-running requests refused 59 requests. With the daily emails already used up, sign-in took 3.6 to 6.1 seconds. Smaller floods are in the table in Re-test 4. Code-check floods did not slow sign-in.

**Impact.** The harm of RT-14, at a higher price. At 14 to 22 requests a second, about 420 to 660 IPv4 addresses, each sending one request every 30 seconds, keep the queue full for as long as they like; a botnet or a rented proxy pool has that many. While it lasts, sign-in is slow or fails for everyone. Once waits pass 5 seconds, the org's limit on long-running requests refuses every synchronous request in the org, staff screens included. The cap warnings in the error log fire, but nothing stops the flood. The same row also caps genuine sign-in at about 14 requests a second for the whole org, which a large event could reach.

**Failing test.** None committed. The live scripts send from one address, and the harness must not let a caller choose its network. Reproduce with the scratch-only endpoint in How to reproduce. `[RT-14]` stays as the guard for the one-network case.

**Remediation.** Stop making every allowed sign-in in the org wait for one row. For example: count the org's daily emails on several rows (say 16, one picked at random per request), and check the cap against their sum read without a lock, accepting an overshoot of at most the requests in flight. Or count without any lock, from the day's challenges that have a Contact, and leave the hard stop to the email job's own reserve. If a lock stays, take it last, just before the transaction ends, so the challenge work and the 18 ms wait run before it rather than under it. Keep RT-13's rule: known and unknown addresses do the same work. Then re-run `[RT-14]`, the held-lock test, the timing check, and the spread flood. The flood passes when, with 80 concurrent requests over 400 addresses, sign-in from other networks stays within 500 ms of quiet.

**Fixed in re-test 5** (`20d60ba`): the org's counts are spread over several rows and taken last. See Re-test 5; the warning marker is RT-16.

### RT-16 (Medium, re-test 5): one marker row brings the queue back near a warning threshold

**What is wrong.** `PW_SignInLimits.countOrgEmail` asks `PW_SharedLimit.firstToReach` whether this request is the first to reach 80% of the daily emails, and the cap (L96-109, L201-205). For every allowed request whose total lands within 16 (the number of rows) below either threshold, `firstToReach` locks and saves one marker row, `reached:<threshold>:request:all:day`, as the request ends (`PW_SharedLimit.cls` L98-116). The same row serves every request in the band. Requests for unknown addresses do the marker work too, so as to match known ones (RT-13), but count nothing, so they never move the total out of the band.

**Reproduction (live, simulated networks).** With the org's count at 790 or 990, floods of made-up addresses spread over 4,000 addresses slowed sign-in from other networks to 0.4 to 5 seconds with 80 or 120 concurrent requests. With 240, sign-ins took about 7 seconds or were refused, and the org's limit on long-running requests refused 1,415 requests. The same flood with the count at 700 changed nothing. See the table in Re-test 5.

**Impact.** RT-15's outage, for as long as the count stays in a band: until 16 more emails to volunteers go out. An org sending close to its cap passes through both bands every day. An attacker who knows about 80 volunteer addresses can push the count into the lower band with 10 requests each, which note R3 already allows, and then needs only made-up addresses: about 36 requests a second fill the queue, which takes about 1,100 IPv4 addresses for a sustained attack, or far fewer for bursts. Unlike R3, this stops staff screens and existing sessions too, once the long-running limit fills.

**Failing test.** None committed, for the same reason as RT-15. Reproduce with the scratch-only endpoint in How to reproduce.

**Remediation.** Stop every request in the band from locking one row. For example, read the marker without a lock; only a request that counted, and finds the marker not yet taken, locks and sets it, and once it is taken every request only reads it. Known and unknown addresses then do the same work except for the one request a window that takes the marker. Then re-run the band floods: they pass when sign-in from other networks stays within 500 ms of quiet with the count at 790 and at 990.

### RT-17 (Low, re-test 5): wrong codes compared as the limit fills are not counted

**What is wrong.** `exchangeCode` checks the org's wrong codes without a lock (`PW_SignInLimits.cls` L145), compares the code, adds a try to the code (`PW_MagicLinkService.cls` L179), and counts the wrong code last (L185). If the org's limit filled in between, the count refuses and rolls back to the savepoint (`PW_SharedLimit.cls` L80-86), which also takes back the try on the code. The guess was compared all the same.

**Reproduction (live, simulated networks).** With the org's wrong codes one short of the cap, 20 volunteers with open codes each got one wrong code at once: 5 were counted, 13 were compared and then refused and undone, and 2 were refused before the comparison. Afterwards 15 of the 20 codes showed no tries, though 18 had been compared. A second round, and a round of right codes, were all refused before the comparison. From an empty count, 300 wrong codes at once: 54 counted, 246 compared and undone.

**Impact.** Checks for one address run one at a time (its own rate-limit row is locked for the whole check), and the count only rises within a window, so each address with a live code gets at most one uncounted guess each time the limit fills, once a window. Codes come only from sign-in emails, and a code lives 15 minutes, so the uncounted guesses are at most about 2 for each email sent: about 2,000 a day at the default caps, on top of about 5,200 counted (54 a window). That raises note R8's ceiling of 4,800 compared codes a day by up to about half, and lets one code take up to 7 guesses instead of 5. Codes stay 6 digits, so the R8 decision covers it.

**Failing test.** None committed: the race happens inside one request. Reproduce with the scratch-only endpoint in How to reproduce.

**Remediation.** Count the wrong code before the code is compared, on one of the five rows, and take the count back (roll back to a savepoint set just before it) when the code is right. The unlocked check still turns a flood away once the limit is full, so the row is held only by the few checks that count. At the least, save the code's try again after the rollback, so five wrong codes still end a code.

**Follow-up (A29).** The rule that only PortalIdentity sends urgent mail was checked only in the score
(each template's `sentBy`), so any service could still pass an urgent template to `sendTemplated` and skip
a person's opt-out and quiet hours. Now `sendTemplated` refuses an urgent template (its row fails with
`PW_Error_Validation`), urgent mail goes only through the static `PW_MessagingSendsService.sendUrgent`,
and the custom Code Analyzer rule `PW_UrgentMailOnlyFromIdentity` fails a scan that finds a call to it
outside `force-app/core/identity` (and Messaging's sends service and its tests). MSG-013 builds it, IDN-008
sends the address-change mail through it, and the scenario "Urgent mail goes only through sendUrgent"
checks it.

### RT-19 to RT-29 (Movement 1 review of the provider area, A32)

**Scope.** A code review of PRV-001, PRV-002, PRV-003, PRV-004, PRV-011, and PRV-012, merged locally
onto `m0/slice-plan`, with no live attack. Line numbers are in `force-app/core/providers/classes/` on
those branches, before merge. The branches' own tests passed and cover none of the findings.

**RT-19 (High): a portal login can approve and re-price its own claim.** The submit saves through the
System class, so the volunteer owns the claim; with Edit on it, an update through the UI API set Status
to Approved and Amount to any value, and the next batch paid it. Clearing Payout, setting Approved again,
and moving the Date into the next period paid it twice. Required fields can't be locked with field
permissions. *Fix:* the portal has Read only; Amount, the receipt, Approved By, and Payout are
system-managed; the trigger `PW_ExpenseClaimGuard` (contract `guards:`) refuses a change to Status,
Person, or Date that did not come through Portwood code (PRV-016).

**RT-20 (High): paying twice by failing or deleting a batch.** The only guard against paying a shift
twice was whether a non-Failed batch covered the period. One failed payout failed the batch, and a
rebuild paid every stipend in the period again; a coordinator could set a batch to Failed, or delete it
(which also unlinked its claims); and two builds at once both paid. *Fix:* Payout Batch and Payout are
read-only to people (only `buildPayoutBatch` and `approvePayoutBatch`, behind the custom permission
`PW_Manage_Payouts`, write them); each attended Assignment records the payout that paid it (Stipend Paid In),
as claims already did; Covered Period is unique, so a second build of a period fails; rows are gathered
`FOR UPDATE`. A failed payout frees its claims and Assignments for the next batch, and a batch is Failed
only when nothing in it was paid (PRV-017).

**RT-21 (High once an adapter acts on the event): forged provider requests.** Coordinators, event
staff, safety officers, and portal users had Create and Read on `PW_Provider_Request__e`. Any of them
could post a Stipend request for any amount; an adapter that pays from the event would pay it before the
result was refused. Read let them see every request in the org. *Fix:* no permission set grants Create
or Read on the event. Every part saves an Outgoing Provider Request (`PW_Provider_Outbox__c`). Change Data
Capture is on for that object, and its change-event trigger, which runs as the Automated Process user,
publishes the requests through `publishProviderRequests` (A33: a flow's scheduled path, the first design,
runs as the person who saved the row, so it could not publish; a scratch-org probe showed the
change-event trigger can, with no permission set, about 16 seconds after the save). The hourly
`PW_ProviderRequestJob` only touches requests still unsent so their change event fires again; it never
publishes. A34: the package does not select the outbox for Change Data Capture (an org with all 5 entities
in use would fail the install); the admin adds it through Set up Portwood, and until then requests wait
unsent, so the guarantee that no person publishes holds either way. Each event carries Signature, an HMAC-SHA256 keyed from
the sign-in pepper, which Apex adapters check with `PW_ProviderRequestSigner.isValid`. The contract tells
adapters to re-read the record and check its Request ID and amount before acting (PRV-013).

**RT-22 (Medium): Mileage at any price.** With no Per Mile rule in effect on the claim's date, the
client's amount was used, and a date in 2000 found no rule. *Fix:* the amount is always miles times the
rule's rate; no rule refuses the claim (`PW_Error_Prv_No_Mileage_Rule`); dates run from January 1 of last
year to today, miles from 0.1 to 500, other amounts from 0.01 to 1,000 (PRV-016).

**RT-23 (Medium): dodging the yearly-limit note.** Approved claims not yet in a payout did not count,
so two 400.00 claims approved in separate calls passed a 500.00 limit. *Fix:* the total, for the year of
each claim's date, adds every Approved claim with no payout (PRV-016).

**RT-24 (Medium): payouts before approval.** Building a batch published a request for every payout,
flagged ones included, while it was Draft. *Fix:* building never sends; `approvePayoutBatch` sends
Pending payouts and holds Over Yearly Limit ones unless a note says why (PRV-017, PRV-018).

**RT-25 (Medium): payment results trusted for the amount.** *Fix:* a Paid amount must equal the
Payment's Amount, negatives are refused, refunds stay within Amount Received (a new field), and Amount is
never written by a result (PRV-014).

**RT-26 (Medium): portal claim flooding.** *Fix:* at most 10 claims per person a day and 30 per network
address an hour through `PW_RateLimiter`; receipts checked by their first bytes; the file title is
"Receipt" and the claim number (PRV-016).

**RT-27 (Medium): skipping the result, the wait, and consent.** *Fix:* consent, package, provider, and
dates are system-managed; `PW_BackgroundCheckGuard` refuses a Status or Person change outside Portwood
code; consent counts only for its own check and package, for 30 days (PRV-015).

**RT-28 (Medium, insider): editing payouts after the checks.** Fixed by RT-20's read-only Payout;
PRV-017's scenario "Staff cannot change or delete a payout or a batch" checks it.

**RT-29 (Low).** `requestCheckout` saves an Outgoing Provider Request instead of publishing, and takes
the amount from the Registration; `sendTestRequest` is admin-only (PRV-014). The payout CSV holds no
Request IDs (PRV-017). `requestCheckout` is system-only and does not scope Registration Ids to a person,
so the EVT-003 caller must pass only the person's own.

**Functional findings, not security.** Rejecting a claim for someone over the yearly limit needed a
note (PRV-016 fixes it); a second Pre-Adverse Notice restarted the wait and emailed again (PRV-015
refuses it); claims on a Failed payout were never paid again (PRV-017 frees them).

**Held.** The guest path resolves the session before any query and fails closed; a client
`assignmentId` is checked against the claimant; error bodies carry only a label key. All four intake
actions check `PW_Provider_Intake`; Correlation IDs are 128-bit random and never taken from the caller; a
result applies once. `configureSlot` is admin-only; the CSV export guards against spreadsheet formulas;
selectors bind their variables and run in user mode.

### RT-30 to RT-38 (INT-010 catch-up red team of intake, A41)

**Scope.** The INT-010 catch-up red team ran `Intake.submitApplication`, the public Apply path, and the
decision rules on `INT-010-intake-catch-up` at `b34268b`. Its tests are in
`tests/security/apex/main/default/classes/PW_RedTeamIntakeTest.cls`. Each `rt` method asserts the safe
behavior, so it fails until its finding is fixed, then moves into the owning package with the fix.
INT-RT-07 shows only in a live org with an active duplicate rule; `tests/regression/api/int/INT-002.spec.ts`
saves its own test people past duplicate rules, and INT-012's script covers the rule itself.

**RT-30 (High): duplicate rules lose public applications.** The new Contact is inserted with no
`Database.DMLOptions`, so an org's duplicate rule on Contact stops the insert, the transaction fails,
and the guest gets a 500 whose body names the duplicate error. That loses the application and tells a
stranger the org holds someone like the person they typed. *Fix (INT-012):* insert with
`DuplicateRuleHeader.allowSave`, which passes Alert rules, and check Possible Duplicate when a rule
matched. A Block rule still refuses, so link the application to the oldest Contact it matched, flagged,
without changing that Contact; auto-approve leaves it for a coordinator. Any other save failure rolls
back, logs once with no person data, and answers the usual thank-you.

**RT-31 and RT-32 (Medium): files.** *Fix (INT-013):* a core `PW_FileTypes` check takes PDF, PNG, JPEG,
GIF, and HEIC by their first bytes, never by name; Portwood sets the title and extension; a file is
taken only on a File question, and a required text question needs text.

**RT-33 (Medium): the email match can be cut off.** *Fix (INT-012):* read the email match first, in its
own query (Email equals, oldest first, LIMIT 1); the phone and last-name candidates only flag possible
duplicates. The paper path uses the same order.

**RT-34 (Low-Medium): timing.** *Fix (INT-014):* the Contact trigger's household step (4 SOQL, 2 DML
with Make Households on) moves to the Application Submitted follow-up for Contacts the public form
inserts; a known applicant's application saves one As sent answer (the name and phone they typed) where
the unknown path inserts the Contact. Both paths then make the same queries and DML.

**RT-37 and RT-38 (Low).** *Fix:* count the per-network limit first and the per-email limit only for a
submission that would be saved, keyed on the address without its plus part, and flag a second
application while one waits (INT-015); time the form from a `formStamp` that `getPublicForm` makes with
a keyed check, and let the honeypot path do the same reads as a real one before it answers (INT-016).

**Functional findings, not security.** Coordinators cannot see most Contacts the public form makes (in
the preview org, Casey Coordinator saw 1 of 34), so the review queue shows names they cannot open.
INT-014 finds the cause first (owner, household Account, or a missing share), then gives each new
Contact the owner Portwood Settings names and queues Chapters sharing for it.

**Held.** `guardTheLargestSubmissionTheContractAllowsFitsTheHeap`, `guardAnApplicationNeverChangesAnExistingContact`,
and `guardOversizedFieldsAreRefused` pass and must keep passing.

### RT-39 to RT-46 (GRP-010 catch-up red team of groups, the lookup sweep, and the calendar feed, A46 and A47)

**Scope.** The GRP-010 catch-up red team ran the portal and staff Groups paths on
`GRP-010-groups-catch-up` at `42fc8e8b`. Its tests are in
`tests/security/apex/main/default/classes/PW_RedTeamGroupsTest.cls`. Each `rt` method asserts the safe
behavior, so it fails until its finding is fixed. RT-45 comes from PRV-021's tests and a sweep of every
user-mode query on the live and branch code. RT-46 comes from the MSG-003 builder's review of the
calendar feed before the maintainer approved its class on PW_Guest.

**RT-39 (High): taking over a volunteer's sign-in.** *Fix:* `addMyGroupMembers` refuses an email any
Contact already uses with `PW_Error_Idn_Email_Taken`, as `saveMyProfile` does, and counts those answers
per leader (5 a day, then `PW_Error_Rate_Limited`) so Add member cannot be used to test which emails
are on file (GRP-017). Sign-in picks the Contact made first when two share an email (CreatedDate, then
Id), whoever changed one last (IDN-014). *Residual (Low, accepted):* a leader can still add a person
with an email no Contact uses yet; if that person later asks for a sign-in link, they sign in to the
Contact the leader made, in the leader's group. They are the email's owner, and they can leave the group.

**RT-40 (High): a minor made a guardian.** *Fix (GRP-017):* only a leader who is an adult is made the
Guardian of a child they add: not a minor, and not someone who has a Guardian of their own. A leader
with no birthdate counts as an adult, because a parent may never have given one. Otherwise the call
answers `PW_Error_Grp_Minor_Needs_Guardian` and makes no one.

**RT-41 (Medium): 401 for another family's Ids.** *Fix:* every Id outside the leader's group, a deleted
Group Member, and someone else's service requirement answer `PW_Error_Not_Found` (404) with the same
message as a missing Id, and the session keeps working (GRP-017, GRP-019); staff `saveGroup` and
`addMembers` answer Not Found for a group or person sharing hides (GRP-017). grp.feature already said
404 since A21; only the unstarted GRP-001 and GRP-003 skeletons on `m0/slice-plan` still say
Not_Authorized, and GRP-010's filled scripts replace them.

**RT-42 to RT-44.** *Decisions (GRP-018):* a portal leader may make new people in 10 calls a day (adding
existing household members is not counted); `getMyGroup` answers the first 200 members (the leader
first, then by name) and counts them all; the portal needs a birthdate for each new person
(`PW_Error_Grp_Birthdate_Needed`), while staff paths keep their rules; a portal leader adds Member or
Minor only, and Leader answers `PW_Error_Validation`.

**RT-45 (Medium): a lookup's parent fields in user mode.** PRV-021's tests proved it: in a user-mode
query, a coordinator who cannot open an admin-made Contact still gets `PW_Contact__r.Name`. This is how
Salesforce works, not a test artifact: sharing filters the records of the object queried and of its child
subqueries, and a lookup field shows its parent's name to a user who cannot open the parent, as a
record page does. It is proven for Name; other parent fields are not proven yet, and
`docs/security/templates/rt-lookup-parent-fields.md` settles them. *Rule (SECURITY.md, User mode):* a
parent's fields from a lookup are shown only for parents `PW_ReadableRecords` (PLT-019) says the caller
can read; otherwise blank, and the row still comes back. Master-detail parents, objects whose
org-wide default is Read, and Users need no check. The check costs 1 SOQL per parent object type, and every operation RT-45 lists has that in its contract budget (A55). *A52 (PLC-006):* `UserRecordAccess.HasReadAccess`
is true for a record a restriction rule hides, so it is never a readability check; use
`PW_ReadableRecords` or a user-mode query of the records. The scan flags a `UserRecordAccess` query and
`HasReadAccess` outside tests (PLT-022), and the one use today, `PW_IncidentsSafetySelector.readable`
(INC-001), moves to user-mode queries. *Sweep:* the selectors that answer a Private or
ControlledByParent lookup parent's fields in user mode, and the catch-up that applies the rule:

| Selector | Fields shown | Owner |
| --- | --- | --- |
| `PW_AssignmentStaffSelector` (live) | AssignmentView.contactName | ASG-010 |
| `PW_GroupsRequirementsSelector` (live), `PW_GroupsDirectorySelector`, `PW_GroupsGroupsSelector` (branch) | ServiceRequirementView.contactName, GroupView.leaderName, GroupMemberView.name, PartnerReportRow.companyName | GRP-010 |
| `PW_ProviderSlotsChecksSelector`, `PW_ProviderSlotsStipendsSelector` (live) | BackgroundCheckView.contactName, ExpenseClaimView.contactName | PRV-010 |
| `PW_ProviderSlotsBatchesSelector` | already checks (PRV-021) | PRV-010 moves it onto the helper |
| `PW_MessagingInboxSelector` (live) | ThreadView.contactName, MessageView.contactName | MSG-008 |
| `PW_RecognitionViewsSelector` (live), `PW_RecognitionAwardsSelector` | ReachedMilestone.contactName, RecentAward.contactName | REC-005 |
| `PW_TrainingCredentialsSelector`, `PW_TrainingCoursesSelector` (live) | CredentialView.contactName, the course roster's names | TRN-006 |
| `PW_WaitlistCoreSelector` (live) | WaitlistEntry.contactName | WTL-004 |
| `PW_DataRequestsRequestsSelector` | DataRequestView.contactName | DRQ-005 |
| `PW_HoursApprovalSelector`, `PW_HoursEntrySelector` (live) | HoursApprovalItem.contactName, programName, shiftName; TimeEntryView.contactName, programName | HRS-013 |
| `PW_ImpactReportSelector`, `PW_ImpactOutcomesSelector` (live) | ImpactRow.programName, ImpactMetricView.programName | IMP-006 |
| `PW_IncidentsSafetySelector`, `PW_IncidentsSurveysSelector` | IncidentView.eventName, shiftName, reportedByName; SurveyComment.volunteerName | INC-007 |
| `PW_ScreeningPipelineSelector` | ScreeningCard.contactName, ScreeningPlanView.programName, roleName | SCR-007 |
| `PW_WaiverSigningSelector` | SignedWaiverView.forContactName, signedByName; WaiverRosterRow.contactName | WVR-007 |
| `PW_EventRegistrationDoorSelector` (live) | ScanResult.partyName | EVT-008 |
| `PW_SwapsSwapsSelector` (live) | SwapOffer.offeredByName, claimedByName, shiftName | SWP-005 |
| `PW_KioskDevicesSelector` (live) | KioskDeviceView.eventName | KSK-007 |
| Placements, Shift Generation, Intake contracts | PlacementView.contactName, roleName; ShiftView.leadName; ApplicationSummary.contactName | PLC-005, SHF-008, INT-007 |

Out of scope: User lookups (reviewer, created by, owner, author, approver, coordinator names), which a
user may see for any active user; master-detail parents; parents whose org-wide default is Read; reads
used only for logic and never answered; and portal System classes, which filter to the identity's own
records. Where a blank name would break a screen (the door, rosters), the persona needs a share for those
people, as PLC-006 gives supervisors, not a hidden name.

**RT-46 (Medium): the calendar feed key (A47).** The maintainer approved `PW_GuestCalendarFeedResource`
on PW_Guest on three conditions: the key is unguessable, per volunteer, and revocable, with red-team
tests. *Fix (MSG-003):* `newMyCalendarFeed` makes the key from 32 random bytes
(`Crypto.generateAesKey(256)`, base64url, 43 characters), stores only its SHA-256 and the day it was
made, and shows it once; `getMyCalendarFeed` only reads; `turnOffMyCalendarFeed` clears both fields. The
feed checks the key's shape before any Contact query and answers one 404 for a bad shape, an unknown
key, an old or turned-off key, and an Inactive or Do Not Place volunteer; every 404 counts toward 20 an
hour from one network. The ICS holds only the volunteer's own upcoming Requested or Confirmed shifts,
each with a UID, its times, the shift's name, and the location's name. `PW_RedTeamCalendarFeedTest`
(tests/security/apex) proves each of these. *Migration:* once the new code is live, the conductor clears
Calendar Feed Digest on every Contact whose Calendar Feed Made On is blank (made under the old scheme),
first in pwv-preview (`scripts/migrations/a47-clear-old-calendar-feeds.apex`, MSG-003).

*Red-team results (MSG-003, `PW_RedTeamCalendarFeedTest`, run as a user with no object access, through
`PW_GuestCalendarFeedResource` with no session):*

| Test | Attack | Result |
| --- | --- | --- |
| `rt46aGuessedKeysAnswerNotFoundAndHitTheNetworkLimit` | 21 well-formed random keys from one network, then the real key from that network and from another | 20 answer 404, the 21st 429; the real key answers 429 from the guessing network and 200 from another |
| `rt46bAKeyOfTheWrongShapeLooksNobodyUpButStillCounts` | A 64-character hex key, then a well-formed unknown key | 404; the wrong shape reads only its rate bucket (1 query), the well-formed one adds the digest lookup (2) |
| `rt46cAnOldKeyStopsTheMomentANewLinkIsMade` | The first link after Get a new link | 404; the new link answers 200 |
| `rt46dAKeyStopsWhenTheFeedIsTurnedOff` | The link after Turn off | 404; digest and Made On are blank |
| `rt46eOneVolunteersKeyNeverShowsAnothersShifts` | Ava's key; Ben's stored digest used as a key | Ava's feed holds only her shift, Assignment, and none of Ben's data; the digest answers 404 |
| `rt46fInactiveAndDoNotPlaceVolunteersGetNoFeed` | Keys of Inactive, Do Not Place, and Active volunteers | 404, 404, 200 |
| `rt47MalformedOversizedAndTraversingKeysAnswerNotFound` | Empty, `.ics` only, oversized, 42 and 44 characters, padding, `+/`, double ending, SOQL quote, `%2F` and `../` traversal, extra segments before and after, trailing slash, whitespace, non-ASCII, a Contact Id | Every one 404 with only `labelKey` and `message`, no technical detail; `.ICS` in capitals still works |
| `rt46gTheFeedHoldsOnlyShiftTimesNamesAndPlaces` | Read the ICS for a volunteer with email, phone, and a shift with notes and a check-in code | Only the allowed ICS properties; no name, email, phone, Contact Id, notes, check-in code, key, or digest; `no-store` |
| `rt46hTheResourceReachesNoOtherObject` | Shift and Assignment Ids, `Contact/<Id>`, a SOQL query string, `../messaging/...`, `../../sobjects/...` | Every one 404 with no record data; the user has no Contact access of its own |
| `rt46iTwoHundredShiftsStayWithinHeapCpuAndQueryLimits` | A feed with 200 upcoming shifts | 200 events, under 1500 ms CPU, under 1 MB heap, at most 4 SOQL and 1 DML |

**Functional findings, not security (GRP-010).** Picking an existing member as a group's leader left
their member type Member (GRP-018). A finished requirement showed its saved status, not Met: the status
is now worked out (Closed, Met, Overdue, Active; GRP-019). The team days menu is under Events, as the
screen definition says; grp.feature and GRP-005's article now say Events too, and GRP-010's GRP-005 UI
script must open Events. A Make shift step for a request deleted while the list was open shows the
PW_Error_Not_Found message; a request missing when the step loads shows the screen's own gone text.
`PW_Volunteer_Group_Record_Page` was never made, so no record page places the group members card, and
companies had none either (GRP-020). Persona users landed on Change Your Password through frontdoor, and
a full regression run passes exchangeLink's 30 sign-ins per 15 minutes (PLT-018: a reset of the
rate-limit buckets in scratch orgs only, never a bypass in code).

**Held.** `guardGetMyGroupNeverServesAnotherFamily` and the other `guard` methods in
`PW_RedTeamGroupsTest` pass and must keep passing.

## Attacks that held

Each has a `[guard]` script in `tests/security/api/identity.security.test.ts` that passes today and must keep passing.

| Attack | Result |
| --- | --- |
| Replay a magic link after use; use its code after the link | Refused. The challenge is consumed once, under a row lock. |
| Twelve parallel exchanges of one link (and of one code) | Exactly one session issued. `FOR UPDATE` serializes them. |
| Session after revocation, after expiry, for a deleted Contact | Refused. The query filters revoked, expired, and blank-Contact sessions. |
| Missing, blank, 43-character unknown, malformed, 5,000-character, SOQL-injection, and script tokens | All refused with one identical 401 body. Tokens are format-checked and only ever bound. |
| Email enumeration by content | Known and unknown addresses get byte-identical answers. |
| Email enumeration by timing | First report: median 228 ms (known) against 225 ms (unknown) over 25 pairs, within network noise, because every request queued a job. Since RT-12's fix only known addresses queue one, and the gap is back: see RT-13. |
| Unicode look-alike addresses (`ſ` for s, `ı` for i) | SOQL does match them to the volunteer's Contact, but `requestLink` looks the typed address up in a map keyed by the stored address, so the look-alike gets no Contact, no usable challenge, and no email. See note N1. |
| Spoof the client IP with `X-Forwarded-For`, `True-Client-IP`, `X-Salesforce-SIP`, `X-Real-IP`, `Forwarded` | `RestContext.request.remoteAddress` and `X-Salesforce-SIP` kept the real address. `X-Forwarded-For` keeps the client's value as its first entry, so never read an IP from it. |
| Poison the sign-in link host with `X-Forwarded-Host` | No effect on `Site.getBaseUrl()` or `Site.getBaseSecureUrl()`. |
| Read sign-in records as the guest through REST query, sobjects describe, UI API, and GraphQL on the site proxy | All refused; no digest ever returned. (The spike's own evidence covers the same for its objects on ten paths.) |
| Token in server logs, URL, referrer | The link value travels in the fragment, which browsers never send. The spike page removes it from the address bar. The site sends `Referrer-Policy: strict-origin-when-cross-origin`. `PW_ErrorLog` masks long random values. |
| Guest Apex REST responses cached by the site CDN | Not cached: Apex REST answers `Cache-Control: no-store, private` and `x-sfdc-edge-cache: none`, even with `enableApexCDNCaching` on. |
| Constant-time comparison | `PW_Digest.constantTimeEquals` compares every character whatever the lengths; matching is done by an indexed query on the digest first, which leaks nothing about the secret. |
| Large org mode escalation | By review: `resolve` refuses tokens in Large mode, refuses the guest user, and refuses internal users (no `ContactId`). The spike's evidence shows the platform refuses a logged-in Apex REST POST without `X-CSRF-Token`. Not re-run live (needs a portal user's password). |

## Notes (no finding today)

- **N1, look-alike addresses.** SOQL equality folds `ſ` (U+017F) to `s` and `ı` (U+0131) to `i`; `PW_Digest.normalizeEmail` does not. The only thing that stops a look-alike reaching a volunteer is that `PW_IdentitySystem.contactIdsByEmail` keys its map on the stored address. If that lookup ever changes (for example "take the first row"), every `s` and `i` in an address doubles the attacker's request and code-check budget. Safer: reject addresses with non-ASCII characters, or normalize with NFKC and case folding before digesting.
- **N2, scopes are enforced by callers.** `resolve` returns a `contactId` for kiosk and lead sessions too; each endpoint must check `hasScope`. A `resolve(token, requiredScope)` that fails closed would make the safe call the easy one.
- **N3, debug logs.** Raw link values, codes, and session values pass through Apex variables (`Issued`, `Delivery`, `SessionResult`) and appear in a FINEST debug log. Never leave a trace flag on the site guest user.
- **N4, site surface (spike).** The Network and CustomSite turn on things the React portal does not use: `enableAuraRequests`, `allowStandardPortalPages`, `enableApexCDNCaching`, and the `admin` profile as a member group. None was exploitable here; turn off what the portal does not need.
- **N5, email digests.** `PW_Email_Digest__c` is an unsalted SHA-256 of the address, so anyone who can read it can learn, from a list of candidate addresses, who tried to sign in (including people who are not volunteers). RT-04's field-level fix covers it.
- **N6, Ids to the client.** The spike's `whoAmI` returns the Contact Id. Real DTOs should not send record Ids the page does not need.
- **N7, test as the real guest.** The platform tests use a Minimum Access internal user as a stand-in for the guest. RT-03 and RT-05 only appear as the real site guest user; guest-path tests should run as that user.
- **N8, device label.** The client sends it (80 characters, control characters removed) and staff see it. React and LWC escape it; never render it as HTML.
- **N9, the generated sign-in contract carries no IP.** On `m0/contracts`, `requestSignIn` promises limits "by email and IP", but neither `PW_SignInRequestDto` nor the generated `PW_GuestPortalIdentityResource` passes a source IP to the service, and `exchangeCode` has no IP at all (RT-01). With RT-10 a blank IP means no IP limit, so the service must read `RestContext.request.remoteAddress` itself (never `X-Forwarded-For`). The generated `PW_GuestRestSupport` does catch every exception and answer one generic body, which covers RT-09's 500 at that layer, but it logs through `PW_ErrorLog`, which drops guest errors (RT-05).

### Re-test notes (no finding)

- **R1, the pepper and "Protected".** `PW_Identity_Setting__c` is a protected custom setting, but protection does nothing in a package with no namespace: a System Administrator can read the pepper in Setup or with SOQL. A Portwood Admin cannot (tested). That is acceptable, since a System Administrator can run Apex anyway, but the setting's description should not say only Portwood Apex reads it.
- **R2, Portal Address (fixed in re-test 2; closed in re-test 3).** It used to accept any https URL, so a typo would hand link values to whoever owns the mistyped host. Since `106e81b`, `PW_PortalAddress` accepts only https on a host in the org's `Domain` table, checked before each use, and every bypass tried in Re-test 2 was refused. One gap remains: the `Domain` table also lists the org's Salesforce Sites domain, which does not serve the portal. Accept only the domains of the portal's own site (`DomainSite` for that site). The settings screen must call `isOrgSiteAddress` when Portal Address is saved, as the class says; no screen exists yet.
- **R3, caps as a lever (closed in re-test 3; its last edge closed in re-test 4).** Anyone can use up one volunteer's 10 sign-in emails a day, or, with about 100 real addresses, the org's 1,000, and so stop sign-in by email until the window ends (up to 24 hours later). Since `106e81b` the cap also stops new codes, and each request past it still retires the volunteer's open challenge, so a link already sent stops working. Sessions (30 days) keep working. The trade-off is reasonable, since the cap protects the org's shared email allowance. To make it harder to use: keep some of the cap for the first email of the day to each address, so repeats cannot starve first sends, and show staff in the Console when the cap is hit (it is logged as a warning).
- **R4, which address a merge keeps.** If staff merge a volunteer's record into an impostor's and keep the impostor's address, the impostor's session stays valid on a record that now holds the volunteer's history. No session check can catch that. The merge how-to should tell staff to keep the address the volunteer proved, and to look at sign-in sessions before merging.
- **R5, guest log writes.** The RT-05 fix writes a `PW_Error_Log__c` row directly when the guest cannot publish. If some guest input can trigger an unexpected error on demand, each request becomes a stored row. Limit log writes per network.
- **R6, the sender.** Sign-in emails go out as the site guest user, from its platform-generated address (not a person's). For trust and deliverability, send from an org-wide email address set in Portwood Settings.
- **R7, the email reserve.** In the scratch org (15 single emails a day) the jobs sent 18 with no "allowance used up" warning: the platform reserve did not stop parallel jobs at the edge. The Portwood daily cap, a row-locked rate-limit bucket, is the control that holds; keep its default well under the org's allowance.
- **R8, the org-wide wrong-code limit (re-test 2; 8-digit codes decided in A13 and built in IDN-009, for re-test 6; RT-17 raises the ceiling below by up to about half).** Wrong Codes per 15 Minutes (50) caps guessing at 4,800 code checks a day for the whole org. An attacker who spends all of it needs about 160 real addresses (30 checks each a day) and about 960 sign-in emails to them (5 wrong codes end a code), nearly the whole daily email cap. That is roughly a 1 in 200 chance of one takeover a day, or about 1.75 a year, while code sign-in and most sign-in email are off for everyone. Before `106e81b` there was no ceiling at all. The cost: two networks and made-up addresses can keep code sign-in off for the whole org around the clock (about 50 requests every 15 minutes). Links and existing sessions keep working, so this hurts people who read email on one device and sign in on another, such as at an event kiosk. To get both a lower takeover rate and a lockout that takes more networks, use 8-digit codes. Then the email cap alone (1,000 a day, 5 tries each) bounds guessing at about one takeover in 55 years at full spend. The wrong-code limit could rise to, for example, 500 per 15 minutes, and the lockout would then need 17 networks.
  **IDN-009 (branch `IDN-009-eight-digit-codes`, for re-test 6).** Codes are 8 digits, 100,000,000 values, from `PW_Digest.randomDigits` (rejection sampling on `Crypto.getRandomLong`, leading zeros kept), emailed as two groups of 4. A code of any other form (another length, a letter, a space, blank) is now checked as a wrong 8-digit code: it counts against the address, the network, the org's wrong codes, and the code's 5 tries, and gets the same answer after the same database work (`PW_SignInLimitsTest`, and the `[guard]` for it in `identity.security.test.ts`). Before, it was refused with no count. At the defaults, one address has at most 30 codes compared a day (code checks per day), a 1 in 3,333,333 chance; the most the settings themselves allow (10 sign-in requests an hour for 24 hours, 5 wrong tries each: 1,200) is 1 in 83,333, against 1 in 833 with 6 digits. The whole org compares at most 54 wrong codes a window (50, plus 4 for requests counting at the same moment), 5,184 a day: about one right guess in 53 years at full spend, against one every 193 days with 6 digits. Those ceilings count every compared code only with the RT-17 fix (`0d78155`, also for re-test 6). Raising the wrong-code limit is left to a product decision.
- **R9, the `test.todo` check (closed in re-test 3).** `tools/generators/security-todo` catches `test.skip`, `test.only`, literal `skip`/`todo`/`only` options, and `t.skip()`. It does not catch a skip option set from a variable (`{ skip: !process.env.X }`), an early `return` inside a test, or a CLI skip pattern. It also lets any red script be parked under any open card. Allow `test.todo` only for findings this report lists as Open, and keep reviewing changes to `tests/security`.

## Not covered yet

These attacks from the plan need code that does not exist yet. Re-run them when it lands: swapping record Ids between volunteers, field allow-lists on volunteer data (date of birth, background check results), kiosk and shift lead tokens, reports and dashboards, Insights exports, the provider result endpoint, and the `returnPath` of `requestSignIn` (must stay a portal path; test for open redirects such as `//host`, `/\host`, and encoded forms), and an email change through the portal (`saveMyProfile` must prove the new address before it becomes the sign-in address, or a stolen session becomes a permanent takeover). Not proven either way: whether `PW_SourceNetwork.subject`, which reads `RestContext.request.remoteAddress`, sees each visitor's own address or the Experience site's proxy for every portal call. If it is the proxy, every per-network limit (sign-in, intake, claims) is one allowance for all visitors. IDN-013 probes it in a scratch org and fixes `PW_SourceNetwork` if needed.
