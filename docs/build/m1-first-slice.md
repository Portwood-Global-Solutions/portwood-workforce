# Movement 1: the first slice and the fast lane

Status: **running**. The maintainer approved Movement 1 on Dec 13 and widened a **fast lane** (below)
to all of Movement 1, until the app works end to end. Then the full rules come back (card `CON-005`).

## Why a slice first

The preview org (`pwv-preview`) runs Movement 0: a Console with one demo wizard on fixed sample
answers. The task board orders Movement 1 by dependency waves. That order merges 44 wave 1 cards,
most of them services with no screen, before anyone can click a real task. So the first cards of
Movement 1 are re-sequenced into one thin flow that works end to end on real records. The flow has
no mock transport, no sample answers, and no fixed inputs, and each card deploys to the preview org
the day it merges.

The flow:

1. A coordinator creates an event in the Console.
2. They add roles and shifts. The wizards save real records.
3. A volunteer finds the shift in the portal and signs up, in small org mode with a magic link.
4. The volunteer gets the confirmation email.
5. Staff check the volunteer in on the day.
6. The hours are recorded.

The cards are marked in the score with `slice: first` and a `priority` (their merge round). The
validator checks the order, and the task board shows it (`docs/build/task-board.md`, "Slice:
first"). Both are described in `score/tasks/README.md`.

## The flow, step by step

| Step | Screen (route) | Operations it calls | Cards |
| --- | --- | --- | --- |
| 1. Create an event | New event wizard (`#/events/new`) | `EventRegistration.saveEventDraft`, `publishEvent`, `listEvents`; `ShiftGeneration.listPrograms`; `ProviderSlots.getSlotStatuses` | EVT-004 screen; EVT-001, SHF-001, PRV-001 services |
| 2a. Add roles | New program wizard (`#/programs/new`) | `ShiftGeneration.saveProgramDraft`, `publishProgram`, `listPrograms` | SHF-004 screen; SHF-001 service |
| 2b. Add shifts | Recurring schedule wizard (`#/schedules/new`) | `ShiftGeneration.listPrograms` (with each program's roles, A1), `previewPattern`, `publishPattern` (with the event, A2); `EventRegistration.listEvents`; `Setup.saveWizardDraft` | SHF-005 screen; SHF-001, SHF-002, EVT-001, SET-003 services |
| 2c. Wizards save real records | Every Console wizard | `Setup.saveWizardDraft`, `listWizardDrafts`, `discardWizardDraft` | CON-001 (live transport), CON-002 (live drafts) |
| 3a. Open the portal and sign in | Portal shell, Sign in (`{{site}}/#/sign-in`) | `Setup.getPortalBranding`; `PortalIdentity.whoAmI`, `requestSignIn`, `exchangeLink`, `exchangeCode` | POR-002 site and scaffold; POR-001, IDN-004 pages; SET-002, IDN-001 services |
| 3b. Find a shift and sign up | Sign up for a shift (`{{site}}/#/shifts`) | `ShiftGeneration.listOpenShifts` (public, A3); `Assignment.claimShift`, `claimShiftForMembers`; `Eligibility.checkMyEligibility`; `Waitlist.getMyWaitlistPlace` | ASG-004 page; SHF-007, ASG-002, ELG-001, WTL-001 services |
| 4. Confirmation email | (email) | `Messaging.sendTemplated` with `PW_Shift_Confirmation`, sent by `claimShift` | MSG-001, ASG-002 |
| 5. Check in on the day | Today (`#/today`) | `ShiftGeneration.listCalendar`; `Assignment.listShiftRoster`; `Hours.applyRosterActions`, `addWalkIn`, `closeOutShift` | HRS-004 screen; SHF-003, ASG-001, HRS-001 services |
| 6. Hours recorded | Today, close-out summary | `Hours.closeOutShift` writes Hours and Hours Status on the Assignment | HRS-001 (decision D4) |

Supporting cards pulled in because a slice service calls them: MSG-001 (every email), WTL-001
(claim, cancel, and check-out promote from the waitlist), ELG-001 (claim checks eligibility).

## What "real" means here

- **In the org, screens call live services.** CON-001 puts the Console on the Apex REST transport
  (decision 0002) and keeps the mock transport for Vitest and local dev. CON-002 replaces the
  Movement 0 memory drafts with live drafts. The portal uses its generated fetch transport on the
  `PW_Volunteer_Portal` site (decision 0001), which POR-002 brings over from the spike.
- **A card merges only after the cards that build what it calls** (D6). Its builder starts earlier,
  on the generated mocks (screens) or the generated stubs and test doubles (services), as build rule
  1 says. The merge waits, so the preview org never shows a "not built yet" (501) answer. The
  validator checks this for slice cards, and the board lists it as "Merges after": the `depends_on`
  cards plus the cards that implement each consumed operation. After the slice the conductor applies
  the same rule to every card (see "After the slice").
- **Real records.** The maintainer creates the program, event, shifts, and sign-up in the preview org
  by clicking. Sample data is never needed to walk the flow (see the deploy rule below).

## The fast lane

The maintainer approved it for all of Movement 1, until every golden journey is clickable in the
preview org. `docs/build/org-checks.md` has the commands.

**Per card, before it asks to merge**: `npm run ci:local -- --fast --org pwv-preview --card <ID>`.
That is the quick static checks, Vitest of a touched UI bundle, the Code Analyzer scan at zero, and,
holding the preview org's deploy lock, a deploy of only the changed metadata, the card's own Apex test
classes, and the guest security suite when guest-facing code changed. No fresh scratch org per card,
no coverage gate, no regression scripts.

**Per merge round**: the round's cards merge onto one integration branch, and
`npm run ci:local -- --full` runs once on it in a fresh scratch org: every static check, the scan at
zero, every Apex test with the coverage gate, the guest security suite, and the whole regression
suite. A failing round is bisected to the card, which is dropped and sent back; the rest merge. Then
the preview org is synced with main (`--fast --deploy-all`, under the lock). `--full` also runs before
any gate.

**Deferred, not dropped.** The fast lane puts off, for every card: tests written apart from the code
by a separate test writer (build rule 2), the regression scripts (standing rule 13), the how-to
article (standing rule 12), the red team pass for guest and public paths, and the full suite on every
merge. So nothing is lost, each module has one **catch-up card** (`section: catchup`) that covers
every card of the module that is not done and names what each one owes, one line per card. The
validator fails if a card that is not done is covered by no catch-up card, or by two.

| Catch-up card | Covers | Catch-up card | Covers | Catch-up card | Covers |
| --- | ---: | --- | ---: | --- | ---: |
| ASG-010 | 12 | INC-007 | 6 | PPL-002 | 2 |
| CHP-006 | 7 | INS-007 | 6 | PRV-010 | 11 |
| CON-003 | 3 | INT-007 | 6 | REC-005 | 4 |
| DRQ-005 | 4 | KSK-007 | 6 | RET-006 | 5 |
| ELG-004 | 3 | MAT-006 | 5 | SCR-007 | 6 |
| EVT-008 | 10 | MIG-005 | 4 | SET-006 | 9 |
| GRP-010 | 9 | MSG-008 | 8 | SHF-008 | 10 |
| HRS-013 | 12 | PLC-005 | 4 | SWP-005 | 4 |
| IDN-007 | 9 | PLT-003 | 5 | TRN-006 | 5 |
| IMP-006 | 5 | POR-003 | 2 | WTL-004 | 3 |
| | | | | WVR-007 | 6 |

**Restoring the full rules**: `CON-005`, "Restore the full rules", depends on all 31 catch-up cards.
It makes `--full` the default of `npm run ci:local` for every merge, keeps `--fast` for local
iteration only, and updates `docs/build/org-checks.md`, the pull request template, and this page.

The catch-up work is roughly 191 cards × 0.75 h ≈ 143 builder-hours: about 18 hours with 8
builders, 9 with 16, plus one `--full` run per round.

## Gates, amendments, and decisions

| # | What | State |
| --- | --- | --- |
| G0 | The maintainer's go | **Given** (Dec 13), with the fast lane |
| G1 | Portal site and app scaffold | **Now card POR-002**, priority 1 in the slice. POR-001 depends on it. Not a Gate 0 close-out. |
| A1 | `ProgramView.roles` (`RoleSummary`: roleId, name, visibility), filled by `listPrograms` | **In the contract** (SHF-001 builds it; SHF-005 offers the chosen program's roles) |
| A2 | `ShiftPatternDraft.eventId`, saved as the new Shift Pattern field Event (`PW_Event__c`) and copied to every shift | **In the contract and model** (SHF-002 builds it; SHF-005 gets an optional "Which event" step and moves to priority 3) |
| A3 | Public `ShiftGeneration.listOpenShifts` in a new Openings part | **In the contract**, built by new card **SHF-007** (priority 1). ASG-004 lists open shifts through it. MAT-001 leaves the slice; `Matching.recommendShifts` stays with CHP-003 and a later "shifts for you" page. |
| A4 | `publishEvent` refuses an event with no ticket type | Not taken; the demo event gets one free ticket type (D5) |
| A5 | `ShiftGeneration.generateShifts`: 2 DML, writes Shift and Shift Pattern (it inserts the shifts and moves each pattern's Shifts Made Through) | **In the contract** (SHF-002) |
| A6 | `ShiftGeneration.publishPattern`: 3 DML; the third sets the system-managed Shifts Made Through in system mode through `PW_ShiftGenerationJob.markGenerated` | **In the contract** (SHF-002, which owns the job) |
| A7 | Staff `ShiftGeneration.listLocations` (`LocationSummary`: locationId, name, active) in a new Locations part, and `ShiftView.locationId` | **In the contract**: new service card **SHF-009**; follow-ups **SHF-010** (the Where step in New Program, after SHF-004) and **SHF-011** (Close for a day on the Calendar, after SHF-006); SHF-003 fills `locationId` |
| A8 | `HoursApprovalItem.programId` and `programName` | **In the contract** (HRS-003 fills them; HRS-005 filters by program through `listPrograms`) |
| A9 | New `People` contract with staff `listPeople` (search by name or email, paged, user mode) | **In the contract**: new module PPL, card **PPL-001**; HRS-006's Who step consumes it |
| A10 | Sharing option A in the Chapters contract: `recalculateSharing` also keeps Chapter Staff and the `PW_All_Staff` group in step (5 SOQL, 3000 ms CPU); `shareChapterRecords` shares records with no chapter, and every record while Chapters is off, with `PW_All_Staff` | **In the contract**: follow-up **CHP-007** after CHP-005 and PLT-002. The contract names `PW_Chapter_Staff__c`, which PLT-002 adds to the model; until then the validator warns. |
| A11 | Model gap: `Assignment.rateAssignments` takes a note with each rating (`AssignmentRating.note`, up to 1,000 characters), but the Assignment has no field to keep it | **Proposed as card ASG-012**, a follow-up of ASG-001 and PLT-002: `PW_Assignment__c.PW_Rating_Note__c` (Long Text 1,000, `staffOnly`), saved by `rateAssignments`. The contract does not change. Until it merges, ASG-001 saves the rating and drops the note. |
| A12 | Events gaps found by the builders: staff need each ticket type for walk-ups; a waitlisted booking needs its place in line; `registerPublic` needs `PW_Error_Evt_Sold_Out`; promotion to a paid ticket needs a rule; ticket QR codes need a library with no CDN | **In the contract and model**: `EventView.ticketTypes` (`EventTicketTypeView`) in card **EVT-009** (after EVT-001; listEvents 4 SOQL, saveEventDraft and publishEvent 6); `RegistrationResult.waitlistPosition` and the sold-out answer in **EVT-010** (after EVT-003); the paid seat hold (D12) in **EVT-011** (after EVT-003 and EVT-010): Registration `PW_Hold_Expires__c`, Payment Status `Expired`, setting `PW_Paid_Hold_Hours__c` (48), templates `PW_Event_Seat_Held` and `PW_Event_Hold_Expired`, the hourly `PW_EventHoldJob`, promoteEventWaitlists 9 SOQL and 5 DML; the vendored QR library in **PLT-006** (`src/ui/qr/`, both bundles). EVT-005 and EVT-006 depend on them |
| A13 | Identity gaps: scratch orgs cannot make portal users; IDN-003 picks people with `getSettings`; budgets of `referFriend` and `saveMyProfile`; changing a portal email needs proof from both addresses; 6-digit codes; `en_US` | **In the contract and model**: **PLT-005** sets `enableOotbProfExtUserOpsEnable` in the scratch definitions, and IDN-003's article has the subscriber step; IDN-003 consumes `getSettings` now and **IDN-010** moves it to `listPeople`; `referFriend` 4 SOQL; `saveMyProfile` never writes the email and has a real budget; the email change (D10) is the public `confirmEmailChange` in a new EmailChange part, built by **IDN-008** with Login Challenge `PW_Purpose__c`, `PW_Stage__c`, and `PW_New_Email__c` and three templates; 8-digit codes (D11) in **IDN-009**; `preferredLanguage` uses the global `Language` enum (`en_US`, `es`); MSG-001 HTML-escapes merge values |
| A14 | Provider gaps: requests and results ran with the caller's sharing and no intake rule; Background Check and Expense Claim had no sharing; three budgets were low; PRV-004 lacked mileage and stipend rules | **In the contract and model**: `PW_ProviderSlotsChecksSystem` (PRV-002) and `PW_ProviderSlotsPaymentsSystem` (PRV-003) publish `PW_Provider_Request__e` with data scoped to the resolved Contact and take results only for an open request and an allowed status change (`PW_Error_Prv_Bad_Status_Change`); each result action needs the custom permission `PW_Provider_Intake` (Admin), and gifts get it in **PRV-011**; `shareChapterRecords` shares Background Checks and Expense Claims by their person's chapter (10 SOQL; PLT-002 adds the reasons, CHP-007 the shares); budgets requestBackgroundChecks 3 DML, requestCheckout 2, buildPayoutBatch 4; PRV-004 adds `assignmentId`, the mileage rule of the assignment's program, and a 255-character description, and **PRV-012** adds hourly and per-shift stipends. POR-001 reserves `#/waivers`, `#/tickets`, and `#/events`. Safety officers already read Contact |
| A15 | Contacts with no Account are private, so staff could not see volunteers: no Portwood set has View All on Contact, the all-staff group never shared a Contact, and most volunteers had no Account. Checked in a scratch org (deleted after): with Contact sharing Private, a Manual ContactShare on a Contact with no Account is saved but gives no access, to a user or a group; on a Contact with an Account it works; View All on Contact shows both. With Controlled by Parent, ContactShare and `AccountShare.ContactAccessLevel` cannot be written (typed code does not even compile there), and Contact access follows `AccountAccessLevel` | **In the contract and model**: `People.assignHouseholds` in a new Households part, built by **PPL-003**: one household Account per volunteer (never one shared Account), owned by the new Household Owner setting, skipped with NPSP households or Make Households off (Person Account orgs, as our scratch orgs and pwv-preview are, get business household Accounts with the business record type set explicitly; person accounts are untouched); the Contact trigger calls it, and the nightly `PW_HouseholdJob` backfills. **CHP-008** (after CHP-005, CHP-007, and PPL-003) shares every volunteer with `PW_All_Staff` and their chapter group: a Manual ContactShare, or under Controlled by Parent a Manual AccountShare (Edit on a household Account, Read on any other), built as dynamic SObjects; `shareChapterRecords` 12 SOQL. New optional set `PW_Contact_View_All` (View All on Contact, no field access, through a new `recordsOnly` model option), never assigned by Portwood. IDN-003 depends on PPL-003, because a portal user needs a Contact with an Account whose owner has a role |
| A16 | Bulk sends had one opt-out class, news, so a message to a shift roster skipped everyone who had not opted in to news | **In the contract and model** (D13): Bulk Send Kind (`PW_Kind__c`: Operational, News), `BulkSendKind` on `MessageDraft` and `PendingSend`, and a new template opt-out class `operational` for `PW_Bulk_Message`. The Tag audience has no tag model: `sendMessage` refuses it with `PW_Error_Validation`, and a later card, MSG-010, comes with a tag amendment after Movement 1 (kept off the board, because the catch-up MSG-008 and then CON-005 would wait for it). MSG-007's scenarios cover the kind |
| A17 | Builder gaps from ELG-002, MAT-002, and WVR-006: `.gitignore` `reports/` also hid the force-app report folders; the Compliance folders were public; `SkillsAndAvailability.maxDistanceKm` had no field; ELG action keys had no convention | **Fixed or on cards**: `.gitignore` ignores only `/reports/code-analyzer/`. New **WVR-008** (follows WVR-006, after PLT-002) shares the Compliance report and dashboard folders View with `PW_All_Staff` and drops public access. New Contact field Max Travel Distance (km) (`PW_Max_Distance_Km__c`, Number(5,0), the access of the other preference fields) and **MAT-007** (follows MAT-002) to save and return it. `actionKey` is `signWaiver`, `takeCourse`, `addCredential`, or `startBackgroundCheck` (described in the Eligibility contract, for ELG-001 and ELG-003) |
| A18 | Builder gaps from SHF-001 and SHF-002: a coordinator could not edit a program another coordinator made that day, because the chapter or all-staff share was written only at night; generated shifts left the Check-In Code blank; `publishPattern` 3 DML and `generateShifts` 2 DML with writes Shift and Shift Pattern | **In the contract and on cards**: option A already covers the rest (PLT-002 and CHP-007 share Programs Read/Edit with the chapter group or `PW_All_Staff`; Roles, Shifts, and Role Requirements follow the Program; Role Requirement is master-detail on the Role side and needs only Read on the Requirement, through `writeRequiresMasterRead`). New `Chapters.queueSharing` (system, a Queueable `PW_ChapterSharingQueue`, one per transaction) on **CHP-008**; new **SHF-012** (follows SHF-001) calls it after a program save, so others can edit it in seconds. New **PLT-007**: a Shift trigger gives every new shift an 8-character Check-In Code, whoever made it. The two budgets were already in the contract (A5, A6) |
| A19 | Security (RT-18): identity mail would log its codes and links in the Message staff can read, and address-change mail could wait for quiet hours or be skipped for an opt-out | **In the score and tooling**: `secret: true` merge values (`loginLink`, `loginDigits`, `joinLink`, `approveLink`, `verifyLink`, `myDataLink`, `manageLink`, `actionKey`) reach only the sent email, with `email.hiddenValue` in the Message and logs, and a send that carries one is never held; a new `urgent` class for `PW_Login_Link` and the three address-change templates; `TemplatedSend.language` for mail to a plain address; the template validator checks both. MSG-001 builds it; IDN-008 sends the address-change mail this way and changes `score/screens/my-profile.yaml` so a save keeps the session |
| A20 | Builder gaps from IMP-001, IMP-005, MIG-001, MIG-002, HRS-001, SET-004, and HRS-009 | **In the contract, model, and on cards**: Impact Metrics get the sharing reasons `PW_All_Staff__c` and `PW_Chapter_Member__c`, and new **CHP-009** shares them Read/Edit like Programs (and calls `queueSharing` from `saveMetric`), so any coordinator can log entries; new **IMP-007**, the twin of WVR-008, shares the Impact report and dashboard folders View with `PW_All_Staff`. The import refusal for coordinators is class access: only Portwood Admin's set has `PW_ConsoleImportResource` (checked in `score/permissions/contracts.yaml`; the scenarios now say so). `stageV4sMigration` refuses more than 3,000 records of one kind with `PW_Error_Too_Many`. `closeOutShift` adds `PW_Error_Hrs_Shift_Not_Today`. Coordinators and Chapter Coordinators read `Contact.MobilePhone` (Mobile) for walk-in matching. MIG-001 and HRS-001 list their split classes. New `Setup.listStaffUsers` (new **SET-011**, follows SET-001 and SET-010; SET-004 consumes it). New `Assignment.listMyLedShifts(fromDate, toDate)` (`from` is an Apex reserved word; new **ASG-014**, follows ASG-002 and ASG-013; HRS-009 consumes it) |
| A21 | Builder gaps from TRN, IDN, WTL, SET, HRS, MSG, WVR, SHF, PRV, PPL, and SHF-008, plus three security fixes | **In the contract, model, and on cards**: new **PLT-008** shares the hours, event, insights, and retention report folders with staff only, and `score/reports/` names every folder, report type, report, and dashboard (Hours by Program reads metric snapshots; `PW_Time_Entries` replaces `PW_Time_Entries_With_Shifts`). New **TRN-007** (`listCourseRoster`) and **TRN-008** (Manage who takes a course) take the roster work out of TRN-003. Uploads are capped at 2 MB (heap), `decideCredentials` is 3 SOQL, and `Hrs_Shift_Not_Today` reads "This shift isn't today." IDN-001 sends through the core's `PW_MagicLinkEmailJob` (6 DML; 5 per 15 minutes and 10 a day per address, 30 per 15 minutes per network). `promoteNext` takes at most 50 shifts, so its callers chunk. Setup: the embed is a frame only, the logo is shared with the site, and `getSettingsSaveStatus` reads the deploy result from the error log. **The not-yours rule**: a portal op refuses a record outside the person's scope with Not_Found, Hrs_Not_Your_Shift, Ksk_Not_Here, or Validation, and keeps Not_Authorized for a failed session. Messaging: one-click Confirm, Cancel, and Unsubscribe links (a Cancel promotes the waitlist), conversation templates, `threadRef`, and new **MSG-011** for reminder links. Waiver templates store their scope in a staff-only field. `PW_Shift__c.PW_Role__c` is reparentable; HRS-003 flags long lines with `PW_Hrs_Flag_Longer_Than_Shift`; drop-in shifts answer `spotsLeft` null; ASG-008 ships the Contact quick action and a Portwood Contact layout. Households: the trigger runs inline, so ops that insert volunteer Contacts gain 4 SOQL and 2 DML, and new **PPL-004** removes household Accounts left empty. `PW_Scheduled_Job__mdt` is gone: `PW_JobCatalog` finds jobs through its interface. **In tooling**: `rest:` guest classes reach the guest permission set, public guest calls accept and ignore a `session` field, and conversation templates are checked. Only the conductor deploys generated permission sets. |
| A22 | Builder gaps from PRV-003, PPL-003, KSK-002, REC-001, MSG-002, MSG-003, SCR-001, and the PW_Guest deploy, plus duplicate sign-in labels | **In the contract, model, and on cards** (first part): a site guest cannot publish `PW_Provider_Request__e`, so `requestCheckout` only saves a Pending Payment with a Request ID, and new **PRV-013** sends it from the scheduled path of the flow `PW_Payment_Request_Publish` as the Automated Process user (checked first in a scratch org), with the hourly `PW_CheckoutRequestJob` as the fallback. Households are named by `PW_Household_Name` ("{0} Household", "Hogar {0}"). Publishing an event counts as DML: kiosk check-in and check-out are 2 DML, kiosk walk-in 5, and other `PW_Assignment_Changed__e` publishers rose to match. `score/reports/retention.yaml` names the retention reports. `evaluateAwards` is 4 DML (`PW_RecognitionAwardsSystem.markThanked`), `replyToVolunteer` 2 DML, and conversation templates ignore Email Opt Out. A one-click Cancel goes through `PW_AssignmentSystem.cancelAsSystem` (ASG-001) after the digest check, with a red team scenario. SCR-001 owns its split classes. New **IDN-011** removes the unused `PW_Login_Link` template and its labels. **In tooling**: a hand-built `rest:` class is granted only once its `.cls` file exists, so `PW_Guest` always deploys. **Second part**: new **GRP-011** adds `Groups.listGroups` and `Groups.getGroup` for GRP-004, which also picks people with `People.listPeople`, and a group's leader is optional; GRP-002 owns its split classes and no longer calls `assignPeople`; new **KSK-008** makes offline check-outs set hours like online ones; `replyToVolunteer` is 4 SOQL; and the test data factory gains a file builder and `user().insertMany(n)`. **Third part**: contracts may declare `providers:`, extension points named in a Portwood Settings field; the generator writes the interface `PW_DocumentProvider` (`renderPdf`) and the resolver `PW_DocumentProviders`, which throws `PW_Error_Rec_No_Document_Provider` when the setting is blank or wrong. REC-001, GRP-003, and IMP-002 call it before any DML, and new **PLT-009** builds the default `PW_PdfDocumentProvider` (Visualforce, no callout), which the Default settings record names. Not done, by choice: a generated object-access gate in staff controllers (item 48), and implied ownership of `<prefix>*.cls` files (item 53). **Fourth part**: a wizard with no mapping for a label key shows that key's own message (CON-004); Insights answers `canRebuildSnapshots` and a `reportId` for each report link (INS-002, INS-005); applications record Matched an Existing Person, and a Pick some answer is its choices joined by `;` (INT-002, INT-004). |
| A23 | Builder gaps from SCR-001, INC, HRS, IDN, WTL, and the open-ended shift, with a sharing audit | **In the contract, model, and on cards** (first part): staff could not change Private records someone else made, because they have no Modify All. Under option A, Modify All stays with admins (it would let coordinators and safety officers change every chapter's records, and cannot scope Chapter Coordinators); instead 23 more objects get the sharing reasons `PW_All_Staff__c` and, when they have a chapter, `PW_Chapter_Member__c`, and new **CHP-010** (screening and training), **CHP-011** (people and operations records), and **CHP-012** (setup records) share them through `shareChapterRecords`, reached by one-line triggers and `PW_SharingTriggerSupport` so no service has to call `queueSharing`. Two exceptions, with no new Modify All: Incidents and Messages are never shared (sharing would show every incident to every reporter, and every message to shift leads); `updateIncident`, MSG-002's inbox, and MSG-007's `stopSend` use system paths after a user-mode or describe check instead. Data Requests, Bulk Sends, and Kiosk Devices take the same checked system path, because sharing them would widen who reads them (see "A23 sharing audit" below). Screening: `enrollVolunteers` answers per person; a Background Check step is decided by whoever may edit Background Checks; a current Passed course enrollment completes a Training step; Screening Progress links the newest Approved application; `MyScreeningStep.actionKey` is the `ScreeningActionKey` enum; and the new `getClearanceAsSystem` serves portal paths (new **ELG-005**). `TemplatedSend.calendarInvite` attaches a calendar file (new **MSG-012**). **Second part**: drop-in shifts: `openEnded` on `ShiftPatternDraft`, `ShiftDraft`, `ShiftChange`, and `ShiftView`, and Open-Ended on Shift Pattern, copied to its shifts; an Open-Ended shift is never full (SHF-002, SHF-003, SHF-005, SHF-006, ASG-001, ASG-002, WTL-001). Incidents fill Location, and INC budgets count the `sendTemplated` they call; `getSatisfaction` answers Not_Authorized; survey invites are stamped only when sent and the job queues itself again. `formLink` and `inviteLink` carry single-use keys, so they are secret. Screening emails that need the portal address go from Queueables (`decideSteps` 6 SOQL). Internal `promoteNext` runs in system mode, because portal paths queue it as the site guest. ASG-008 owns the Shift record page `PW_Shift_Record_Page` (with `pwWaitlist`), and the roster links to the waitlist screen. New **SET-012** owns `getSettingsSaveStatus` and its log entry. |
| A24 | Builder gap from GRP-002: coordinators could not read `PW_Contact__r.AccountId` in user mode | **In the tooling and model**: the model generator treated `Contact.AccountId` as always visible, but orgs control it with field-level security, so no permission set granted it. It is now granted like any field: read for every persona that reads Contacts (`PW_Grants_All`). Only the admin gets edit, because the sample data loader works as a Portwood admin and puts Contacts in households. Coordinators and the other staff stay read-only: Contact sharing is Controlled by Parent, so moving a Contact to another Account changes who sees it, and Portwood sets the Account in system code (`assignHouseholds`). The demographics and Contact View All sets stay without it. Name, First Name, Last Name, and Owner stay off permission sets, because field-level security does not apply to them. SCR-002 lists `PW_ScreeningReferenceEmails` (the Queueable that sends the reference emails) and `PW_ScreeningReferenceAnswers`; SCR-001 already lists `PW_ScreeningClearedJob` (A23). |
| A25 | CHP-005's deploy test showed a Queueable keeps the state it had when it was enqueued, so later `queueSharing` calls lost their Ids; builder gaps from SHF-012, PRV-001, SHF-001, MSG-003, EVT-003, EVT-011, and MSG-002 | **In the contract and on cards**: `queueSharing` enqueues its own `PW_ChapterSharingQueue` run per call while `Limits.getQueueableJobs()` allows, so the second 200-row chunk of an import or a big save is shared in seconds, not at night; only with none left does it answer 0 for the nightly run, and a Queueable chain hands the Ids it could not queue to its next link. `PW_ChapterStaffSyncJob` follows the same rule (CHP-007), and the CHP-008 and CHP-010 bulk cases say so. SHF-012's bulk case is one program with 20 roles, since `saveProgramDraft` saves one program. `sendTestRequest` is 1 DML (`EventBus.publish` counts). `ProgramView.openSpots` counts upcoming shifts only and `hoursToDate` past Completed shifts. `applyOneClick` is 4 DML on the Cancel path. `cancelMyRegistration` enqueues `PW_EventWaitlistQueue` (EVT-011) to run `promoteEventWaitlists` for its event, and `PW_EventHoldJob` also fills free spots someone is waiting for, as a safety net. `replyToVolunteer` marks Inbound Messages Read through `PW_MessagingInboxSystem`. |
| A26 | `queueSharing` was built on CHP-005, not CHP-008; builder gaps from MIG-001 to MIG-004, IMP-002, and IMP-003; deploys by name failed on the portal bundle; SHF regression scripts still fixme | **In the contract, on cards, and in the docs**: CHP-005 now implements `queueSharing` and owns `PW_ChapterSharingQueue` and its bulk case, so the score matches what was built. New **MIG-006** (follows MIG-001) builds `getImportBatch` (rows done of the total) and `openStagedBatch` (a staged batch's preview; `PW_Error_Mig_Already_Run` once it ran), and checks MIG-001 against the 2 MB `FileInput` limit: a readable file of more than 5,000 rows answers the new `PW_Error_Mig_Too_Many_Rows`, and a 2 MB file of 5,000 rows must stage within budget. New **CON-006** (follows CON-004) gives the wizard engine an async `onNext` hook per step and a `publishLabelKey` per wizard. New **MIG-007** (follows MIG-003 and MIG-004) shows a running import's progress, names the move's main button Start, opens the staged move in the import wizard, and runs the 10-row trial in `onNext`. `getHoursTotals` takes an optional `range` and answers `rangeHours`, `rangeValueOfTime`, and `rangeShifts` (4 SOQL); new **HRS-014** (follows HRS-002) builds it, and new **IMP-008** (follows IMP-002) takes the impact report's hours from it (`getImpactReport` 10 SOQL for up to 200 volunteers). Decision D14: a single-screen form of fewer than 5 fields is a form, not a wizard, so IMP-003's metric form and Log impact stay forms. SHF-008 stays open until the SHF-001, SHF-002, and SHF-012 regression scripts are real tests. CONTRIBUTING.md says to deploy by path (`-d`). The catch-up cards MIG-005, CON-003, HRS-013, and IMP-006 cover the new cards. |
| A27 | Getting the impact report's hours through `getHoursTotals` cost 4 SOQL per 200 volunteers; builder helper splits (17:55) not on cards; KSK-003 offline check-out hours | **In the contract and on cards**: the hours rule lives in one helper, `PW_HoursTotalsAggregate` (HRS-014; inherited sharing, user mode), which adds up Approved hours on Completed Assignments and Approved Time Entries with aggregate GROUP BY queries, so the SOQL count stays the same whatever the number of people. New internal op `Hours.sumHours` (2 SOQL) exposes it to other services; `getHoursTotals`' range totals use it too. IMP-008 now consumes `sumHours`, and `getImpactReport` is 7 SOQL at any size. CHP-005 lists `PW_ChapterMembersJob{,Test}` and `PW_ChaptersSharingPlan`; EVT-003 lists the six `PW_EventRegistrationOnline*` helpers and `PW_EventOnlineTestKit`; REC-001 lists `PW_RecognitionAwards{Pass,Badges,Certificates,Milestones}`, `PW_RecognitionAwardsDoubles`, and `PW_RecognitionAwardsCertificatesTest`, and REC-005 (now after PLT-009) swaps its interim `System.Callable` for `PW_DocumentProviders.resolve()`. The KSK-003 gap (offline check-out hours with no daily cap or Hours Status) is already KSK-008 (A22). D14 stays the pointer to the form rule, which the design lead adds to the design standard. |
| A28 | Hours Status and the daily limit were worked out in three places, and an offline kiosk check-out could be refused after the person had gone home; DRQ-001 helper splits (17:55) not on the card | **In the contract, model, and on cards**: new **HRS-015** (follows HRS-002 and KSK-002) builds the shared helper `PW_HoursRules` (`hoursStatus`, `dailyLimit`, `hoursByPersonDay`, `fitsInDay`) and switches HRS-002's entry and KSK-002's check-out to it; HRS-014's `PW_HoursTotalsAggregate` takes from it which records are hours on which day, and KSK-008 depends on it. Decision D15: a kiosk never refuses a check-out, so `kioskCheckOut` and `syncOfflineActions` cap Hours at what fits and set Hours Status Pending, while `logHours` still refuses with `PW_Error_Hrs_Hours_Too_High`; `syncOfflineActions` is 5 SOQL and no longer lists that error. KSK-002 has a new scenario for the capped check-out, which HRS-015 writes. DRQ-001 lists `PW_DataRequests{MyDataSystem,Decisions,DecisionEmails,AnonymizeSystem}` and `PW_DataRequestsAnonymizeSystemTest`. HRS-013 covers HRS-015. |
| A29 | The daily limit refused a shift lead's check-out while a kiosk's was capped; PLT-007's check-in code read added a query to every Shift insert; nothing in code stopped another service sending urgent mail; builder gaps from CHP, GRP, and MSG | **In the contract, model, docs, and on cards**: D15 now covers every check-out: **HRS-015** also switches HRS-001's `PW_HoursRosterRules` (and its run and close-out) to `PW_HoursRules`, so `applyRosterActions`, `applyLedRosterActions`, `closeOutShift`, and `closeOutLedShift` cap Hours and set Hours Status Pending (5, 6, 6, and 7 SOQL), and KSK-008 caps a shift lead's offline replay; only typed-in hours are refused. New **PLT-010** (D16): `PW_ShiftDomain` reads nothing; a code is 12 random characters and the Unique field refuses a clash with `DUPLICATE_VALUE`, with no retry (built as 50f7ef08 on the PLT-007 branch). New **MSG-013** (D17, RT-18): `sendTemplated` refuses urgent templates with `PW_Error_Validation`; the static `PW_MessagingSendsService.sendUrgent` is their only path, and the custom Code Analyzer rule `PW_UrgentMailOnlyFromIdentity` fails a call outside `force-app/core/identity` (built on `MSG-001-urgent-only-identity`; the `code-analyzer.yml` change needs the maintainer's yes); IDN-008 switches to it and depends on MSG-013, and MSG-012 now follows MSG-013. New **CHP-013**: national staff, who see every chapter in `listChapters` (6 SOQL), are users with an org-wide staff group, the `PW_All_Staff` rule, not users who may delete Programs. Background Check and Expense Claim get the `PW_All_Staff__c` and `PW_Chapter_Member__c` sharing reasons PLT-002 left out (A14), and CHP-010 shares them. `recalculateSharing` with Chapters off does only the all-staff part and never answers `PW_Error_Feature_Off`. `PW_Error_Not_Found` answers 404, as the generated `PW_RestSupport` does, in three scenarios that said 400. Helper files: MSG-001 `PW_MessagingHiddenLinks` and `PW_MessagingSendsHiddenLinksTest`; MSG-007 `PW_MessagingBroadcastsSystem` (`stopHeld`) and `PW_MessagingInboxSystem` (`markInboundRead`) with their tests; GRP-001 `PW_GroupsGroups{Rules,Views,Plan}`; GRP-003 `PW_GroupsRequirements{Rules,Views,Letters}` (GRP-010 swaps its `System.Callable` letter provider after PLT-009); CHP-001 `PW_ChaptersCore{Views,Follows}`; CHP-007 `PW_ChaptersSharingMembers`; CHP-008 `PW_ChaptersSharingPeople`. PLT-003, MSG-008, and CHP-006 cover the new cards. |
| A30 | CHP-002 found that a plain `description:` with a comma inside a `{ }` field map was cut at the comma, so the rest became a stray key the generators never saw: 21 fields in 13 contract files lost text (two real limits among them: `listMyLedShifts.toDate` at most 31 days after `fromDate`, and `TeamDayRequestInput.latestDate` at most 365 days out), and `min`/`max` on 5 number fields were read by nothing | **In the contract and tooling**: every cut description is quoted whole, and `ChapterView.fillRate` and the mock generator's 0-to-1 sample (`sampleDecimal`) come from CHP-002 (176e2158) unchanged. The contract loader (`tools/generators/contracts/lib/model.ts`) now refuses a field map key other than `type`, `optional`, `maxLength`, `maxItems`, `min`, `max`, `format`, and `description`, so `npm run generate` fails on a cut description. `min` and `max` are now read, checked (numbers only, min not over max), and written into the generated Apex and TypeScript docs ("From 0 to 23."). `score/contracts/README.md` says to quote a description with a comma. |
| A31 | Security: Maps To Contact Field (`PW_Form_Question__c.PW_Maps_To_Field__c`) was free Text(80) that staff can edit on the record, so an answer could be pointed at any Contact field the service did not re-check | **In the model, contract, and on a card**: the field is a restricted picklist of the Intake contract's `ContactField` values (labels from the Contact fields), and `picklists: ContactField` ties the two so they can never drift. **INT-002** re-checks the list on the apply path and skips (and logs) any other value; new scenario "A question can map only to the Contact fields Portwood fills". Converting the deployed Text field to a picklist is a field type change: deploy it to a fresh scratch org, or clear any value outside the list first. **The rest of A31** (builder gaps): **MAT-008** adds `Matching.scoreForShifts` (up to 50 shifts and 400 people, 5 SOQL) and the weights MAT-001 chose are recorded in `scoreForShift`; **SWP-006** moves the wave and auto-fill jobs onto it (14 SOQL, 2 DML each; `requestCoverage` 12, `requestLedCoverage` 13) and sets claimLink and bookLink to `{portal}/#/shifts?shift=<Id>&on=<YYYY-MM-DD>`, which **ASG-015** opens on the sign-up page; **HRS-016** takes the roster switch out of HRS-015, which gains `PW_HoursRulesSystem`; **PLT-011** owns `PW_PortalAddress` (read once a transaction, built on MSG-011's branch); **PLT-012** (regression helpers: persona users, act as a named persona, portal sessions from a magic link, the rollup after the seed), which every catch-up card now depends on; **PLT-013** (Code Analyzer rule for a local named like a constant; needs the maintainer's approval of `code-analyzer.yml`); **POR-004** (portal help per route, help index, designRules, check:layout); **INS-008** and **CON-007** (the Console menu hides parts that are off); **PPL-005** (`People.findStaffUsers` for the supervisor and chapter lead pickers); **SHF-013** (`RoleSummary.kind`); **WVR-009** (staff open signed PDFs); **DRQ-006** (DRQ-001's anonymizing and label gaps). Contracts: `WaiverTemplateView.programIds`; `sendWaiverRequests` 7 SOQL; `recordExternalAcceptances` 2 DML and `flowUsers: [Admin, Coordinator]` (a new contract key: the generator grants an invocable action's class to those sets once the class exists); `recalculateSharing` raises `PW_Error_Feature_Off`; `CredentialView.name` optional. Helper files on MAT-001, SWP-002, WVR-001, WVR-002, SET-009, EVT-011, MSG-013, PLC-001, and GRP-009 (its record page); notes on SET-008, SET-010, TRN-002, SCR-001, INS-001 (and its IncidentsOpen scenario), CHP-005. The regression guide notes the scratch-org cap of 15 emails a day. |
| A32 | Red team of the provider area (`docs/security/m0-red-team.md` RT-19 to RT-29): 3 High (portal claims approved and re-priced; stipends paid twice through a Failed or deleted batch; forged provider request events), 7 Medium, 1 Low, and 3 functional slips | **In the model**: portal Read only on Expense Claim; Amount, receipt, Approved By, and Payout system-managed; Background Check consent, package, provider, and dates system-managed; Payout Batch and Payout read-only to people (no delete); no person has Create or Read on `PW_Provider_Request__e`, which gains Signature; new Outgoing Provider Request object (`PW_Provider_Outbox__c`); Amount Received on Payment; Approval Note and unique Covered Period on Payout Batch; Stipend Paid In (`PW_Payout__c`) on Assignment. **In the contract**: part Checkout becomes Requests; `publishCheckoutRequests` becomes `publishProviderRequests` (the only op that publishes; flow `PW_Provider_Request_Publish` runs it as the Automated Process user, and the hourly `PW_ProviderRequestJob` catches up); new `approvePayoutBatch`; amount, date, and mileage bounds; new `guards:` section (`PW_BackgroundCheckGuard`, `PW_ExpenseClaimGuard`), which the validator now reads; 4 new errors. **On cards**: PRV-013 rewritten (outbox, signer, flow, job); new PRV-014 (test requests, checkout, payment amounts), PRV-015 (checks guard, consent), PRV-016 (claims guard, mileage, receipts, rate limits, yearly limit), PRV-017 (payouts: `PW_Manage_Payouts`, Covered Period, approval, failed payouts), and PRV-018 (the Approve button and article `approve-a-payout-batch`); PRV-010 covers all five. Re-budgets: `submitMyExpenseClaim` 4/4, `decideExpenseClaims` 3/2, `buildPayoutBatch` 6/4, `recordPayoutResults` 3/5. All of it narrows access. |
| A33 | PRV-013's builder found that a record-triggered flow's scheduled path runs as the user who saved the record (API 67 and 54), so a guest's or coordinator's save could not publish `PW_Provider_Request__e`: the A32 outbox-plus-flow design did not work | **Weighed**: Change Data Capture on the outbox (no person needs any grant; about 16 seconds; costs one of the org's 5 default CDC entities and a packaged channel member), a contentless wake event with a platform-event trigger (no CDC entity, but every persona and the guest would need Create on that event), and a scheduled job or chained Queueable (runs as whoever scheduled it, so that person needs Create, and minutes of delay). The builder's probe showed the change-event trigger runs as the Automated Process user, which may publish with no permission set, and the signatures verify, so **Change Data Capture won**. **In the score**: PRV-013 swaps the flow and its action for `PW_ProviderOutboxChangeTrigger` and `PW_ProviderOutboxChangeHandler`, plus the `ChangeEvents` channel member; `publishProviderRequests` is internal; new `retryProviderRequests`, which the hourly `PW_ProviderRequestJob` calls to touch requests still unsent after 15 minutes (Send Attempts, stops at 5) so their change event fires again; the job never publishes. The README's Install section records the CDC entity; there is no AppExchange listing text yet, so that paragraph is the one to copy into it. |
| A34 | PRV-013's builder found that with all 5 Change Data Capture entities in use, deploying the channel member fails ("exceeded the maximum number of unique Change Data Capture selected entities"), so shipping it would fail the whole install or upgrade | **The conductor's call, in the score**: the channel member moves to `force-app/scratch-only`, which `sfdx-project.json` lists with no package (PRV-013 adds both; PLT-012's runner deploys it), and a repository check keeps channel members out of the package folders. New **SET-013** (the `ProviderRequests` setup step: not done when a slot is active and a request is still unsent after its first retry; no callouts; `getSetupStatus` 8 SOQL, `verifySetupStep` 4) and **SET-014** (the wizard step and its article `turn-on-sending-to-providers`). `retryProviderRequests` now keeps trying every hour until a request is sent (it logs the fifth attempt once), so requests saved before Change Data Capture is on still go out. README Install and RT-21 say the admin adds the object. |
| A35 | GRP-011 is live, and listGroups' 2001-row budget does not count the member rows it reads to add up hoursThisYear; A22 made the group leader optional, but GRP-001's saveGroup still refuses a missing one; the seed left Acme Logistics Team's leader out of its members, showed 0 group hours, and put no one in the corporate partner accounts; PLT-004's `test:lwc` needs two packages in every worktree | **In the score**: a group-level roll-up, not a bigger budget (2000 groups of 25 would pass the 50,000-row limit): new field `PW_Volunteer_Group__c.PW_Hours_This_Year__c`, new op `Groups.recalculateGroupHours` (part Rollup, 2 SOQL, 1 DML, 10,000 rows) and the nightly 02:00 `PW_GroupHoursRollupJob`, after the 01:00 Contact roll-up. **GRP-012** builds them and switches GRP-011's list and group to read the field. **GRP-013** lets saveGroup save a group with no leader. **SET-015** makes `npm run seed` put each leader in their group, give each Corporate Partner 3 to 5 employees (as the design lead did by hand for Kestrel Printing), and run both roll-ups after the load; **SET-016** does the same in the Apex loader. GRP-010 and SET-006 cover the new cards. `CONTRIBUTING.md` says worktrees share one install, with PLT-004's packages as the example. |
| A36 | The GRP-009 builder found that Aura fills custom Apex parameters only through property setters, and every generated DTO had plain fields, so each DTO an LWC or Flow screen sends reached Apex empty; the members card could not take a saved member out and showed only the people just added; INT-001 and INT-002 went live with intake gaps (unlabeled matchReason keys and apply.received, paper matching in user mode, one-application moves, Do Not Place approvals, an unused Auto-Approve setting, and INT-002's regression script still fixme) | **The generator** writes `{ get; set; }` on DTOs sent to `@AuraEnabled` methods and the types nested in them (ten DTOs), and writes `PW_AuraInputDtosTest` to cover them; `npm run test:contracts` fails if one loses its setters. **PLT-014** (catch-up) deploys and checks them. GRP-009 owns `PW_GroupMembersCardTest` and lists the whole group from `Groups.getGroup` (now callable from LWCs); **GRP-014** builds `Groups.removeMembers` in a new Roster part and **GRP-015** adds Take out to the card. Intake: `matchReason` is the enum `MatchReason` (email, phone, name), labeled by INT-004; INT-005 labels `apply.received`. **The paper match is a decision**: it runs in system mode, like the public form, so a coordinator who cannot open a person never makes them a second Contact, and the answer masks that person (`contactHidden`, blank name, no hidden duplicates); deciding stays in user mode. **INT-008** builds that, refuses approving a Do Not Place person (`PW_Error_Int_Do_Not_Place`, no email), and refuses a move of more than one application. **INT-009** approves Auto-Approve forms from a trigger on `PW_Application_Submitted__e` (new op `autoApproveApplications`, part AutoApprove). **INT-010** catches up INT-002 now, its regression script included; INT-007 covers the rest. The GRP-013 builder showed `Groups.addMembers` takes 4 DML when it adds new people (Contact, household Account from `PW_ContactTrigger`, Contact move, Group Member), so its budget is now 8 SOQL and 4 DML, the household step counted as in `addMyGroupMembers` (A21); a sweep of every other operation that inserts Contacts (intake, import, registration, walk-ins, kiosk, the group leader's adds) found each already counts the step. |
| A37 | SWP-006 (live) found that Messaging takes at most 200 sends a call, so it sizes its batches to fit; `runAutoFill`'s contract said it answers emails queued while its scenario said shifts offered; auto-fill offered shifts the portal hides; and MAT-008's change to a live interface left other cards' test classes invalid in the preview org | The swaps contract now says each wave and auto-fill batch holds at most the smaller of 50 and 200 divided by People per Coverage Round shifts, and a shift whose wave would pass 200 waits for the next run; `runAutoFill` answers the number of shifts offered, as built. **Decided:** auto-fill offers only shifts the portal shows a signed-in volunteer (program and role Show on Portal, not Invite Only), because a hidden shift is hidden on purpose and its link would not open it; coverage waves, which a coordinator asks for, are unchanged. **SWP-007** (follows SWP-002 and SWP-006) builds the filter and pins the 200-send cap in tests; SWP-005 covers it. A new deploy rule above: a card that changes a live interface also deploys the other cards' test classes that use it. |
| A38 | The PRV-015 builder found that the guard triggers break `npm run seed --reset` (the loader saves sampled statuses with triggers off, and the guards ignore that setting on purpose); that nothing records a signed Authorization Form on a check, so a check waits at Consent Needed for ever; that ASG-015's card said the shift link works for anyone, while `#/shifts` stays signed-in; and SWP-007 was built wider than its card (the Active check, the shift's own Invite Only, Volunteers Only) | **SET-017** (after SET-015 and PLT-012) adds the scratch-only Apex REST class `PW_SeedGuardedRecords` under `force-app/scratch-only`, never packaged: it turns `PW_ProviderSlotsGuard` on and saves the seed's Background Checks and Expense Claims, refusing a user without Modify All Data and any object without a guard; `load.ts` sends those chunks to it. The guard summaries now say there is no public hook: only the services, the packaged loader (SET-016, which turns the guard on itself), and that class turn it on. **Decided:** the signed form travels with the check's Id. A new setting, Background Check Form (`PW_Check_Form_Series__c`, default `background-check-authorization`), names the waiver series; `listWaiversToSign` lists one form per check at Consent Needed with `backgroundCheckId` and `checkPackage`; `signWaiver` with `backgroundCheckId` calls the new `ProviderSlots.recordCheckConsent`, which sets Authorization Form and Authorized On with the guard on. Staff (or Screening) request the check again to order it, as the PRV-015 scenario says, so no provider is paid without a staff action. **PRV-020**, **WVR-010**, and **WVR-011** (the portal page and the article `sign-a-background-check-form`); the consent email links to `{{site}}/#/waivers`. ASG-015 now says the link waits through Sign in; SWP-007 takes the builder's wider filter and `PW_AutoFillJob.cls`, so the job's start query filters too. |
| A39 | The INT-009 builder found that `PW_Application_Submitted__e` grants only Read, so the publish from the Apply page (the guest) and from paper applications (a coordinator) was refused and its result ignored: the event never fired and auto-approve never ran. A read of the built code showed the follow-up would also stop as the Automated Process user: `enrollVolunteers` checks the running user can create Screening Progress and works in user mode, `issueWelcomeLinks` reads Contacts in user mode, a failed follow-up left the application Approved with nothing sent, and the welcome email's sign-in link used the plain merge name `link`, so it was stored in the Message and could wait for quiet hours (RT-18). Separately, the generated factory's Chapter Staff builder repeated the Chapter and Staff Member pair, failing `PW_TestDataFactoryTest` in the preview org | **Decided:** one outbox for everything no person may publish. The Outgoing Provider Request object gets **Kind** (Provider Request or Application Submitted), and the same Change Data Capture trigger publishes the event as the Automated Process user, so the org spends one CDC entity, the guest gets nothing new, and no one holds Create on a Portwood event. **PRV-019** builds `publishOutboxEvents` and `PW_OutboxEvents`; **INT-011** saves the rows, adds a savepoint per chunk, `PW_Error_Int_Not_Auto_Approve` for the skip, `PW_Error_Int_No_Sender` while Sender Address is blank, and the secret `loginLink`; **SCR-008** adds `Screening.enrollApprovedVolunteers` (system mode, for Intake's approvals); **IDN-012** reads Contacts in system mode in `issueWelcomeLinks`. `sendTemplated` already works in system mode; mail sent as the Automated Process user goes from Sender Address. The Provider requests setup step and the README now apply to every org. `PW_Assignment_Changed__e` and `PW_Waiver_Accepted__e` have the same Read-only grant and nothing subscribes to them; their descriptions say a feature that needs them must go through the outbox first. The factory generator now gives Chapter Staff its own Chapter per record; **PLT-014** deploys it. |
| A40 | PLT-012 found no seam that lets a script catch the sign-in email, so `requestSignIn` was never exercised; `personas.test.ts` ran under no npm script; GRP-015 (live) left the Person picker holding the last pick, an intro line that speaks only of adding, and 8 labels whose Spanish no card deployed; its article's first picture can't show the Salesforce header; PRV-015's guard failed every test that built a Background Check past Consent Needed; and the model generator gave admin Create on any event the score left admin out of | **MSG-014** (Messaging owns it, because every Portwood email should leave one way): `PW_EmailOutlet` is the only caller of `Messaging.sendEmail`, and in a scratch org only, with the scratch-only `PW_ScratchMailbox` switched on, it saves mail for the scripts instead of sending it; `portalSession` then signs in through the real `requestSignIn`. `npm run test:regression-tools` also runs `tests/regression/lib/*.test.ts`. **GRP-016** clears the picker after a save, rewrites the intro, and deploys and checks the Spanish. The how-to template, the article skill, and the docs lint say a picture may show a step's result when its action happens in the cropped-out header. The factory turns `PW_ProviderSlotsGuard` on around inserts of guarded objects once the guard class is in the repository (its classes are @IsTest, so no public hook; PLT-014 deploys it). Events give admin nothing by default: Application Submitted, Assignment Changed, and Waiver Accepted grant Read only, Provider Request nothing, and only the error log event grants Create (RT-05); `events.test.ts` fails on any other Create. |
| A42 | The All Staff answer (A40) found two real widenings from PLT-002: a share never gives more than a persona's object access, so shift leads (Read on Placement, no View All) would read every Placement with no chapter, and event staff (Read/Edit on Team Day Request) would read and edit every request; a chapter's group did the same inside the chapter | The narrow option, while the maintainer decides: the model gives shift leads nothing on Placement and event staff nothing on Team Day Request. No Portwood screen used either grant (the Placements and Groups services serve admins, coordinators, and Chapter Coordinators), and Placements are not on shifts and events name no staff, so there is no own row to keep and no Apex share or scoped query. `tools/generators/model/staff-reach.test.ts` pins the two pairs and fails if any shared Private object gives a staff persona Read without View All. **PLT-015** deploys the regenerated permission sets, proves it in a scratch org (PW_StaffReachTest), and fixes the model README. No live card's tests change. Reverting is two model lines. |
| A43 | A42 left a shift lead named as a Placement's Staff Supervisor unable to open it, and PLC-001's weekly email links them to a no-access page | **PLC-006** shares each Placement Read with its Staff Supervisor (Apex sharing reason `PW_Supervisor__c`, kept in step by a Placement trigger in system mode). Giving shift leads Read back would also let every All Staff or chapter share show them the Placement, since a group's share reaches each member, so the card adds a restriction rule (only Placements whose Staff Supervisor is the user, for holders of `PW_Supervised_Placements_Only`) after a packaging probe. The reason is in the model now and grants nothing; shift leads' Read and the custom permission wait for the maintainer's yes, and `staff-reach.test.ts` allows that Read only while the reason, the permission, and the rule are all in the repository. |
| A41 | The INT-010 catch-up red team (`docs/security/m0-red-team.md` RT-30 to RT-38): duplicate rules lose public applications and the 500 reveals a near match (High); any file type and a file on any question are taken; 1,000 namesakes cut off the email match; known and unknown emails do different DML; limits are counted before the form check and ignore plus-addressing; the form clock comes from the page; coordinators can't see public-form applicants. The SET-015 builder found a fresh build fails: Console and portal tests broke on A31's DTO changes, live services lack operations their regenerated interfaces declare, `force-app/scratch-only` was on PRV-013's branch only, and the seed made Acme Logistics a School group | **INT-012** (allowSave and Possible Duplicate; a Block rule links to the matched person; the email match first), **INT-013** (`PW_FileTypes` by first bytes; files only on File questions), **INT-014** (the household step moves to the follow-up so both paths do the same work; new applicants get an owner and Chapters sharing), **INT-015** (limit order, plus-addressing, an application already waiting), **INT-016** (a server-made `formStamp`, additive on `getPublicForm` and `submitApplication`); INT-007 covers them. RT-35 and RT-36 were fixed by INT-008. **IDN-013** probes whether `PW_SourceNetwork` sees each visitor's address behind the Experience site (IDN-007 covers it). **PLT-017** fills the four operations no card in flight builds (People.findStaffUsers, Hours.getHoursTotals with a range, Hours.sumHours, Import.getImportBatch and openStagedBatch) with stand-ins; PPL-005, HRS-014, and MIG-006 follow it; PLT-003 covers it. `npm run contracts:gaps` lists live services that lack an interface method. `sfdx-project.json` lists `force-app/scratch-only` (never packaged; README says so). The seed's group types now go with the names, so Acme Logistics Team is the Company Team. The test fixes for A31 belong on m1/integration (the screens are not on this branch). Lesson: a DTO field added to a live operation is optional, and a change to a live operation's inputs comes with a stand-in card. The factory's `unguarded()` (bd667b54) lets the PRV-015 and PRV-016 guard tests save one record by hand. |
| A44 | The INT-011 probe as the Automated Process user found mail going from the Salesforce default: only the held-send path reads Sender Address, so sign-in email and staff replies never did, and a stale Sender Address fell back with no trace. A send that fails in `PW_HeldSendJob` after the handler commits had no log for refused rows and nothing for an error in the job itself. The conductor ruled on INT-012 that public applications link by email only | **MSG-015** (after MSG-014) moves the sender into `PW_EmailOutlet`, so every Portwood email goes from Sender Address. Blank means the Salesforce default, and auto-approve keeps waiting for a Sender Address (A39). A stale address still sends and logs one warning a day. It first probes that the site guest and the Automated Process user can send from it. A release with refusals logs once (count and status codes), and a Transaction Finalizer marks the job's Messages Failed if it errors. MSG-008 covers it. The intake contract and INT-002 say email only links, and name and phone only flag Possible Duplicate; the Block duplicate rule case (INT-012) is the one exception, since Applicant is required. `autoApproveApplications` answers the new key `PW_Error_Int_Possible_Duplicate` for a flagged application. |
| A45 | A plain Code Analyzer scan flagged two generated classes over PMD's class complexity level (40): `PW_TestDataFactoryEngine` (42, after `unguarded()`) and `PW_ProviderSlotsContractTest` (45). The PRV-018 builder found the Console could not find or read a payout batch, and PRV-018's article and scenarios used `#/providers/stipends` while PRV-007 built `/stipends` | The engine's parent and row work moves to a generated helper, `PW_TestDataFactoryParents` (26 and 19). It saves nothing itself, so the factory-only rule still names only the two classes that insert. A contract's staff test splits into one class per part when one class would pass the level. `tools/generators/model/complexity.ts` estimates PMD's total (it matches the two reported numbers), and `complexity.test.ts` keeps every generated class at 39 or under. **PRV-021** builds `listPayoutBatches` and `getPayoutBatch` (200 payouts a page by Id, a filter for the held ones, canManage) in a new part, Batches, so the live Stipends service gains no methods and fresh builds still compile. They read in user mode, gated on Read on Payout Batch. PRV-018 consumes them and depends on PRV-021. Routes stay under `/stipends`: PRV-018 adds `/stipends/batches` and approves on `/stipends/batch/:batchId`; its article, scenario, and regression skeletons now use them. PRV-010 covers PRV-021. |
| A46 | The GRP-010 catch-up red team of groups (`docs/security/m0-red-team.md` RT-39 to RT-44): a portal leader could make a Contact with a volunteer's email and take over their sign-in (High); a minor leader became a guardian (High); outside Ids answered 401 and revealed they exist; no limits on made people or members; no birthdate skipped the child rules; a portal leader could add a Leader. PRV-021 found that a user-mode query answers a lookup's parent name for a parent the caller cannot open (RT-45). The maintainer chose "Only their own" on the staff sharing card. GRP-010's functional findings (the leader's member type, Met, the gone request, the Team days menu, the missing record pages, persona sign-in, and exchangeLink's limit in a full run) | **GRP-017** (used emails refused, 5 a day; adult-only guardian; Not Found everywhere), **GRP-018** (birthdate, Member or Minor only, 10 making calls a day, 200 members answered, the leader's member type), **GRP-019** (worked-out status, Not Found), **GRP-020** (the group and company record pages), **IDN-014** (sign-in picks the Contact made first), **PLT-018** (persona sign-in with no password prompt; a scratch-only reset of the rate-limit buckets), and **PLT-019** (`PW_ReadableRecords`, with the template `docs/security/templates/rt-lookup-parent-fields.md`). Each area's catch-up applies RT-45 to the fields the sweep lists and depends on PLT-019; the rule is in SECURITY.md and `score/contracts/README.md`. Shift leads now hold Read on Placement with the custom permission `PW_Supervised_Placements_Only` and the restriction rule `PW_Placement_Supervised_Only`, both generated from `score/model/permission-sets.yaml`, so `staff-reach.test.ts`'s exception is live. PLC-006's probe needs no package version (Salesforce Help, Restriction Rule Considerations: an unlocked package can move restriction rules); it proves the rule in a scratch org first, and the fallback stays named. Event staff keep no Team Day Request access until Events name their staff. Team days sit under Events. Code Analyzer on integration: the two approved scanner changes are on this branch; the generated contract text no longer names the urgent-send call; the generators fix CPD in the split contract tests, the provider resolver test's ApexDoc and runAs, and the factory's long parameter list; `npm run scan` stops when a UI bundle's build is older than its sources; SWP-005, PRV-010, HRS-013, IMP-006, EVT-008, SHF-008, INC-007, and POR-003 own the rest. GRP-010's GRP-001 and GRP-003 skeletons here still say Not_Authorized/400; its filled scripts replace them, and its GRP-005 UI script must open Events. |
| A47 | The maintainer approved `PW_GuestCalendarFeedResource` on PW_Guest if the key is unguessable, per volunteer, and revocable, with red-team tests; the key was HMAC(Contact Id, pepper), and msg.feature required the same feedUrl on every ask (RT-46) | The builder's proposal, as is. `getMyCalendarFeed` only reads (feedOn, createdOn, feedUrl null); **newMyCalendarFeed** makes 32 random bytes (base64url, 43 characters), stores only the SHA-256 and Calendar Feed Made On (new Contact field, apexOnly), and shows the link once; **turnOffMyCalendarFeed** clears both. The feed checks the key's shape before any query, answers one 404 for a bad, unknown, old, or turned-off key and for an Inactive or Do Not Place volunteer, counts every 404 toward 20 an hour from one network, and writes only UID, times, shift name, and location. MSG-003 owns the service, `PW_RedTeamCalendarFeedTest`, and `scripts/migrations/a47-clear-old-calendar-feeds.apex`; ASG-005 owns Add to my calendar, Get a new link, and Turn off, with their labels. **Migration:** once the new code is live, clear Calendar Feed Digest on every Contact whose Calendar Feed Made On is blank (those digests came from the old scheme); the conductor runs it in pwv-preview first. **Done in pwv-preview (2026-12-14):** the migration printed "cleared: 0, remaining: 0", since no digest from the old scheme existed there. PW_Guest got class access to `PW_GuestCalendarFeedResource` only, and an unknown key answers 404 through the site. |
| A48 | INT-016's formStamp key needs a stored secret made on first use, in a setting no permission set grants, and the score had none | A protected hierarchy custom setting, **PW_Intake_Setting__c**, with **PW_Form_Stamp_Key__c** (Text(64)), in `score/model/intake.yaml`, the same shape as `PW_Identity_Setting__c.PW_Pepper__c`. The generated permission sets grant nothing on it, and `tools/generators/model/secret-settings.test.ts` pins that for both secrets. It is on INT-016's files (generator output: change the score, never the XML). |
| A49 | MSG-015 in pwv-preview: `PW_JobCatalogTest` failed (One Portwood job is stopped: Expected 1, Actual 2) because Apex tests see the org's real scheduled jobs, and it had no owner; msg.feature's every-email scenario said auto-approve waits for a Sender Address, but no MSG-015 file holds auto-approve code; the first `getPublicForm` and `requestSignIn` in an org make a stored key (1 DML) that their texts did not mention | New card **PLT-020**: `PW_JobCatalog` gets a `@TestVisible` job-name prefix for tests, so a test's jobs never see, collide with, or stop real `Portwood: ` jobs, with every assertion as strict as before; PLT-003 covers it. The auto-approve clause leaves MSG-015's scenario; INT-011's two scenarios already prove the welcome email's sender and the wait, and INT-011 now depends on MSG-015. Both contract texts note the once-per-org DML; their budgets still count normal calls (0 and 6 DML). |
| A50 | A scheduled `PW_ChapterSharingJob` in pwv-preview stopped IDN-014's deploy of `PW_IdentitySystem` (This schedulable class has jobs pending or in progress): Salesforce will not deploy a class a scheduled class depends on at compile time, even through other classes. In a customer org that would block every upgrade while the nightly jobs are scheduled. 22 jobs were Schedulable, and `PW_CoverageWaveJob` also schedules itself with `System.scheduleBatch` | The rule is in `docs/build/job-catalog.md`. One Schedulable class, `PW_ScheduledWork`, is built with a job class name and starts the job through `Type.forName`. Every job implements `PW_ScheduledJob` (`cronExpression()`, `start()`), and neither class names other Portwood code. This differs from a thin wrapper per job that names `PW_JobCatalog`: that would hold the catalog and its references, and 22 wrappers that could never change. **PLT-021** builds the runner, moves the catalog to it, and converts `PW_IdentityCleanupJob`. Until CON-005 the runner also runs a job not yet converted through its `execute()`, so every job scheduled through the catalog is safe once PLT-021 merges. **PLT-022** adds a scan check (no Schedulable but the runner, the runner names only its interface, no `System.schedule` outside the catalog), with a fixed list of the 22 jobs. Each area's catch-up converts its jobs and now depends on PLT-021. PPL-004 builds its job this way. CON-005 removes the list and the old path. |
| A51 | pwv-preview refused `PW_Form_Question__c.PW_Maps_To_Field__c` as a Picklist. The Gate 0 baseline deploy (2026-12-13 14:14 UTC, before A31's restricted picklist) made it Text(80), and Salesforce will not change the type of a field that Apex references (28 classes there). The conductor also asked whether every contract operation that is ahead of m1/integration has a card | The picklist is intended (A31: no screen or API call can point an answer at another Contact field). The conductor chose not to run the destructive fix (the field and the 28 classes, then a redeploy) mid-build: the picklist reaches an org at the next fresh pwv-preview built from integration, once PLT-017 makes integration compile. Until then pwv-preview keeps Text(80), with no values in it, and a deploy there leaves that one field out. `npm run contracts:gaps` on m1/integration lists 12 missing methods. Seven are built on branches waiting to merge (ASG-014, MSG-003, PRV-017, SET-011, SET-012, TRN-007). Five wait for PLT-017's stand-ins and then HRS-014, MIG-006, and PPL-005, none started. PLT-017 now names MSG-003's two A47 operations. |
| A52 | PLC-006 found that `UserRecordAccess.HasReadAccess` is true for a record a restriction rule hides, and `PW_IncidentsSafetySelector.readable` (INC-001) uses it. ASG-005's branch predates A47. GRP-018's builder found that addMyGroupMembers answers the sign-in error PW_Error_Idn_Email_Taken, and that getMyGroup's hoursThisYear adds up only the 200 members it answers | SECURITY.md, RT-45, the RT-45 template, and the contracts README say never to use `UserRecordAccess` for a readability check: use `PW_ReadableRecords` or a user-mode query. PLT-022's scan check also fails a `UserRecordAccess` query or `HasReadAccess` outside tests. `HasEditAccess` on a row a user-mode query returned stays allowed, since the row proves the user can read it. INC-001 moves readable to user-mode queries, and INC-007 moves it to `PW_ReadableRecords`. PLT-003's PLT-019 tests add a Placement the restriction rule hides. ASG-005 is reworked on its branch to the A47 flow. New label **PW_Error_Grp_Email_Taken** (English and Spanish) for addMyGroupMembers only, and getMyGroup answers the group's Hours This Year rollup field, as listGroups and getGroup do (the field covers every member, and no query is added). Both are on GRP-018, which now also lists the PortalRules and PortalReads classes its builder made. |
| A53 | MSG-003 measured newMyCalendarFeed at 3 SOQL: `PW_PortalAddress.baseUrl` reads 2 to build feedUrl. The root `.prettierrc` parsed `*.apex` as a class, so the anonymous migration script (`scripts/migrations/a47-clear-old-calendar-feeds.apex`) failed format:check. The conductor asked whether GRP-007 hard-codes the identity error key | The budget is 1 SOQL plus baseUrl's 2, as Screening counts it. Caching the address across transactions would need Platform Cache, which is too much for one link. `.prettierrc` now parses every `*.apex` file with `apex-anonymous` (the only `.apex` files are anonymous scripts). GRP-007 is not built yet. The generated portal catalog already maps PW_Error_Grp_Email_Taken to its label, and GRP-007's tests now check that message. If GRP-007 copies MyProfileScreen's pattern of matching the error key to put it on the email field, it must match the group key. ASG-005's card now uses the label names its builder chose, under `mySchedule.calendar.*`. |
| A54 | PLC-006 in pwv-preview: Placements saved before its trigger existed, with a supervisor other than the owner, have no Supervisor share. PLT-017's import stand-ins sit in `PW_ImportSheetsStandIns`, which `PW_ImportSheetsService` extends; `npm run contracts:gaps` now follows extends but reads no test class, and two test doubles (`PW_SetupWizardServiceTest.FakeSharing`, `PW_RecordPayoutActionTest.GroupCounter`) lacked new operations. PLT-021 proved `PW_ScheduledWork` and `PW_ScheduledJob` cannot be deployed while a job is scheduled through them. The Console designRules test failed on m1/preview (stipends.ts pointed past the approve article's 3 steps). MSG-011's tests read in user mode as the org's own user, who holds no PW_Admin in a fresh org | New card **PLC-007**: `PW_PlacementSharingRecalcJob`, a batch that rebuilds the PW_Supervisor__c shares by PLC-006's rules, linked as Placement's Apex sharing recalculation through the model (after a scratch-org probe of the link and its packaging), so an admin can click Recalculate; PLC-005 covers it. Once it merges, the conductor runs it once in pwv-preview: `Database.executeBatch(new PW_PlacementSharingRecalcJob(), 200)`. MIG-006 builds both import operations in the service, drops the extends, and deletes `PW_ImportSheetsStandIns`; PLT-017 owns the class, `gaps.ts`, and `gaps.test.ts`, and its done check is a fresh deploy of core plus portal, since core's tests name `PW_Guest*Resource` classes. SET-011 and PRV-017 each test that their double implements the whole interface, and the contracts README (step 6) says the card that adds an operation adds it to every double. `docs/build/job-catalog.md` gains Changing the runner (stop every job, deploy, schedule them again); CON-005's change to `PW_ScheduledWork` follows it and its merge note says so. PRV-018's card names the designRules check; its branch already moved the approve article's slug to `approveHelp.ts` (bbd6de88, in m1/preview). MSG-011's tests run as a factory user who holds PW_Admin, and PLT-018 (3) assigns admin access in `scripts/ci/apex-tests.ts` before any Apex test runs, through a helper shared with `regression.ts` |
| A55 | PRV-010's builder found that listBackgroundChecks and listExpenseClaims need 2 SOQL for RT-45: `PW_ReadableRecords`' user-mode Contact check is a second query, and a subquery rooted at Contact cannot replace it, because it drops the rows that must come back with a blank name. `exportPayoutCsv` writes `PW_Contact__r.Name` into the CSV, the exposure PRV-021 fixed on the batch screen | The contracts README (step 4) makes it a rule: an operation that shows a lookup's name adds 1 SOQL per parent object type for the check, and the Id rows count toward a rows budget. Every operation an RT-45 list names now has that in its contract budget (48 operations; the summaries name the parent types): for example listIncidents 2 to 5 (Event, Shift, Contact), listPlacements 3 to 5 (Contact, Role), listSwapsForApproval 2 to 4 (Contact, Shift). listGroups, listReviewQueue, and listReachedMilestones also double their rows budgets. Two keep their budgets: `exportPayoutCsv` stays at 2, because it reads the batch and its payouts in one query today, and `submitPaperApplication` stays at 13, because A36 already counted its check. PRV-010's RT-45 list adds `exportPayoutCsv`. Card lines that state these budgets match, and the RT-45 line on each catch-up card says the budgets count the check |
| A56 | The conductor's scratch-org probe: with one job scheduled through `PW_ScheduledWork`, a deploy of `PW_ScheduledWork` and `PW_ScheduledJob` is refused even when both are byte-for-byte unchanged, or only a comment changed (This schedulable class has jobs pending or in progress). With `DeploymentSettings.doesSkipAsyncApexValidation` on, the deploy goes through, the CronTrigger keeps its Id, and a job scheduled before still runs cleanly. Package upgrades are not known yet; the conductor asked the maintainer for a yes to test them with beta versions in scratch orgs. The planner also found that no operation or screen schedules the catalog's jobs, so in a customer org no job would ever run | `docs/build/job-catalog.md` now has Deploying while jobs are scheduled: a deploy that includes either class needs stop, deploy, schedule again, or the Deployment Settings bypass, which is never turned on in pwv-preview or any org that is not a scratch org without the maintainer's yes. The fast lane's changed-files deploy is affected only when one of the two changed; `--deploy-all` always is. Both upgrade answers are planned: a new Jobs part in `score/contracts/setup.yaml` (listScheduledJobs, scheduleJob, stopAllJobs) built by new card **SET-018** on `PW_JobCatalog`, and new card **SET-019**, the Console's Scheduled jobs page with Turn on all, Stop all for an upgrade, and Turn them back on, whose article (run-portwood-scheduled-jobs) tells admins to stop the jobs before an upgrade, or use the bypass, only if the probe shows upgrades are refused; otherwise it covers uninstall. SET-006 covers both. CON-005 points to the new section |
| A57 | The calendar link newMyCalendarFeed handed out (`PW_PortalAddress.baseUrl()` + `/services/apexrest/portwood/v1/calendar/<key>.ics`) reached the site's HTML page (200 text/html). The site serves Apex REST only under its API path (`<site>/sf/api/services/apexrest/...`), which the page reads from `SFDC_ENV.apiPath` (`siteApiPath()` in the portal's generated `fetchTransport.ts`) and Apex cannot read | The builder's Option A. `CalendarFeedLink` carries `feedPath` (`/services/apexrest/portwood/v1/calendar/<43 base64url>.ics`, only in newMyCalendarFeed's answer); `feedUrl` stays in the contract, never filled, until MSG-003 and ASG-005 have merged, because live code on m1/integration names it, and then the planner removes it. newMyCalendarFeed reads no `PW_PortalAddress.baseUrl()`, so its budget is 1 SOQL again (A53's 2 more are gone). The contract generator now exports `siteApiPath()` from the portal's `fetchTransport.ts`, and ASG-005's page builds `location.origin + siteApiPath() + feedPath`, with a Vitest test that the link starts with the origin and then `SFDC_ENV.apiPath`. msg.feature has a new MSG-003 scenario (the link answers text/calendar through the real site, and the path without the API path never serves feed data), and asg.feature's ASG-005 scenario checks the same. Owners: MSG-003 (service and tests) and ASG-005 (page). **Other site links built in Apex** (m1/preview and open branches): the only other REST address is the embed snippet's Script branch in `PW_SetupSettingsService` (`OPEN_SHIFTS_PATH`), which no call reaches because EmbedKind is Frame only (A21); SET-006 removes it. Every other link points at a portal page and is fine: MSG-011's one-click links (`/#/one-click/<key>`), magic links (`/sign-in#link=...`), email change (`/confirm-email`), PRV links (`/#/waivers`, `/#/tickets`, `/#/events`), and the schedule, hours, apply, messages, training, events, kiosk (`/kiosk#<key>`), surveys, and reference links. Those pages call REST through `fetchTransport.ts`, which adds the API path |
| A58 | A file the site guest inserts belongs to the site's default owner at once, so reading its ContentVersion back answers no rows, even `WITH SYSTEM_MODE` in a `without sharing` class, and renaming it fails with INSUFFICIENT_ACCESS. It lost every Apply submission with a file (INT-013) and made every portal expense claim with a receipt answer 500 (PRV-016). Apex tests missed both, because they run as a user who owns the file. The INT-013 builder also asked whether staff should see lost applications, since the guest still gets the thank-you. And PRV-002 and PRV-009 cannot run on a fresh seed, which has no background-check consent | **The rule** is step 9 of `.claude/skills/write-a-guest-safe-endpoint/SKILL.md`, with a line in `SECURITY.md`: guest code never queries or updates a ContentVersion or ContentDocument, whoever saved it; it sets the Title at insert, takes the ContentDocumentId from ContentDocumentLink, keeps what later pages show on the parent record, and every guest file path and download link gets a regression step through the real site. **The sweep** of guest-reachable file paths, each with a fix line and a new real-site scenario on its owning card: INT-013 (submitApplication reads the versions back; a link query takes its place, so it stays at 13 SOQL, and the lost-application log entry gets a fixed Source and the form as Context ID); PRV-016 (submitMyExpenseClaim: claim number first, final title at insert, ContentDocumentLink; budget 5 SOQL, was 4); TRN-002 (listMyCredentials reads ContentVersion, so a volunteer's file never shows; uploadCredential titled files with the uploaded name); WVR-002 (listMySignedWaivers reads ContentVersion for PDF names; signWaiver itself is fine); GRP-003 (a second requestVerificationLetter reads the old letter's VersionData; make it again, save no second file); and SET-002 (getPortalBranding reads the staff-saved logo's file; check through the real site, and store the version Id at save if it fails). TRN-002, GRP-003, and SET-002 have merged, so their fixes go on their branches. Not guest-reachable: staff exports, imports, certificates, and the paper form. **Download links** the portal shows (credential files, signed waiver PDFs) may not open for the site guest either; each real-site step checks, and if one does not open, the card leaves that optional link out of portal answers and tells the conductor. **Lost applications**: yes, staff should see them. Owner INT: new card **INT-017** builds `Intake.getLostApplications` (a Lost part; counts the ERROR entries from the last 7 days with Source PW_IntakeApplicationsService.submitApplication, in system mode, and answers only the count, the newest time, and readable form names), and new card **INT-018** (follows INT-004) shows a warning banner on the Console's review queue, which coordinators open daily, with an article. INT-007 covers both. Nothing reaches the guest. **Seed consent**: SET-017's PW_SeedGuardedRecords, after it saves the Background Checks, makes a Background Check Form template if the org has none and one signature per consenting check, then sets Authorization Form and Authorized On through `PW_ProviderSlotsConsentSystem.save`, the writer recordCheckConsent uses: every check past Consent Needed, and every other Consent Needed check, Authorized On 1 to 20 days ago. The sample plan still leaves system-managed fields blank. The model's Consent Needed sample weight goes from 5 to 10 so a seed has several |
| A59 (both options) | While drafting option 2 for failed public applications, the planner found two things in submitApplication on m1/preview that hold whichever option the maintainer picks: the catch rethrows a PW_Exception raised after the email match, so such a refusal would answer differently for a known email; and the warning for a question mapped to a field answers may not fill is logged in the new-Contact fill, for new people only, one more DML statement than a known person costs | On INT-013's card: from the match on, a PW_Exception answers the usual thank-you like any other failure, and the warning is logged in checkAnswers once per question for every applicant. A new INT-013 scenario checks the same work. INT-013 now also owns `PW_IntakeApplicationsService.cls` and follows INT-002 and INT-008. Option 2 itself, and the 2b variant, stay on `m0/a59-apply-failure-draft` until the maintainer answers |
| A59 (draft) | The conductor's option 2 for submitApplication, for the maintainer to choose: answer one generic PW_Error_Int_Not_Saved for failures that cannot depend on whether the email or person exists, keep the thank-you for every other failure, and keep the staff warning (INT-017, INT-018) | **Draft on its own branch until the maintainer picks option 2.** The planner split submitApplication at the email match. Before it (the shape check, the network count, the form read, the answer and file checks, the email count), nothing reads a Contact, so an unexpected failure answers PW_Error_Int_Not_Saved (today a bare 500). From the match on, every failure answers the thank-you, a PW_Exception included: the candidates, the link, the new Contact (duplicate and validation rules), the application (its Applicant lookup locks the Contact's row), the As sent answer, the files, the answers, and the outbox row. The file save was a candidate, but it runs after the Contact steps, so a known person whose application fails would answer the thank-you while the same form with a new email reached the file step and answered Not Saved; it stays a thank-you. Making it answerable would mean saving the application and files before the match, which needs Applicant's field-level Required dropped and one more DML; not drafted. Portwood never updates, households, or shares a known Contact in this transaction (A41), so an approval lock or validation rule on it changes nothing. The two fixes that hold for either answer (a PW_Exception after the match answers the thank-you; the mapped-field warning moves to checkAnswers) are already on `m0/slice-plan` as A59 (both options). Option 2b, which saves the application and files before the match, is written up in `docs/build/apply-failure-options.md` for the maintainer to weigh. Changes: `intake.yaml` (the new error, submitApplication's errors and summary), `score/labels/errors-intake.yaml` (its English and Spanish words), `int.feature` (two INT-013 scenarios, one the red-team pair test), INT-013's card (goal, a unit line, and a negative line), INT-005's negative line, and RT-30's row and section. HTTP 400, as every other Portwood error; a 503 would need a change to the generated PW_RestSupport |

| # | Decision |
| --- | --- |
| D1 | **The portal uses the Console's kit through an alias.** POR-002's `vite.config.ts` and `tsconfig.json` point `@/ui`, `@/wizard`, and the i18n runtime at `PW_Console/src`; the portal has no copy. If the kit imports anything Console-only, the design track makes it host-neutral first. |
| D4 | **Hours for a shift are recorded on the Assignment at check-out** (`PW_Hours__c`, `PW_Hours_Status__c`). Off-shift hours are HRS-002, after the slice. |
| D5 | **The demo event has one free ticket type**, "General". |
| D6 | **Merge after services, for every Movement 1 screen, portal page, and LWC.** A screen merges after the cards that build the operations it calls. |
| D7 | **The demo volunteer is a test contact**, made by hand in the preview org (steps below). Not a person's real details. |
| D8 | **IDN-006** builds the large org mode login (RT-06, rules F1) as `PortalIdentity.loginLargeOrg` on the hand-built `PW_GuestLoginResource`. The two RT-06 scripts are now tagged IDN-006, so POR-001 can be marked done; IDN-006 cannot be marked done while they are todo. |
| D9 | **Three `ci:local` runs at once** on the maintainer's Mac. In the fast lane only the round's `--full` run and a bisect use them; the shared resource per card is the preview org's deploy lock. |
| D10 | **A portal email change needs the current address to approve it**, then the new address to confirm it (A13, option (a)). Both links go out the way the sign-in link does, so no raw key is kept in a Message. A request for an email already in use is limited to 5 a day per person. |
| D11 | **Sign-in codes are 8 digits.** With the default limits a person can make at most 1,200 guesses a day for one address, a 1 in 83,333 chance (IDN-009, after the RT-16 and RT-17 fixes, with a red team re-test). |
| D12 | **A paid seat from an event waitlist is held for 48 hours** (a setting) while the payment app sends its pay link; unpaid, it goes to the next person (EVT-011). |
| D13 | **A bulk send is Operational or News** (A16). Operational is for a Shift, Event, Role, or Program roster: it ignores News Email Opt-In but still skips Email Opt Out and Preferred Channel Portal Only, and quiet hours apply. News is for wider audiences and also needs News Email Opt-In. A blank kind is Operational for a roster and News otherwise; Operational for an audience that is not a roster is refused. |
| D14 | **A single-screen form of fewer than 5 fields is a form, not a wizard** (A26). Rule 8's wizard is for a task of several steps; adding an impact metric and Log impact (IMP-003) stay forms. A form still follows the design standard: one blue button, plain words, errors on the field, and every string from the catalog. |
| D15 | **No check-out is refused for the daily limit** (A28, widened in A29): from a kiosk, a shift lead, or staff, online or offline, and at close-out, the person has already worked the hours. Past Most Hours in a Day a check-out keeps the hours that fit and sets Hours Status Pending, so a coordinator looks at them. Only hours typed in are refused past the limit with `PW_Error_Hrs_Hours_Too_High`: staff's `logHours`, and a volunteer's own `submitTimeEntry` and `logMyPlacementHours`. |
| D16 | **A before-insert trigger on a high-volume object costs 0 SOQL** (A29). Shifts, Assignments, Time Entries, Messages, and other records that jobs and imports save 200 at a time must not pay a query per trigger run. A value that must be unique gets a random code long enough that a clash is not expected, and a Unique field refuses the rare clash; the trigger does not read to check or draw again (PLT-010). |
| D17 | **Urgent mail has one door** (A29, RT-18). `sendTemplated` refuses an urgent template; only `PW_MessagingSendsService.sendUrgent` sends one, and the custom Code Analyzer rule `PW_UrgentMailOnlyFromIdentity` fails a scan that finds a call outside `force-app/core/identity` (MSG-013). |

### Sharing fix: option A (decided)

The maintainer chose option A. PLT-002 builds the model side, and CHP-007 (a follow-up of CHP-005)
keeps the groups and shares in step. Amendment A10 records the contract change.

**1. Check-in, shifts, and programs (the top item).** Program is Private, and everything under it is
controlled by it: Role, Shift, Shift Pattern, Assignment, Event, Ticket Type, Registration, Attendee.
To change a record controlled by its parent, a user needs edit access to the parent Program record.
Org-wide staff have View All on Program but not Modify All, so they can read every program but edit
only the ones they own. A coordinator can therefore check people in (an Assignment change), change a
shift, or re-save a program only in programs they own. Shift leads and event staff have the same
problem with Assignments and Registrations.

**2. Requirements.** Requirement is Public Read Only, and Role Requirement is master-detail to it. By
default a master-detail child needs edit access to its master, so a coordinator cannot link an
admin-made requirement such as "General waiver" to a role.

The rules: coordinators change programs, shifts, and assignments in their own chapter (every program
when Chapters is off); admins change everything; Chapter Coordinators still see only their own
chapter.

**Option A: share by chapter with the chapter's staff.**
- Admins already have Modify All on every object (`CREDVM`), so they change everything. No change.
- Each chapter's public group, which today holds only its Chapter Coordinator, also holds the
  chapter's staff, listed on the new Chapter Staff object (`PW_Chapter_Staff__c`: master-detail to
  Chapter, a required User, one record per chapter and user). `Chapters.shareChapterRecords` already
  shares each record in the chapter Read/Edit with that group, so the chapter's coordinators, shift
  leads, and event staff can change its programs, shifts, assignments, and registrations. Their object
  access still decides what they can do: a shift lead stays read-only on Program and Role.
- Records with no chapter (Program, Time Entry, Application, Placement, Team Day Request), and every
  such record while Chapters is off, are shared Read/Edit with the packaged group `PW_All_Staff`
  (sharing reason `PW_All_Staff__c`; never a Contact). Its members are the users who hold `PW_Admin`,
  `PW_Coordinator`, `PW_Shift_Lead`, `PW_Event_Staff`, or `PW_Safety_Officer`, never a user who holds only
  `PW_Chapter_Coordinator`. This part runs while Chapters is off.
- Coordinators keep View All, so they can still read every chapter's programs. Chapter Coordinators
  keep no View All, so they see only their chapter.
- Role Requirement's Requirement field becomes master-detail with read-only sharing
  (`writeRequiresMasterRead`). Anyone who can read the requirement and edit the role can link them;
  the requirement itself stays editable only by admins and coordinators. The model generator learns
  this option (it knows the element but never writes it).
- Membership updates: adding or removing a Chapter Staff record queues `PW_ChapterStaffSyncJob` (group
  membership is a setup object, so it changes in its own transaction), and the nightly
  `PW_ChapterSharingJob` brings every chapter group and `PW_All_Staff` in step. A user given a staff
  group in Set up Portwood can edit by the next nightly run; having `Setup.assignPermissions` call
  `Chapters.recalculateSharing` straight away is an open follow-up for SET-001.

**Not chosen**: option B (read-only sharing on every master-detail field under Program, and Modify All
for coordinators) would let coordinators change every chapter's shifts; option C (Program Public
Read/Write) would let Chapter Coordinators see every chapter.

### A23 sharing audit

Every Private or Public Read Only object, checked against the staff operations that change or read it
(`score/contracts`, callers `staff` or `lwc`). Staff run in user mode and have no Modify All, so without a
share they change only records they own, and a persona without View All reads only those.

| Objects | Gap | Fix |
| --- | --- | --- |
| Volunteer Screening, Reference, Qualification, Course Enrollment, Screening Plan, Course | Deciding, booking, and grading records others made; Chapter Coordinators see only their own | CHP-010: by the Person's or Program's chapter; Course with all staff |
| Staff Note, Service Requirement, Volunteer Badge, Volunteer Milestone, Volunteer Skill, Availability, Survey Response, Shift Swap, Volunteer Group, Intake Form | Same, plus records made in the portal (swaps, groups) | CHP-011: by the Person's, Program's, Leader's, or own chapter |
| Data Request, Bulk Send (Broadcast), Kiosk Device | `decideDataRequests`, `stopSend`, and `retireDevice` on records others made | Not shared, because sharing would let safety officers read every data request (R), shift leads and event staff every bulk send (CR), and event staff every kiosk (RE). Each operation checks the caller may edit the object (describe), reads the record in user mode (coordinators have View All), then saves through a system class (DRQ-001, MSG-007, KSK-001) |
| Waiver Template, Requirement, Tag, Chapter, Milestone, Payout Batch, Import Batch | Public Read Only: only the maker can change one | CHP-012: all staff only; Chapter Coordinators change their own |
| Program, Time Entry, Application, Placement, Team Day Request, Background Check, Expense Claim, Impact Metric | Already shared (option A, A14, A20) | No change |
| Incident | The safety officer could not follow up incidents others reported | No sharing and no Modify All: `updateIncident` checks the caller may edit Incidents, then saves through `PW_IncidentsSafetySystem`; reporters still see only their own |
| Message | Chapter Coordinators miss their chapter's threads; `stopSend` on another's held send | Not shared (shift leads, event staff, and safety officers see only what they sent); MSG-002 and MSG-007 use system paths after a user-mode check |
| Wizard Draft | None: each user's own | No change |
| Waiver Acceptance, Payment, Gift, Equipment Loan, Invite, Closed Date, Skill, Badge, Equipment, Stipend Rule, Location, Metric Snapshot | No staff operation changes them (admins load sample data) | No change; share when an operation starts changing one |

New records reach `shareChapterRecords` through after insert and after update triggers that call
`queueSharing`, so portal saves, imports, and jobs are covered without each service calling it. When no
Queueable is left in the transaction, the nightly `PW_ChapterSharingJob` shares them, reading only records made
or changed since its last good run. CHP-010 checks in a scratch org that a site guest save can queue the job.

### Note for the Gate 0 report: metadata deploys from Apex

`Setup.saveOrgProfile` deploys settings metadata from Apex (`PW_SetupOrgProfile`, SET-001). In a
subscriber org, that needs the admin to have Customize Application, or the org to turn on "Deploy
Metadata from Non-Certified Package Versions via Apex". The Set up Portwood how-to (SET-004) must say
so, and the step shows a plain message when the deploy is refused.

### D7: the test contact in the preview org

The conductor does these in `pwv-preview` before the click-through. Use a test contact and a test
inbox the team reads, never a person's own name, address, or phone.

1. **Email**: Setup > Email > Deliverability: set Access level to **All email**.
2. **Portwood Settings** (Setup > Custom Metadata Types > Portwood Settings > Default): Sign-In Mode
   **Small**; Portal Address set to the site's address (`{{site}}/`); Quiet Hours Start and End such
   that the demo time is outside them; Sign-In Emails per Day above 0. Sender Address blank, or a
   verified organization-wide address.
3. **The contact**: create a Contact by hand (not through the sample data tool, so a sample data
   reset never deletes it), for example "Pat Tester", with the test inbox as Email, Volunteer Status
   Active, and email opt-in checked.
4. **The site**: once POR-002 is deployed, activate the site as its article "Turn on the volunteer
   portal" says.
5. **The shift**: when making the schedule in the click path, put a shift on the day of the demo.
   Check-in works only on the shift's day.

## The slice in merge order

25 cards. **New**: CON-002, SHF-007, POR-002. **Changed**: CON-001, EVT-004, EVT-006, HRS-004,
SHF-001, SHF-002, SHF-005, ASG-001, ASG-002, ASG-004, POR-001, MSG-001 (below). The rest are unchanged apart from
`slice` and `priority`. The slice takes 13 cards from wave 1, 8 from wave 2, and 4 from wave 3.

`priority` is the merge round. A card's "Merges after" cards are all in an earlier round, and it can
merge as soon as they have merged. It does not wait for the whole earlier round.

| Priority | Card | Title | Section | Starts after | Merges after |
| ---: | --- | --- | --- | --- | --- |
| 1 | CON-001 | Find your way around the Console | screen | - | - |
| 1 | ELG-001 | Eligibility service: checks | service | - | - |
| 1 | MSG-001 | Messaging service: sends | service | - | - |
| 1 | POR-002 | Turn on the volunteer portal (**new**) | portal | - | - |
| 1 | PRV-001 | Provider slots service: slots | service | - | - |
| 1 | SET-002 | Setup service: settings | service | - | - |
| 1 | SET-003 | Setup service: drafts | service | - | - |
| 1 | SHF-001 | Shift generation service: programs | service | - | - |
| 1 | SHF-002 | Shift generation service: patterns | service | - | - |
| 1 | SHF-007 | Shift generation service: open shifts (**new**) | service | - | - |
| 2 | CON-002 | Pick up a wizard where you stopped (**new**) | screen | CON-001 | CON-001, SET-003 |
| 2 | EVT-001 | Event registration service: setup | service | - | PRV-001 |
| 2 | IDN-001 | Portal identity service: sign in | service | - | MSG-001 |
| 2 | SHF-004 | Start a new program | screen | CON-001 | CON-001, SHF-001 |
| 2 | WTL-001 | Waitlist service | service | ELG-001, MSG-001 | ELG-001, MSG-001 |
| 3 | ASG-001 | Assignment service: staff | service | ELG-001, MSG-001 | ELG-001, MSG-001, WTL-001 |
| 3 | EVT-004 | Create an event | screen | CON-001 | CON-001, EVT-001, PRV-001, SHF-001 |
| 3 | HRS-001 | Hours service: roster | service | WTL-001 | MSG-001, WTL-001 |
| 3 | POR-001 | Get around the volunteer portal | portal | POR-002 | IDN-001, POR-002, SET-002 |
| 3 | SHF-003 | Shift generation service: calendar | service | - | MSG-001, WTL-001 |
| 3 | SHF-005 | Plan a recurring schedule | screen | CON-001 | CON-001, EVT-001, SET-003, SHF-001, SHF-002 |
| 4 | ASG-002 | Assignment service: portal | service | ASG-001, ELG-001, MSG-001, WTL-001 | ASG-001, ELG-001, MSG-001, WTL-001 |
| 4 | HRS-004 | Check people in on the day | screen | CON-001 | ASG-001, CON-001, HRS-001, SHF-003 |
| 4 | IDN-004 | Sign in to the volunteer portal | portal | POR-001 | IDN-001, POR-001 |
| 5 | ASG-004 | Sign up for a shift | portal | POR-001 | ASG-002, ELG-001, POR-001, SHF-007, WTL-001 |

Within a round, start the cards on the critical path first: MSG-001, ELG-001, and POR-002, then
WTL-001, ASG-001, and POR-001, then ASG-002 and HRS-001. SHF-004, SHF-005, and EVT-004 come next so the Console
half of the flow shows early.

## What runs in parallel

- **One owner per file.** The validator rejects two cards that own the same path (a catch-up card may
  change the files of the cards it covers). Each screen owns its own folder, labels file, screen
  file, and article. Permission sets, labels, and navigation are assembled from per-module
  fragments. CON-001 and CON-002 split the Console shell. POR-002 owns the portal's entry point and
  `App.tsx`; POR-001 plugs in through `src/routes.tsx`. MSG-001 and MSG-007 each own their own
  service class, because the Sends part was split.
- **Builders** work from the generated interfaces, stubs, and mocks, so every card of a wave can be
  built at once. Only the merge waits for "Merges after".
- **The shared resource is the preview org's deploy lock.** Every card's fast lane check deploys and
  tests in `pwv-preview` while holding it, so the lock time per card decides how many builders help.

## The critical path

At the nominal pace (1.25 hours to build a card with its own tests, 0.15 hours of local checks, then
about 5 minutes holding the lock to deploy and test):

- **Portal**: POR-002 (1.5 h) → POR-001 (1.5 h; merges after IDN-001) → ASG-004 (1.5 h) ≈ **4.5 h**.
- **Services**: MSG-001 or ELG-001 (1.5 h) → WTL-001 and ASG-001 side by side (1.5 h) → ASG-002
  (1.5 h) → ASG-004's merge ≈ **4.5 h**. ASG-002 starts after ASG-001 merges, because it calls
  ASG-001's shared classes (`PW_AssignmentBooking`, `PW_AssignmentChecks`, `PW_AssignmentNotices`,
  `PW_AssignmentViews`), which no generated stub stands in for. ASG-001 starts with WTL-001 and merges
  just after it, so this costs about one turn at the lock (5 minutes; not re-simulated).

MSG-001 is now smaller (two operations), which shortens the services chain. POR-002 put the portal
scaffold on the critical path; it is the card to watch.

## Estimate

### The slice

**About 7.5 hours of agent time from the first card to the maintainer clicking the whole flow**,
with 8 builders. The range is 5 to 12 hours.

1. Simulated on the real card graph (each card starts when its `depends_on` cards have merged, and
   merges after its "Merges after" cards, one at a time through the deploy lock):

   | Pace | Builders | Slice merged |
   | --- | ---: | ---: |
   | fast (0.75 h build) | 8 | 3.7 h |
   | nominal (1.25 h build) | 5 | 7.5 h |
   | nominal | 8 | 5.7 h |
   | nominal | 16 | 4.9 h |
   | slow (2 h build) | 8 | 8.7 h |

2. **Retries**: about 1 card in 7 needs a second try (half an hour more, and a second turn at the
   lock): +0.5 h at 8 builders (6.3 h).
3. **Sharing builders and the lock with the rest of wave 1**: the slice cards go first, but the lock
   is shared: about +1 h (7.2 h in the whole-board simulation).
4. **Final click-through** and fixes: about 1 h. Total ≈ **7.5 h** (fast about 5 h, slow about 12 h).

Before the fast lane, the plan said about 10 hours with three `ci:local` gates at once; the per-card
org gate was the bottleneck. It is gone, and the lock costs about 5 minutes a card.

### A working app: every golden journey clickable

**About 41 hours with 8 builders; about 25 hours with 16.** "Working" means all 199 Movement 1 build
cards merged and deployed to the preview org, so every screen and portal page runs on live services,
then a last `--full` run and a click-through of every journey. Catch-up cards are not in it. The table
was simulated with 175 cards. The 24 added since (ASG-012 to ASG-014, IDN-008 to IDN-010, PLT-004 to
PLT-007, PRV-011, PRV-012, EVT-009 to EVT-011, MSG-009, PPL-003, CHP-008, CHP-009, SHF-012, WVR-008,
MAT-007, IMP-007, and SET-011) add about 5 hours with 8 builders and about 2 hours of lock with 16; the
table below is from the simulation and does not include them.

| Pace | Builders | Lock per card | All merged | Plus final `--full` and click-through | Total |
| --- | ---: | ---: | ---: | ---: | ---: |
| fast | 8 | 5 min | 21.9 h | 3 h | about 25 h |
| nominal | 8 | 5 min | 32.9 h | 4 h | **about 37 h** |
| slow | 8 | 5 min | 49.5 h | 5 h | about 55 h |
| fast | 16 | 5 min | 18.7 h | 3 h | about 22 h |
| nominal | 16 | 5 min | 19.3 h | 4 h | **about 23 h** |
| slow | 16 | 5 min | 25.5 h | 5 h | about 31 h |
| nominal | 8 or 16 | 12 min (deploy everything) | about 43 h | 4 h | about 47 h |

The arithmetic at the nominal pace, 8 builders:

1. **Builders**: 199 cards × (1.25 h build + 0.15 h checks) = 279 builder-hours, plus retries (about
   28 cards × 0.5 h = 14 h) = 293 builder-hours ÷ 8 = **37 h**. This is the bound with 8 builders.
2. **The deploy lock**: 199 × 5 min = 16.6 h, plus retries (2 h) and the sync after each merge round
   (about 15 rounds × 9 min = 2 h) = **about 20 h**. This is the floor for any number of builders;
   with 16 builders the lock is the bound.
3. **Merge tiers**: the slice (about 4.5 h on its critical path), then five merge tiers below of
   about 1.5 h each, plus the sample data chain (SET-007 to SET-010, four cards in a row) = about
   **13 h**.
4. The largest is 37 h; the simulation, with the real graph and 175 cards, gave 32.9 h. Add the last
   `--full` round with fixes (about 2 h) and a click-through of every journey (about 2 h): **about 41 h**.

What moves it:

- **Deploy only what changed.** `--fast` deploys the changed metadata, not every package. A full
  deploy per card (about 12 minutes under the lock) makes the lock the bound at about 43 h whatever
  the number of builders.
- **Builders**: past about 14, more builders do not help; the lock does. A second preview org with its
  own lock would.
- **Failing rounds**: a bisect costs one to three `--full` runs (about 1 h each). They run beside the
  builders, but the dropped card goes back to its builder.
- **Card size**: HRS-001 (7 operations) and SHF-003 are the big ones; ASG-002 is now sign-up only. Split by contract part
  if one fails twice.

## Deploying to the preview org

**Rule: every card is deployed to `pwv-preview` when its fast lane check passes, and main is synced
after each merge round.**

1. Each card's `--fast` run deploys only what it changed, under the lock, and runs its own tests
   there. It does not reload sample data.
   **Generated permission sets are the conductor's to deploy (A21).** The model generator writes every
   file under `permissionsets/` and `permissionsetgroups/`, and one branch's copy replaces the grants
   other branches deployed. Only the conductor deploys them, and only from `m0/slice-plan` or
   `m1/preview` after a merge round. A card's fast-lane deploy leaves them out; a card that needs a new
   grant in the org asks the conductor.
   **A card that changes a live interface redeploys its users' tests (A37).** When a card changes a
   generated interface, DTO, or controller that is already in `pwv-preview` (MAT-008 added
   `scoreForShifts` to the live Matching interface), the other cards' test classes that use it go invalid in the org
   until they are compiled again. Its fast-lane deploy also deploys every test class under `force-app/`
   that names the changed class (`grep -rl <ClassName> force-app --include=*Test.cls`), and its hand-off
   lists them. A contract amendment that changes a live interface says so in its row below, so the
   next card deploy picks them up.
2. After a round's `--full` run passes and the round merges, the integrator syncs the preview org with
   main: `npm run ci:local -- --fast --org pwv-preview --deploy-all`. After POR-002, the first portal
   deploy also needs the site activated once (D7, step 4).
3. Never run the regression runner against `pwv-preview`. With `--org`, it reloads sample data with
   `--reset`, which deletes what the sample data tool made, and the scripts create test records.
4. Reload sample data only with the maintainer's OK.
5. Keep the demo records safe: the program, event, shifts, and test contact are made by hand, not by
   the sample data tool, so a reset never deletes them (D7).
6. A card that renames, removes, or changes a picklist brings its own data fix for records already in
   the preview org.
7. Smoke-check without writing data: open Console Home, the new card's screen, and (after POR-001) the
   portal home page, and confirm no 501 "not built yet" answers.
8. Send the maintainer one line: what is new and the link to try it.
9. Watch the preview org's expiry date and raise it a week ahead.

If a sync fails, the line stops for the preview org only. The next round waits until it is fixed or
the card is reverted (build rule 10).

## The maintainer's click path (when the slice is done)

Before starting: D7 is done (the test contact, deliverability on, the site active).

1. Open the Console: `{{org}}/app/c__PW_Console#/`. Home shows the tasks and any drafts.
2. **Start a new program** (`#/programs/new`): name it, add one role (for example "Packer"), and
   publish it.
3. **Create an event** (`#/events/new`): pick the program, set today's date and place, and add one
   free ticket type "General". Publish it.
4. **Plan a recurring schedule** (`#/schedules/new`): pick the program, then its role (A1), then the
   event (A2), today's weekday, a start of today, one week, and 2 people. Press Stop once to see the
   draft saved on Home, open it again, and publish. Today's shift is created on the event.
5. Open the portal sign-in page: `{{site}}/#/sign-in`. Enter the test contact's email. The sign-in
   email arrives in the test inbox; its link signs in.
6. **Sign up for a shift** (`{{site}}/#/shifts`): find today's shift in the open shifts (A3) and sign
   up. The confirmation email arrives.
7. Back in the Console, **Today** (`#/today`): pick today's shift, click Check in next to the test
   contact, then Close out shift.
8. The close-out summary shows the hours recorded. The Assignment record shows Hours and Hours
   Status.

## After the slice: merge after services

150 build cards remain. Builders take them by dependency wave, as the board says (wave 1: 35 left,
then the later waves). The **merge** order follows D6: each card merges after the cards that build what
it calls, so screens arrive with their services. Grouped by how deep that chain is:

| Merge tier | Cards | Services and platform | Screens, pages, LWCs, reports |
| ---: | ---: | --- | --- |
| 1 | 61 | CHP-005, CON-004, DRQ-001, DRQ-002, ELG-002, EVT-002, GRP-001, GRP-002, GRP-003, HRS-002, IDN-002, IDN-006, IMP-001, INC-001, INC-002, INS-002, INS-003, INT-001, KSK-002, KSK-003, MAT-001, MAT-002, MIG-001, MIG-002, MSG-002, MSG-003, MSG-007, PLC-001, PLT-001, PLT-002, PPL-001, PRV-002, PRV-003, PRV-004, REC-002, RET-001, RET-002, SCR-001, SCR-002, SET-001, SHF-009, SWP-001, TRN-001, TRN-002, WVR-001, WVR-002 | ASG-003, ASG-006, ASG-007, ASG-008, EVT-007, HRS-008, HRS-012, IMP-005, PRV-005, RET-005, SET-005, SHF-006, WTL-002, WTL-003, WVR-006 |
| 2 | 70 | ASG-012, CHP-001, CHP-007, EVT-003, IMP-002, INT-002, KSK-001, REC-001, SET-007, SWP-002 | ASG-005, ASG-009, ASG-011, DRQ-003, DRQ-004, ELG-003, EVT-005, GRP-004 to GRP-009, HRS-006, HRS-007, HRS-009, HRS-011, IDN-003, IDN-005, IMP-003, INC-003 to INC-006, INS-005, INS-006, INT-003, KSK-006, MAT-003 to MAT-005, MIG-003, MIG-004, MSG-004 to MSG-006, PLC-002 to PLC-004, PRV-006 to PRV-009, REC-004, RET-003, RET-004, SCR-003 to SCR-006, SET-004, SHF-010, SHF-011, SWP-004, TRN-003 to TRN-005, WVR-003 to WVR-005 |
| 3 | 14 | HRS-003, SET-008 | CHP-002, CHP-003, CHP-004, EVT-006, IMP-004, INT-004, INT-005, INT-006, KSK-004, KSK-005, REC-003, SWP-003 |
| 4 | 4 | INS-001, SET-009 | HRS-005, HRS-010 |
| 5 | 2 | SET-010 | INS-004 |

Within a tier, merge the cards with the longest chain behind them first: HRS-002 (seven cards wait on
it), MSG-003, ELG-002, and EVT-002 extend the slice's flow, so they lead tier 1, with PLT-001, which the
kiosk cards wait on, SHF-009, which SHF-010 and SHF-011 wait on, and PPL-001, which HRS-006 waits on. A screen
whose services are not merged yet waits in its tier; its builder moves on to the next card.

## Card changes on this branch

- **Tooling**: optional card fields `slice` and `priority`, and a validator rule for a slice's merge
  order; a new section `catchup` with `covers`, and validator rules that every card not done is
  covered by exactly one catch-up card; a `platform` section; and `follows`, for a follow-up card that
  changes an earlier card's files after it merges (`tools/generators/contracts/lib/tasks.ts`,
  `cardRules.ts`, `board.ts`; `score/tasks/README.md`). `scripts/ci-local.sh` gains `--fast` (alias `--slice`),
  `--card`, `--deploy-all`, and `--lock-wait`.
- **Contracts and model**: A1 (`RoleSummary`, `ProgramView.roles`), A2 (`ShiftPatternDraft.eventId`,
  Shift Pattern `PW_Event__c`; preview and publish read Event, publish 5 SOQL), A3 (Openings part,
  `listOpenShifts`, `OpenShiftQuery`, `OpenShiftView`), A5 to A9; the messaging Sends part split into
  Sends and Broadcasts; the portal identity Login part with `loginLargeOrg`; the new People contract.
- **New cards**: CON-002, SHF-007, POR-002 (in the slice); IDN-006, MSG-007; ASG-011 (group sign-up,
  after GRP-001 and ASG-004); PLT-001 ("PLT-KIOSK": kiosk mode identity bound to a Kiosk Device, which
  KSK-001 now depends on); CON-004 (the wizard engine: label-keyed publish errors through an `errorKey`
  mapper that reopens the step that fixes it, custom-content steps, and each wizard's own draft
  message through `draftErrorKey()`; it owns `src/wizard`); SHF-009, SHF-010, SHF-011 (A7); PPL-001
  (A9); SET-007 to SET-010 (the sample data loader in Apex: the plan as the static resource
  `PW_SampleDataPlan`, the chained `PW_SampleDataJob` and the 17 basic rule kinds, the 21 people, place,
  and word kinds, and the planned counts that finish `loadSampleData`); PLT-002 and CHP-007 (sharing option
  A); ASG-012 (A11, the rating note); ASG-013 (the portal schedule, cancel, and lead roster, moved out of
  ASG-002); PLT-004 (the LWC test harness, which the 14 LWC cards depend on); EVT-009 to EVT-011 and
  PLT-006 (A12); IDN-008, IDN-009, IDN-010, and PLT-005 (A13); PRV-011 and PRV-012 (A14); MSG-009 (the
  email greeting and footer labels, after MSG-001); PPL-003 and CHP-008 (A15); WVR-008 and MAT-007 (A17);
  SHF-012 and PLT-007 (A18); CHP-009, IMP-007, SET-011, and ASG-014 (A20); PLT-008, TRN-007, TRN-008,
  MSG-011, and PPL-004 (A21); PRV-013, IDN-011, GRP-011, KSK-008, and PLT-009 (A22); CHP-010, CHP-011, CHP-012, MSG-012, ELG-005, and SET-012 (A23); PRV-014 to PRV-018 (A32); MAT-008, SWP-006, ASG-015, HRS-016, PLT-011 to PLT-013, POR-004, INS-008, CON-007, PPL-005, SHF-013, WVR-009, and DRQ-006 (A31); SET-013 and SET-014 (A34); GRP-012, GRP-013, SET-015, and SET-016 (A35); GRP-014, GRP-015, INT-008, and INT-009 (A36); SWP-007 (A37); SET-017, PRV-020, WVR-010, and WVR-011 (A38); MSG-014 and GRP-016 (A40); PLT-015 (A42); PLC-006 (A43); PRV-019, SCR-008, IDN-012, and INT-011 (A39); 33 catch-up cards, PLT-014 and INT-010 (A36) among them; and CON-005, which restores the full rules.
- **Changed cards**: CON-001, EVT-004, EVT-006, HRS-004 (the first commit on this branch); ASG-001
  (also owns the shared classes `PW_AssignmentBooking`, `PW_AssignmentChecks`, `PW_AssignmentNotices`,
  and `PW_AssignmentViews`, with their tests); ASG-002 (depends on ASG-001 and reads those classes;
  priority 4, so ASG-004 moves to priority 5); SHF-001 and
  SHF-002 (A1, A2); SHF-005 (roles of the chosen program, "Which event" step, priority 3); ASG-004
  (open shifts through SHF-007); MAT-001 (out of the slice); POR-001 (depends on POR-002); MSG-001 (only `sendTemplated`, `releaseHeldSends`, `PW_HeldSendJob`, and the
  new `PW_MessagingSendsSystem` for guest-context sends and `PW_MessagingSendsComposer`; it releases due
  Scheduled bulk sends); MSG-007 (`sendMessage` sets Send At and Status Scheduled); SET-003 (owns
  `score/model/platform.yaml`, only for `PW_Wizard_Draft__c.PW_State_Json__c`); CON-001 (owns
  `score/labels/console-shell.yaml`); POR-002 (also owns `tools/vite/json-sourcemap.ts`, the portal's
  `.prettierrc` and `eslint.config.js`, and the root `.forceignore` and `.prettierignore`; the gate's
  portal build step is in `scripts/ci-local.sh`, which PLT-004 owns; CON-005 takes it back after
  PLT-004 is done); ELG-001 (the seven checks named in
  `PW_Eligibility_Check__mdt`, `PW_IEligibilityCheck`, `PW_EligibilityFacts`, `PW_EligibilityTestData`,
  `PW_EligibilityChecksBulkTest`, and its `elg.*` keys of `score/labels/errors-eligibility.yaml`; staff
  see a background check's status only); SHF-003 (fills `ShiftView.locationId`);
  SHF-004 (no location step; that is SHF-010); SHF-006 (consumes `listPrograms`; Close for a day moves to
  SHF-011); HRS-003 (fills the approval item's program); HRS-005 (consumes `listPrograms`; its totals
  scenario is API only); HRS-006 (consumes `listPeople`); SET-001 (`PW_SetupOrgProfile`,
  `PW_Manage_Setup` with the AssignPermissionSets, ViewSetup, and ViewRoles user permissions through
  `score/permissions/setup.yaml` into `PW_Grants_Admin`, and `score/labels/setup-wizard.yaml`; no
  `PW_SampleDataJob`); SET-004 (its labels move to `score/labels/setup-screen.yaml`, because SET-001
  now owns `setup-wizard.yaml`); SHF-005 (its labels need `wizard.shfScheduleWizard.draftFailed`, the
  wizard's draft message for CON-004's `draftErrorKey`); ASG-002 (sign-up only); ASG-003 (consumes
  `listPeople`); ASG-005 (depends on ASG-013); IDN-002 (no email change in `saveMyProfile`); IDN-003
  (consumes `getSettings`, the subscriber step for external users); PRV-002 to PRV-004 (A14); PLT-002
  (follows PRV-002 for `score/model/provider-slots.yaml`); CHP-007 (shares Background Checks and
  Expense Claims; volunteer Contacts move to CHP-008); IDN-003 (depends on PPL-003); POR-001 (reserves three routes); SHF-010 (owns `score/screens/program-wizard.yaml`
  for its Where step; its article is deferred); MSG-001 (`PW_HeldSendJob` runs hourly); EVT-005 and
  EVT-006 (depend on the A12 cards and PLT-006); MSG-007 (the bulk send kind, A16); CHP-008
  (`queueSharing`, A18; Edit on a volunteer's own person account); PPL-003 (Person Account orgs get
  business household Accounts, 4 SOQL); SHF-008, PLT-003, WVR-007, and MAT-006 (cover the new cards);
  MSG-001 (RT-18: secret merge values, urgent sends, the plain-address language); IDN-008 (RT-18, and
  owns `score/screens/my-profile.yaml` for the session line); MIG-001 and HRS-001 (their split classes, A20);
  MIG-002 (the 3,000 limit); SET-004 and HRS-009 (consume the A20 operations); CHP-006, IMP-006, SET-006, and
  ASG-010 (cover the new cards); in A21, TRN-002, TRN-003, IDN-001, WTL-001, SET-001, SET-002, SET-005,
  HRS-002, HRS-003, HRS-012, MSG-001, MSG-006, MSG-007, WVR-001, SHF-003, ASG-008, PPL-003, the cards
  whose ops refuse not-yours records, and PLT-003, TRN-006, MSG-008, and PPL-002 (cover the new cards).
- **Tooling** also gains a `platform` section (shared code no contract describes, with at least one
  regression script), and a card that is not done may take over a path of a `done` card; that card's
  regression scripts still run when the path changes. PLT-001 takes the identity classes from PLAT-000
  and CON-004 takes `src/wizard` from CON-000 this way.
- The RT-06 row in `docs/security/m0-red-team.md` names IDN-006 as the fix, and the two `[RT-06]`
  `test.todo` scripts are tagged `@card:IDN-006` (they were tagged POR-001).
- Regression skeletons of the changed and new cards were regenerated (none had been started).

Movement 1 now has **324 cards: 290 build cards, 33 catch-up cards, and CON-005** (326 with the two
Movement 0 example cards).

## Not made here

- **CLAUDE.md** still describes `npm run ci:local` as the per-merge gate (build rules 7 and 9, and
  standing rule 13). It needs the maintainer's edit to mention the fast lane, or it can wait for
  CON-005, which restores what it says. Its "User mode by default" rule also needs the maintainer's
  edit for RT-45: a lookup's parent fields are shown only after `PW_ReadableRecords` says the user can
  read the parent (A46).
- **Splits for speed**: HRS-001 (7 operations) and ASG-002 (5) could split by contract part like
  MSG-001 did. Split only if a first attempt goes over 400 lines (build rule 12).
- **Required custom fields**: no contract describes an org's required fields on Portwood objects, so
  CON-002's custom-fields adapter asks for none. A Setup operation to describe them is a follow-up.
- **`depends_on` tidy-up**: IDN-001 calls `sendTemplated` without depending on MSG-001; SHF-003 calls
  Waitlist and Messaging without depending on them; EVT-001 calls `getSlotStatuses` without depending
  on PRV-001; ASG-001 calls `promoteNext` without depending on WTL-001. The merge rule covers them.
- **Kit gaps for the design track (A23)**: no up and down arrow icons, disabled buttons look enabled,
  and a search box shows "(optional)".
- **The merge rule outside the slice** is the conductor's to apply (D6). The validator checks it only
  for slice cards.

## Risks

- **POR-002 is bigger than a port.** The spike's site may need cleanup to pass Code Analyzer at zero
  and the guest security suite. It is on the critical path; start it first.
- **The portal kit (D1).** If the Console kit imports Console-only pieces, the alias fails and the
  design track must make the kit host-neutral first.
- **Email in the preview org.** Deliverability and the Portwood daily limits can hold the sign-in and
  confirmation emails silently. Check D7 before the demo.
- **The deploy lock.** One preview org serializes every card's deploy and tests. A slow deploy or a
  run killed while holding the lock stops everyone; the waiting run prints the lock folder to clear.
- **Deferred quality.** Until the catch-up cards run, a card can merge without a separately written
  test, a regression script, an article, or a red team pass. The `--full` run each round and the
  catch-up cards are the safety net; the full rules come back with CON-005.
- **One Mac.** The round's `--full` run and every lock-holding check run on the maintainer's Mac. If
  it is offline or busy, merging stops.
- **Sharing.** Until PLT-002 and CHP-007 merge, only a program's owner and admins can check people in
  or change its shifts. In the preview org the maintainer is an admin, so the slice's click path still
  works.
