// Regression script for INT-002 (API, through the Apex REST resources): Intake service: applications.
// Skeleton written by tools/generators/regression from the @card:INT-002 scenarios in
// score/acceptance/int.feature; filled in by INT-010, a test writer other than INT-002's builder.
//
// How the Givens are met (tests/regression/README.md):
// - The public form is posted as the real portal site guest (the guest fixture). Applicants are made
//   through submitApplication itself, with emails and phones unique to the run, so a rerun never
//   meets the last run's people.
// - Staff calls go through the Console's Apex REST resource as the named persona (asPersona).
// - The "Volunteer With Us" form and its questions are saved straight to the records by the org
//   admin, the way the scenario "A question can map only to the Contact fields Portwood fills" does
//   it: the Form Builder operations (INT-001) are not on this card's branch. Made once and reused.
//   Checks read as the org admin too: Contacts the public form makes are owned by the site's record
//   owner, and the Portwood Admin group does not see every Contact.
// - Decisions that send email (approve, waitlist, decline) and the budget scenarios run as the org
//   admin in anonymous Apex that ends by throwing, so everything it did is rolled back: no email is
//   sent (the scratch org has 15 a day), nothing it made is kept, and the measurements come back in
//   the debug log. Refusals that send nothing are called as Casey Coordinator.
// - The address limit (Public Forms per Hour, 30) is shared by every guest post from this machine;
//   one run of this file posts about 20 counted applications.
//
// Nothing here prints a session, a username, an org Id, or an org address.

import { execFile } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { promisify } from 'node:util';
import type { APIResponse } from '@playwright/test';
import { orgAlias, type OrgApi } from '../../../journeys/lib/org-auth.ts';
import { apexRest, expect, test, type PersonaSession } from '../../lib/fixtures.ts';
import { errorLabel } from '../../lib/labels.ts';
import type { Guest } from '../../lib/portalSession.ts';

const run = promisify(execFile);
const SLUG = 'volunteer-with-us';
const OTHER_SLUG = 'int-002-other-form';
const WHY = 'Why do you want to help?';
const BIRTHDAY = 'Your birthday';
const DAYS = 'Days you can come';
// Unique to this run: emails, phones, and last names never meet an earlier run's.
const RUN = Date.now().toString(36);
const PHONE_BASE = 1_000_000 + (Date.now() % 8_000_000);
let phoneCount = 0;

function email(name: string): string {
    return `${name}.${RUN}@example.org`;
}

function newPhone(): string {
    const digits = String(PHONE_BASE + phoneCount++);
    return `555-${digits.slice(0, 3)}-${digits.slice(3)}`;
}

interface VolunteerForm {
    formId: string;
    programId: string;
    why: string;
    birthday: string;
    days: string;
}

interface Submission {
    formSlug: string;
    firstName: string;
    lastName: string;
    email: string;
    phone?: string | null;
    answers: Array<{ questionId: string; value?: string | null }>;
    honeypot?: string | null;
    startedAt: string;
    [extra: string]: unknown;
}

interface ApplicationRow {
    Id: string;
    PW_Contact__c: string;
    PW_Status__c: string;
    PW_Source__c: string;
    PW_Intake_Form__c: string;
    PW_Decision_Note__c?: string | null;
    PW_Answers__r?: { records: Array<{ PW_Question_Text__c: string; PW_Answer_Text__c: string }> } | null;
}

async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), text.slice(0, 300)).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

async function createRecord(api: OrgApi, sobject: string, fields: Record<string, unknown>): Promise<APIResponse> {
    return api.request.post(`/services/data/v${api.apiVersion}/sobjects/${sobject}`, { data: fields });
}

async function created(api: OrgApi, sobject: string, fields: Record<string, unknown>): Promise<string> {
    const response = await createRecord(api, sobject, fields);
    const text = await response.text();
    expect(response.status(), `${sobject}: ${text.slice(0, 300)}`).toBe(201);
    return (JSON.parse(text) as { id: string }).id;
}

async function updateRecord(api: OrgApi, sobject: string, id: string, fields: Record<string, unknown>): Promise<void> {
    const response = await api.request.patch(`/services/data/v${api.apiVersion}/sobjects/${sobject}/${id}`, {
        data: fields
    });
    expect(response.status(), (await response.text()).slice(0, 300)).toBe(204);
}

/** The "Volunteer With Us" form of the scenarios' Background, made once by the org admin. */
async function volunteerWithUs(admin: OrgApi): Promise<VolunteerForm> {
    interface FormRow {
        Id: string;
        PW_Program__c: string | null;
        PW_Active__c: boolean;
        PW_Questions__r: { records: Array<{ Id: string; PW_Question_Text__c: string }> } | null;
    }
    const soql =
        'SELECT Id, PW_Program__c, PW_Active__c, (SELECT Id, PW_Question_Text__c FROM PW_Questions__r) ' +
        `FROM PW_Intake_Form__c WHERE PW_Url_Slug__c = '${SLUG}'`;
    let [form] = await query<FormRow>(admin, soql);
    if (!form) {
        const programs = await query<{ Id: string }>(
            admin,
            "SELECT Id FROM PW_Program__c WHERE Name = 'Food Bank' AND PW_Status__c = 'Active' LIMIT 1"
        );
        const programId =
            programs[0]?.Id ?? (await created(admin, 'PW_Program__c', { Name: 'Food Bank', PW_Status__c: 'Active' }));
        const formId = await created(admin, 'PW_Intake_Form__c', {
            Name: 'Volunteer With Us',
            PW_Purpose__c: 'Volunteer Application',
            PW_Program__c: programId,
            PW_Url_Slug__c: SLUG,
            PW_Active__c: true
        });
        const questions: Array<[number, string, string, boolean, string | null, string | null]> = [
            [1, WHY, 'Long Text', true, null, null],
            [2, BIRTHDAY, 'Date', false, 'Birthdate', null],
            [3, DAYS, 'Multi-Select', false, null, 'Monday\nSaturday']
        ];
        for (const [order, text, type, required, field, options] of questions) {
            await created(admin, 'PW_Form_Question__c', {
                PW_Intake_Form__c: formId,
                PW_Order__c: order,
                PW_Question_Text__c: text,
                PW_Answer_Type__c: type,
                PW_Required__c: required,
                PW_Maps_To_Field__c: field,
                PW_Options__c: options
            });
        }
        [form] = await query<FormRow>(admin, soql);
    }
    if (!form.PW_Active__c) {
        // A run stopped inside the closed-form scenario; open the form again.
        await updateRecord(admin, 'PW_Intake_Form__c', form.Id, { PW_Active__c: true });
    }
    const byText = new Map((form.PW_Questions__r?.records ?? []).map((row) => [row.PW_Question_Text__c, row.Id]));
    return {
        formId: form.Id,
        programId: form.PW_Program__c ?? '',
        why: byText.get(WHY) ?? '',
        birthday: byText.get(BIRTHDAY) ?? '',
        days: byText.get(DAYS) ?? ''
    };
}

/** A second active form, for an answer whose question belongs to another form. */
async function otherFormQuestion(admin: OrgApi): Promise<string> {
    const soql = `SELECT Id, (SELECT Id FROM PW_Questions__r) FROM PW_Intake_Form__c WHERE PW_Url_Slug__c = '${OTHER_SLUG}'`;
    type Row = { Id: string; PW_Questions__r: { records: Array<{ Id: string }> } | null };
    let [form] = await query<Row>(admin, soql);
    if (!form) {
        const formId = await created(admin, 'PW_Intake_Form__c', {
            Name: 'Another Form',
            PW_Purpose__c: 'Volunteer Application',
            PW_Url_Slug__c: OTHER_SLUG,
            PW_Active__c: true
        });
        await created(admin, 'PW_Form_Question__c', {
            PW_Intake_Form__c: formId,
            PW_Order__c: 1,
            PW_Question_Text__c: 'Anything else?',
            PW_Answer_Type__c: 'Text',
            PW_Required__c: false
        });
        [form] = await query<Row>(admin, soql);
    }
    return form.PW_Questions__r?.records[0]?.Id ?? '';
}

/** A filled-in form with every required answer, an empty honeypot, started 2 minutes ago. */
function submission(
    form: VolunteerForm,
    fullName: string,
    address: string,
    extra: Partial<Submission> = {}
): Submission {
    const [firstName, ...rest] = fullName.split(' ');
    return {
        formSlug: SLUG,
        firstName,
        lastName: rest.join(' '),
        email: address,
        phone: null,
        answers: [
            { questionId: form.why, value: 'I like to help' },
            { questionId: form.days, value: 'Monday;Saturday' }
        ],
        honeypot: '',
        startedAt: new Date(Date.now() - 120_000).toISOString(),
        ...extra
    };
}

async function submit(guest: Guest, sent: Submission): Promise<APIResponse> {
    return guest.post('intake/submitApplication', { submission: sent });
}

async function expectAccepted(response: APIResponse): Promise<unknown> {
    const text = await response.text();
    expect(response.status(), text.slice(0, 300)).toBe(200);
    const body = JSON.parse(text) as { accepted: boolean; messageKey: string };
    expect(body.accepted).toBe(true);
    expect(body.messageKey).toBeTruthy();
    return body;
}

async function expectRefused(response: APIResponse, status: number, labelKey: string): Promise<void> {
    const text = await response.text();
    expect(response.status(), text.slice(0, 300)).toBe(status);
    expect(JSON.parse(text)).toEqual({ labelKey, message: errorLabel(labelKey) });
}

async function staff(persona: PersonaSession, operation: string, body: object): Promise<APIResponse> {
    return persona.api.request.post(apexRest(`console/intake/${operation}`), { data: body });
}

async function contactsWithEmail(api: OrgApi, address: string): Promise<Array<{ Id: string; Name: string }>> {
    return query(api, `SELECT Id, Name, PW_Volunteer_Status__c, Birthdate FROM Contact WHERE Email = '${address}'`);
}

async function applicationsOf(api: OrgApi, contactId: string): Promise<ApplicationRow[]> {
    return query<ApplicationRow>(
        api,
        'SELECT Id, PW_Contact__c, PW_Status__c, PW_Source__c, PW_Intake_Form__c, PW_Decision_Note__c, ' +
            '(SELECT PW_Question_Text__c, PW_Answer_Text__c FROM PW_Answers__r) ' +
            `FROM PW_Application__c WHERE PW_Contact__c = '${contactId}' ORDER BY CreatedDate`
    );
}

/** Makes an applicant through the public form and returns the Contact's and the application's Ids. */
async function applicant(
    guest: Guest,
    admin: OrgApi,
    form: VolunteerForm,
    fullName: string,
    address: string,
    phone: string | null = null
): Promise<{ contactId: string; applicationId: string }> {
    await expectAccepted(await submit(guest, submission(form, fullName, address, { phone })));
    const [person] = await contactsWithEmail(admin, address);
    expect(person, `${fullName} was saved`).toBeTruthy();
    const applications = await applicationsOf(admin, person.Id);
    return { contactId: person.Id, applicationId: applications[applications.length - 1].Id };
}

/**
 * Runs anonymous Apex as the org admin and rolls all of it back: the code ends by throwing, so no
 * record, email, or queued job it made is kept. The code calls result(Object) to hand back JSON.
 */
async function apexRolledBack<T>(code: string): Promise<T> {
    const script = [
        'Map<String, Object> out = new Map<String, Object>();',
        code,
        "System.debug(LoggingLevel.ERROR, 'PWRESULT ' + JSON.serialize(out));",
        "throw new IllegalArgumentException('PWROLLBACK');"
    ].join('\n');
    const folder = mkdtempSync(join(tmpdir(), 'pw-int002-'));
    let output: string;
    try {
        const file = join(folder, 'run.apex');
        writeFileSync(file, script);
        ({ stdout: output } = await run('sf', ['apex', 'run', '--file', file, '--target-org', orgAlias(), '--json'], {
            maxBuffer: 64 * 1024 * 1024,
            env: { ...process.env, FORCE_COLOR: '0', NO_COLOR: '1', SF_DISABLE_TELEMETRY: 'true' }
        }).catch((error: { stdout?: string }) => ({ stdout: error.stdout ?? '' })));
    } finally {
        rmSync(folder, { recursive: true, force: true });
    }
    const parsed = JSON.parse(output.slice(output.indexOf('{'))) as {
        result?: { compileProblem?: string; exceptionMessage?: string; logs?: string };
        data?: { compileProblem?: string; exceptionMessage?: string; logs?: string };
    };
    // The run always ends in the rollback exception, so the CLI answers with its failure shape.
    const answer = parsed.data ?? parsed.result;
    const logs = answer?.logs ?? '';
    const line = logs.split('\n').find((row) => row.includes('|PWRESULT '));
    if (!line) {
        const reason = answer?.compileProblem || answer?.exceptionMessage || 'no result';
        throw new Error(`The rolled-back Apex failed: ${reason.slice(0, 300)}`);
    }
    return JSON.parse(line.slice(line.indexOf('|PWRESULT ') + '|PWRESULT '.length)) as T;
}

/**
 * Apex that makes Submitted applicants for the form inside the rolled-back run. They are saved
 * straight to the records: the public path would stop at the address limit long before 200, and
 * nothing made here is kept.
 */
function apexApplicants(count: number, prefix: string): string {
    return [
        `PW_Intake_Form__c form = [SELECT Id, PW_Program__c FROM PW_Intake_Form__c WHERE PW_Url_Slug__c = '${SLUG}'];`,
        'List<Contact> applicants = new List<Contact>();',
        `for (Integer i = 0; i < ${count}; i++) { applicants.add(new Contact(FirstName = 'Pat', LastName = '${prefix} ' + String.valueOf(i).leftPad(3, '0'), Email = '${prefix.toLowerCase()}' + i + '.${RUN}@example.org', PW_Volunteer_Status__c = 'Applicant')); }`,
        'Database.DMLOptions allowDuplicates = new Database.DMLOptions(); allowDuplicates.DuplicateRuleHeader.allowSave = true;',
        'Database.insert(applicants, allowDuplicates);',
        'List<PW_Application__c> apps = new List<PW_Application__c>();',
        "for (Contact c : applicants) { apps.add(new PW_Application__c(PW_Contact__c = c.Id, PW_Intake_Form__c = form.Id, PW_Program__c = form.PW_Program__c, PW_Status__c = 'Submitted', PW_Source__c = 'Portal', PW_Submitted_On__c = Datetime.now())); }",
        'insert apps;',
        'List<Id> appIds = new List<Id>();',
        'for (PW_Application__c a : apps) { appIds.add(a.Id); }'
    ].join('\n');
}

test.describe('INT-002 Intake service: applications', () => {
    test(
        'Take a public application; match or create the Contact; the answer is the same for known and unknown emails @card:INT-002',
        { tag: '@api' },
        async ({ guest, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public
            // Given the Background, and a Contact "Ava Reed" with Email "ava.reed@example.org" (made through
            // the public form), and nobody signed in to the portal
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            const avaEmail = email('ava.reed');
            const ava = await applicant(guest, admin, form, 'Ava Reed', avaEmail);

            // When the visitor posts twice, once for the known and once for an unknown email
            let started = Date.now();
            const known = await submit(guest, submission(form, 'Ava Reed', avaEmail));
            const knownMs = Date.now() - started;
            started = Date.now();
            const newEmail = email('new.person');
            const unknown = await submit(guest, submission(form, 'New Person', newEmail));
            const unknownMs = Date.now() - started;

            // Then both answers are HTTP 200 with the same SubmitResult, in about the same time
            expect(await expectAccepted(known)).toEqual(await expectAccepted(unknown));
            expect(Math.abs(knownMs - unknownMs), 'the two answers took about the same time').toBeLessThan(1500);

            // And Ava's application is linked to her Contact, and no second Ava Reed exists
            expect((await contactsWithEmail(admin, avaEmail)).map((row) => row.Id)).toEqual([ava.contactId]);
            const avas = await applicationsOf(admin, ava.contactId);
            expect(avas).toHaveLength(2);

            // And a new Contact with Volunteer Status Applicant is saved with its own Application
            const [newPerson] = await query<{ Id: string; PW_Volunteer_Status__c: string }>(
                admin,
                `SELECT Id, PW_Volunteer_Status__c FROM Contact WHERE Email = '${newEmail}'`
            );
            expect(newPerson?.PW_Volunteer_Status__c).toBe('Applicant');
            const theirs = await applicationsOf(admin, newPerson.Id);
            expect(theirs).toHaveLength(1);

            // And each Application has Status Submitted, Source Portal, the form, and 1 answer for WHY
            for (const application of [...avas, ...theirs]) {
                expect(application).toMatchObject({
                    PW_Status__c: 'Submitted',
                    PW_Source__c: 'Portal',
                    PW_Intake_Form__c: form.formId
                });
                const whyAnswers = (application.PW_Answers__r?.records ?? []).filter(
                    (row) => row.PW_Question_Text__c === WHY
                );
                expect(whyAnswers).toHaveLength(1);
            }
            // The Application Submitted event (PW_Application_Submitted__e) cannot be read back over
            // REST; PW_IntakeApplicationsSystemTest checks that it is published.
        }
    );

    test(
        'A public application matches by name and phone when the email is new @card:INT-002',
        { tag: '@api' },
        async ({ guest, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public
            // Given a Contact "Ben Ortiz" with an old email and a phone
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            const phone = newPhone();
            const ben = await applicant(guest, admin, form, 'Ben Ortiz', email('ben.old'), phone);

            // When the visitor posts for "Ben Ortiz" with a new email, the same phone, and every answer
            const newEmail = email('ben.new');
            await expectAccepted(await submit(guest, submission(form, 'Ben Ortiz', newEmail, { phone })));

            // Then the Application is linked to the existing Contact "Ben Ortiz"
            expect(await contactsWithEmail(admin, newEmail)).toEqual([]);
            expect(await applicationsOf(admin, ben.contactId)).toHaveLength(2);
        }
    );

    test('A mapped answer fills the Contact field @card:INT-002', { tag: '@api' }, async ({ guest, orgApi }) => {
        // Tags: @card:INT-002 @api @op:Intake.submitApplication @public
        const admin = orgApi;
        const form = await volunteerWithUs(admin);
        const cyEmail = email('cy.lane');
        // When the visitor posts for "Cy Lane" with "Your birthday" answered "2001-04-09"
        const sent = submission(form, 'Cy Lane', cyEmail);
        sent.answers.push({ questionId: form.birthday, value: '2001-04-09' });
        await expectAccepted(await submit(guest, sent));
        // Then the new Contact "Cy Lane" has Birthdate 2001-04-09
        const [cy] = await query<{ Birthdate: string }>(
            admin,
            `SELECT Birthdate FROM Contact WHERE Email = '${cyEmail}'`
        );
        expect(cy?.Birthdate).toBe('2001-04-09');
    });

    test(
        'Submit application is refused: Answer every question marked Required @card:INT-002',
        { tag: '@api' },
        async ({ guest, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public @negative
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            const deeEmail = email('dee.moss');
            // When the visitor posts for "Dee Moss" with no answer to "Why do you want to help?"
            const sent = submission(form, 'Dee Moss', deeEmail);
            sent.answers = sent.answers.filter((answer) => answer.questionId !== form.why);
            // Then the answer is HTTP 400 with label key "PW_Error_Int_Required_Answer"
            await expectRefused(await submit(guest, sent), 400, 'PW_Error_Int_Required_Answer');
            // And no Application and no Contact "Dee Moss" is saved
            expect(await contactsWithEmail(admin, deeEmail)).toEqual([]);
        }
    );

    test(
        'Submit application is refused for a closed form @card:INT-002',
        { tag: '@api' },
        async ({ guest, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public @negative
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            const deeEmail = email('dee.closed');
            // Given Intake Form "Volunteer With Us" has Active false
            await updateRecord(admin, 'PW_Intake_Form__c', form.formId, { PW_Active__c: false });
            try {
                // When the visitor posts for "Dee Moss" with form slug "volunteer-with-us"
                const response = await submit(guest, submission(form, 'Dee Moss', deeEmail));
                // Then the answer is HTTP 400 with label key "PW_Error_Int_Form_Closed"
                await expectRefused(response, 400, 'PW_Error_Int_Form_Closed');
            } finally {
                await updateRecord(admin, 'PW_Intake_Form__c', form.formId, { PW_Active__c: true });
            }
            // And no Application is saved
            expect(await contactsWithEmail(admin, deeEmail)).toEqual([]);
        }
    );

    test(
        'Submit application is refused when the fields are not valid @card:INT-002',
        { tag: '@api' },
        async ({ guest, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public @negative
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            const otherQuestion = await otherFormQuestion(admin);
            const cases: Array<[string, Submission]> = [
                ['email "not-an-email"', submission(form, 'Dee Moss', 'not-an-email')],
                ['a firstName 41 characters long', submission(form, `${'D'.repeat(41)} Moss`, email('dee.long'))],
                [
                    'an answer whose questionId belongs to another Intake Form',
                    submission(form, 'Dee Moss', email('dee.other'), {
                        answers: [
                            { questionId: form.why, value: 'I like to help' },
                            { questionId: otherQuestion, value: 'Hello' }
                        ]
                    })
                ],
                [
                    'an unknown field "isAdmin" in the body',
                    submission(form, 'Dee Moss', email('dee.admin'), { isAdmin: true })
                ]
            ];
            for (const [problem, sent] of cases) {
                // Then the answer is HTTP 400 with label key "PW_Error_Validation"
                await test.step(problem, async () => {
                    await expectRefused(await submit(guest, sent), 400, 'PW_Error_Validation');
                    // And no Application is saved
                    expect(await contactsWithEmail(admin, sent.email)).toEqual([]);
                });
            }
        }
    );

    test(
        'A filled honeypot or a too-fast form gets the normal answer but saves nothing @card:INT-002',
        { tag: '@api' },
        async ({ guest, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public
            // Given the Portwood Settings Fastest Human Form is 5 seconds (the shipped default)
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            const real = await expectAccepted(
                await submit(guest, submission(form, 'Real Person', email('real.person')))
            );
            // When the visitor posts once with the honeypot filled in and once with startedAt 1 second ago
            const honeypot = submission(form, 'Hon Ey', email('honey.pot'), { honeypot: 'http://spam.example' });
            const tooFast = submission(form, 'Too Fast', email('too.fast'), {
                startedAt: new Date(Date.now() - 1000).toISOString()
            });
            // Then both answers are HTTP 200 with the same SubmitResult a real applicant gets
            expect(await expectAccepted(await submit(guest, honeypot))).toEqual(real);
            expect(await expectAccepted(await submit(guest, tooFast))).toEqual(real);
            // And no Application and no Contact is saved
            expect(await contactsWithEmail(admin, honeypot.email)).toEqual([]);
            expect(await contactsWithEmail(admin, tooFast.email)).toEqual([]);
        }
    );

    test(
        'Too many applications from one email and address are refused @card:INT-002',
        { tag: '@api' },
        async ({ guest, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public @negative @security
            // Given Applications per Email per Day is 3 (the shipped default), and the visitor already
            // submitted 3 applications for one email today from the same address
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            const address = email('ava.limit');
            for (let i = 0; i < 3; i++) {
                await expectAccepted(await submit(guest, submission(form, 'Ava Limit', address)));
            }
            // When the visitor posts again for that email (with other capitals) from the same address
            const again = await submit(guest, submission(form, 'Ava Limit', address.toUpperCase()));
            // Then the answer is HTTP 429 with label key "PW_Error_Rate_Limited"
            await expectRefused(again, 429, 'PW_Error_Rate_Limited');
            // And no new Application is saved
            const [ava] = await contactsWithEmail(admin, address);
            expect(await applicationsOf(admin, ava.Id)).toHaveLength(3);
            // And a Rate Limit Bucket holds a digest, not the email or the IP. The buckets are system-only
            // records no profile can read, so they are looked up through PW_RateLimitSystem in a
            // rolled-back Apex run: by the digest of the email's key, and by the plain key.
            const buckets = await apexRolledBack<{ byDigest: number; count: number; byPlainKey: number }>(
                [
                    `String key = 'intake:email:${address}';`,
                    'List<PW_Rate_Limit_Bucket__c> hashed = PW_RateLimitSystem.lockBuckets(new Set<String>{ PW_Digest.sha256Hex(key) });',
                    "out.put('byDigest', hashed.size()); out.put('count', hashed.isEmpty() ? 0 : hashed[0].PW_Count__c);",
                    "out.put('byPlainKey', PW_RateLimitSystem.lockBuckets(new Set<String>{ key, '${address}' }).size());"
                ].join('\n')
            );
            expect(buckets.byDigest).toBe(1);
            expect(buckets.count).toBeGreaterThanOrEqual(3);
            expect(buckets.byPlainKey).toBe(0);
        }
    );

    test(
        'Submit application stays within budget with 200 Contacts and 100 answers @card:INT-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.submitApplication @public @bulk
            // Given 200 Contacts with similar names and phones, and the form with 100 Form Questions
            // (made and measured inside one rolled-back Apex run)
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            const used = await apexRolledBack<{
                soql: number;
                dml: number;
                cpu: number;
                heapKb: number;
                answers: number;
            }>(
                [
                    `Id formId = '${form.formId}';`,
                    'List<Contact> lookalikes = new List<Contact>();',
                    `for (Integer i = 0; i < 200; i++) { lookalikes.add(new Contact(FirstName = 'Cy' + i, LastName = 'Lane${RUN}', Phone = '555-01' + String.valueOf(i).leftPad(2, '0'))); }`,
                    'Database.DMLOptions allow = new Database.DMLOptions(); allow.DuplicateRuleHeader.allowSave = true;',
                    'Database.insert(lookalikes, allow);',
                    'List<PW_Form_Question__c> more = new List<PW_Form_Question__c>();',
                    "for (Integer i = 0; i < 97; i++) { more.add(new PW_Form_Question__c(PW_Intake_Form__c = formId, PW_Order__c = 100 + i, PW_Question_Text__c = 'Question ' + i, PW_Answer_Type__c = 'Long Text')); }",
                    'insert more;',
                    `PW_ApplicationSubmissionDto s = new PW_ApplicationSubmissionDto(); s.formSlug = '${SLUG}';`,
                    `s.firstName = 'Cy'; s.lastName = 'Lane${RUN}'; s.email = 'cy.budget.${RUN}@example.org'; s.phone = '555-0100';`,
                    's.startedAt = Datetime.now().addMinutes(-2); s.answers = new List<PW_AnswerInputDto>();',
                    'for (PW_Form_Question__c q : [SELECT Id, PW_Answer_Type__c FROM PW_Form_Question__c WHERE PW_Intake_Form__c = :formId ORDER BY PW_Order__c]) {',
                    '    PW_AnswerInputDto a = new PW_AnswerInputDto(); a.questionId = q.Id;',
                    "    a.value = q.PW_Answer_Type__c == 'Date' ? '2001-04-09' : (q.PW_Answer_Type__c == 'Multi-Select' ? 'Monday' : 'An answer of a few words');",
                    '    s.answers.add(a);',
                    '}',
                    'Integer soql = Limits.getQueries(); Integer dml = Limits.getDmlStatements(); Integer cpu = Limits.getCpuTime();',
                    // When the visitor posts to submitApplication with 100 answers
                    'new PW_IntakeApplicationsService().submitApplication(s);',
                    "out.put('soql', Limits.getQueries() - soql); out.put('dml', Limits.getDmlStatements() - dml);",
                    "out.put('cpu', Limits.getCpuTime() - cpu); out.put('heapKb', Limits.getHeapSize() / 1024);",
                    `out.put('answers', [SELECT COUNT() FROM PW_Application_Answer__c WHERE PW_Application__r.PW_Contact__r.Email = 'cy.budget.${RUN}@example.org']);`
                ].join('\n')
            );
            // Then the call uses at most 12 SOQL queries, 7 DML statements, 2000 ms of CPU, and 6000 KB of heap
            expect(used.answers).toBe(100);
            expect(used.soql, 'SOQL').toBeLessThanOrEqual(12);
            expect(used.dml, 'DML').toBeLessThanOrEqual(7);
            expect(used.cpu, 'CPU ms').toBeLessThanOrEqual(2000);
            expect(used.heapKb, 'heap KB').toBeLessThanOrEqual(6000);
        }
    );

    test(
        'Staff type in a paper application; same matching rules, but staff see the duplicates @card:INT-002',
        { tag: '@api' },
        async ({ guest, asPersona, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.submitPaperApplication
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            // Given a Contact "Ava Reed" with her email, and a Contact "Ava Reid" with a phone
            const avaEmail = email('ava.paper');
            const ava = await applicant(guest, admin, form, 'Ava Reed', avaEmail);
            const phone = newPhone();
            const reid = await applicant(guest, admin, form, 'Ava Reid', email('ava.reid'), phone);
            // When "Casey Coordinator" calls Intake.submitPaperApplication for "Ava Reed", her email, Reid's phone
            const casey = await asPersona('Casey Coordinator');
            const response = await staff(casey, 'submitPaperApplication', {
                submission: submission(form, 'Ava Reed', avaEmail, { phone })
            });
            const text = await response.text();
            expect(response.status(), text.slice(0, 300)).toBe(200);
            const detail = JSON.parse(text) as {
                summary: { applicationId: string; contactId: string; contactName: string; status: string };
                duplicates: Array<{ contactId: string; name: string; matchReason: string; score: number }>;
            };
            // Then it returns an ApplicationDetail whose summary contactName is "Ava Reed"
            expect(detail.summary.contactName).toBe('Ava Reed');
            expect(detail.summary.contactId).toBe(ava.contactId);
            // And the duplicates list names "Ava Reid" with a matchReason and a score
            const found = detail.duplicates.find((row) => row.contactId === reid.contactId);
            expect(found?.name).toBe('Ava Reid');
            expect(['email', 'phone', 'name']).toContain(found?.matchReason);
            expect(found?.score).toBeGreaterThan(0);
            // And the Application has Source "Console" and Status "Submitted"
            const [saved] = await query<ApplicationRow>(
                admin,
                `SELECT Id, PW_Status__c, PW_Source__c FROM PW_Application__c WHERE Id = '${detail.summary.applicationId}'`
            );
            expect(saved).toMatchObject({ PW_Status__c: 'Submitted', PW_Source__c: 'Console' });
        }
    );

    test(
        'A paper application is refused without required answers @card:INT-002',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.submitPaperApplication @negative
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            const casey = await asPersona('Casey Coordinator');
            const sent = submission(form, 'Dee Moss', email('dee.paper'));
            sent.answers = sent.answers.filter((answer) => answer.questionId !== form.why);
            // When "Casey Coordinator" calls Intake.submitPaperApplication with no answer to WHY
            // Then the call is refused with "PW_Error_Int_Required_Answer"
            await expectRefused(
                await staff(casey, 'submitPaperApplication', { submission: sent }),
                400,
                'PW_Error_Int_Required_Answer'
            );
            expect(await contactsWithEmail(admin, sent.email)).toEqual([]);
        }
    );

    test('Paper applications run in user mode @card:INT-002', { tag: '@api' }, async ({ asPersona, orgApi }) => {
        // Tags: @card:INT-002 @api @op:Intake.submitPaperApplication @negative @security
        const admin = orgApi;
        const form = await volunteerWithUs(admin);
        // Given a staff user "Una Unlisted" with no Portwood permission set
        const una = await asPersona('Una Unlisted');
        const sent = submission(form, 'Dee Moss', email('dee.una'));
        // When "Una Unlisted" calls Intake.submitPaperApplication with every required answer
        const response = await staff(una, 'submitPaperApplication', { submission: sent });
        // Then the call is refused
        expect(response.status(), (await response.text()).slice(0, 300)).toBeGreaterThanOrEqual(400);
        // And no Application is saved
        expect(await contactsWithEmail(admin, sent.email)).toEqual([]);
    });

    test(
        'List applications waiting for a decision @card:INT-002',
        { tag: '@api' },
        async ({ guest, asPersona, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.listReviewQueue
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            // Given Applications for the form: Ava Reed Submitted, Ben Ortiz In Review, Cy Lane Approved
            const ava = await applicant(guest, admin, form, 'Ava Reed', email('ava.queue'));
            // Submitted On is kept to the second; wait so Ava is plainly older than Ben.
            await new Promise((done) => setTimeout(done, 1500));
            const ben = await applicant(guest, admin, form, 'Ben Ortiz', email('ben.queue'));
            const cy = await applicant(guest, admin, form, 'Cy Lane', email('cy.queue'));
            await updateRecord(admin, 'PW_Application__c', ben.applicationId, { PW_Status__c: 'In Review' });
            await updateRecord(admin, 'PW_Application__c', cy.applicationId, { PW_Status__c: 'Approved' });
            // When "Casey Coordinator" calls Intake.listReviewQueue with statuses Submitted and In Review
            const casey = await asPersona('Casey Coordinator');
            const response = await staff(casey, 'listReviewQueue', {
                filter: { statuses: ['Submitted', 'In Review'], formId: form.formId }
            });
            const text = await response.text();
            expect(response.status(), text.slice(0, 300)).toBe(200);
            const rows = JSON.parse(text) as Array<{ applicationId: string; status: string; submittedOn: string }>;
            // Then it returns ApplicationSummaries for "Ava Reed" and "Ben Ortiz" only, oldest first
            const ids = rows.map((row) => row.applicationId);
            expect(ids).toContain(ava.applicationId);
            expect(ids).toContain(ben.applicationId);
            expect(ids).not.toContain(cy.applicationId);
            expect(ids.indexOf(ava.applicationId)).toBeLessThan(ids.indexOf(ben.applicationId));
            for (const row of rows) {
                expect(['Submitted', 'In Review']).toContain(row.status);
            }
            const times = rows.map((row) => Date.parse(row.submittedOn));
            expect(times).toEqual([...times].sort((a, b) => a - b));
        }
    );

    test(
        'Read one application with its answers and possible duplicate Contacts @card:INT-002',
        { tag: '@api' },
        async ({ guest, asPersona, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.getApplicationDetail
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            // Given a Contact "Ava Reid" with a phone, then an Application from "Ava Reed" with the same
            // phone (so Possible Duplicate is checked) and the answer "I like to help"
            const phone = newPhone();
            const reid = await applicant(guest, admin, form, 'Ava Reid', email('reid.detail'), phone);
            const ava = await applicant(guest, admin, form, 'Ava Reed', email('ava.detail'), phone);
            const [flag] = await query<{ PW_Possible_Duplicate__c: boolean }>(
                admin,
                `SELECT PW_Possible_Duplicate__c FROM PW_Application__c WHERE Id = '${ava.applicationId}'`
            );
            expect(flag.PW_Possible_Duplicate__c).toBe(true);
            // When "Casey Coordinator" calls Intake.getApplicationDetail with that Application's Id
            const casey = await asPersona('Casey Coordinator');
            const response = await staff(casey, 'getApplicationDetail', { applicationId: ava.applicationId });
            const text = await response.text();
            expect(response.status(), text.slice(0, 300)).toBe(200);
            const detail = JSON.parse(text) as {
                answers: Array<{ questionLabel: string; value: string | null }>;
                duplicates: Array<{ contactId: string; name: string }>;
            };
            // Then the answers come in Form Question order, the first "I like to help"
            expect(detail.answers[0]).toMatchObject({ questionLabel: WHY, value: 'I like to help' });
            expect(detail.answers.map((row) => row.questionLabel)).toEqual([WHY, DAYS]);
            // And the duplicates list names "Ava Reid"
            expect(detail.duplicates.find((row) => row.contactId === reid.contactId)?.name).toBe('Ava Reid');
        }
    );

    test(
        'Get application detail is refused for an Id that is not an application @card:INT-002',
        { tag: '@api' },
        async ({ asPersona, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.getApplicationDetail @negative
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            // When "Casey Coordinator" calls getApplicationDetail with the Id of a deleted Application
            // (made and deleted inside a rolled-back run, so its Id names nothing), and with an Id that
            // is not an application at all
            const gone = await apexRolledBack<{ deletedId: string }>(
                [
                    apexApplicants(1, 'Gone'),
                    'PW_Application__c doomed = new PW_Application__c(Id = appIds[0]);',
                    'delete doomed;',
                    "out.put('deletedId', doomed.Id);"
                ].join('\n')
            );
            const casey = await asPersona('Casey Coordinator');
            // Then the call is refused with "PW_Error_Not_Found"
            await expectRefused(
                await staff(casey, 'getApplicationDetail', { applicationId: gone.deletedId }),
                404,
                'PW_Error_Not_Found'
            );
            await expectRefused(
                await staff(casey, 'getApplicationDetail', { applicationId: form.formId }),
                404,
                'PW_Error_Not_Found'
            );
        }
    );

    test(
        'Approve, waitlist, or decline applications; approval queues the welcome email with a magic link @card:INT-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.decideApplications @security
            // Run as the org admin and rolled back, so no welcome email leaves the org.
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            const got = await apexRolledBack<{
                results: Array<{ success: boolean }>;
                statuses: string[];
                reviewedToday: boolean;
                reviewerIsCaller: boolean;
                contactStatuses: string[];
                progressPerPerson: number[];
                stepCount: number;
                welcomes: number;
                linksAfterHash: boolean;
                linksWithoutKeyInQuery: boolean;
            }>(
                [
                    // Given 3 Applications with Status "Submitted" for the form
                    apexApplicants(3, 'Approve'),
                    // And a Screening Plan "Food Bank Basics" for Program "Food Bank"
                    `PW_Screening_Plan__c plan = new PW_Screening_Plan__c(Name = 'Food Bank Basics', PW_Program__c = '${form.programId}', PW_Active__c = true);`,
                    'insert plan;',
                    "insert new PW_Screening_Step__c(Name = 'Orientation', PW_Screening_Plan__c = plan.Id, PW_Step_Type__c = 'Orientation', PW_Order__c = 1, PW_Required__c = true);",
                    // When decideApplications approves all 3 with "Welcome aboard."
                    'PW_ReviewDecisionDto d = new PW_ReviewDecisionDto(); d.applicationIds = appIds;',
                    "d.outcome = 'Approved'; d.note = 'Welcome aboard.';",
                    "out.put('results', new PW_IntakeApplicationsService().decideApplications(d));",
                    'List<String> statuses = new List<String>(); Boolean today = true; Boolean reviewer = true; Set<Id> people = new Set<Id>();',
                    'for (PW_Application__c a : [SELECT PW_Status__c, PW_Reviewer__c, PW_Reviewed_On__c, PW_Contact__c FROM PW_Application__c WHERE Id IN :appIds]) {',
                    '    statuses.add(a.PW_Status__c); people.add(a.PW_Contact__c);',
                    '    today = today && a.PW_Reviewed_On__c != null && a.PW_Reviewed_On__c.date() == Date.today();',
                    '    reviewer = reviewer && a.PW_Reviewer__c == UserInfo.getUserId();',
                    '}',
                    "out.put('statuses', statuses); out.put('reviewedToday', today); out.put('reviewerIsCaller', reviewer);",
                    'List<String> contactStatuses = new List<String>();',
                    'for (Contact c : [SELECT PW_Volunteer_Status__c FROM Contact WHERE Id IN :people]) { contactStatuses.add(c.PW_Volunteer_Status__c); }',
                    "out.put('contactStatuses', contactStatuses);",
                    'List<Integer> progress = new List<Integer>();',
                    'for (Id p : people) { progress.add([SELECT COUNT() FROM PW_Volunteer_Screening__c WHERE PW_Contact__c = :p]); }',
                    "out.put('progressPerPerson', progress); out.put('stepCount', 1);",
                    "List<PW_Message__c> welcomes = [SELECT PW_Body__c FROM PW_Message__c WHERE PW_Contact__c IN :people AND PW_Template_Name__c = 'PW_Application_Approved'];",
                    "out.put('welcomes', welcomes.size());",
                    'Boolean hash = !welcomes.isEmpty(); Boolean noQuery = true;',
                    "for (PW_Message__c m : welcomes) { String body = m.PW_Body__c == null ? '' : m.PW_Body__c; hash = hash && body.contains('#'); noQuery = noQuery && !body.containsIgnoreCase('?key='); }",
                    "out.put('linksAfterHash', hash); out.put('linksWithoutKeyInQuery', noQuery);"
                ].join('\n')
            );
            // Then 3 RecordResults, each with success true
            expect(got.results).toHaveLength(3);
            expect(got.results.every((row) => row.success)).toBe(true);
            // And each Application has Status "Approved", the caller as Reviewer, and Reviewed On today
            expect(got.statuses).toEqual(['Approved', 'Approved', 'Approved']);
            expect(got.reviewedToday).toBe(true);
            expect(got.reviewerIsCaller).toBe(true);
            // And each applicant has Screening Progress records for the plan's steps
            expect(got.progressPerPerson).toEqual([got.stepCount, got.stepCount, got.stepCount]);
            // And each applicant has Volunteer Status "Active"
            expect(got.contactStatuses).toEqual(['Active', 'Active', 'Active']);
            // And a welcome Message with template PW_Application_Approved is logged for each, with a
            // magic link from PortalIdentity.issueWelcomeLinks that carries its key after "#"
            expect(got.welcomes).toBe(3);
            expect(got.linksAfterHash).toBe(true);
            expect(got.linksWithoutKeyInQuery).toBe(true);
        }
    );

    test(
        'Waitlisting and declining save the outcome and the note @card:INT-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.decideApplications
            const admin = orgApi;
            await volunteerWithUs(admin);
            const got = await apexRolledBack<{ a1: string; a2: string; note: string; welcomes: number }>(
                [
                    // Given an Application "A1" and an Application "A2" with Status "Submitted"
                    apexApplicants(2, 'Decide'),
                    // When decideApplications waitlists A1 and declines A2 with a note
                    "PW_ReviewDecisionDto w = new PW_ReviewDecisionDto(); w.applicationIds = new List<Id>{ appIds[0] }; w.outcome = 'Waitlisted';",
                    'new PW_IntakeApplicationsService().decideApplications(w);',
                    "PW_ReviewDecisionDto n = new PW_ReviewDecisionDto(); n.applicationIds = new List<Id>{ appIds[1] }; n.outcome = 'Declined'; n.note = 'No openings this season';",
                    'new PW_IntakeApplicationsService().decideApplications(n);',
                    'Map<Id, PW_Application__c> byId = new Map<Id, PW_Application__c>([SELECT PW_Status__c, PW_Decision_Note__c, PW_Contact__c FROM PW_Application__c WHERE Id IN :appIds]);',
                    "out.put('a1', byId.get(appIds[0]).PW_Status__c); out.put('a2', byId.get(appIds[1]).PW_Status__c); out.put('note', byId.get(appIds[1]).PW_Decision_Note__c);",
                    'Set<Id> people = new Set<Id>{ byId.get(appIds[0]).PW_Contact__c, byId.get(appIds[1]).PW_Contact__c };',
                    "out.put('welcomes', [SELECT COUNT() FROM PW_Message__c WHERE PW_Contact__c IN :people AND PW_Template_Name__c = 'PW_Application_Approved']);"
                ].join('\n')
            );
            // Then A1 is Waitlisted, A2 Declined with its note, and no welcome Message is logged
            expect(got).toEqual({ a1: 'Waitlisted', a2: 'Declined', note: 'No openings this season', welcomes: 0 });
        }
    );

    test(
        'Decide applications is refused when a decline has no reason @card:INT-002',
        { tag: '@api' },
        async ({ guest, asPersona, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.decideApplications @negative
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            // Given an Application from "Ava Reed" with Status "Submitted"
            const ava = await applicant(guest, admin, form, 'Ava Reed', email('ava.decline'));
            // When "Casey Coordinator" declines it with no note
            const casey = await asPersona('Casey Coordinator');
            const response = await staff(casey, 'decideApplications', {
                decision: { applicationIds: [ava.applicationId], outcome: 'Declined', note: null }
            });
            // Then the call is refused with "PW_Error_Int_Needs_Reason"
            await expectRefused(response, 400, 'PW_Error_Int_Needs_Reason');
            // And the Application still has Status "Submitted"
            const [after] = await applicationsOf(admin, ava.contactId);
            expect(after.PW_Status__c).toBe('Submitted');
        }
    );

    test(
        'Decide applications is refused: Someone already decided this application @card:INT-002',
        { tag: '@api' },
        async ({ orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.decideApplications @negative
            // Rolled back, because declining A2 sends its decline email.
            const admin = orgApi;
            await volunteerWithUs(admin);
            const got = await apexRolledBack<{
                results: Array<{ recordId: string; success: boolean; errorKey: string | null }>;
                a1: string;
            }>(
                [
                    // Given an Application "A1" with Status "Approved" and an Application "A2" with Status "Submitted"
                    apexApplicants(2, 'Again'),
                    "update new PW_Application__c(Id = appIds[0], PW_Status__c = 'Approved');",
                    // When decideApplications declines A1 and A2
                    "PW_ReviewDecisionDto d = new PW_ReviewDecisionDto(); d.applicationIds = appIds; d.outcome = 'Declined'; d.note = 'No openings this season';",
                    "out.put('results', new PW_IntakeApplicationsService().decideApplications(d));",
                    "out.put('a1', [SELECT PW_Status__c FROM PW_Application__c WHERE Id = :appIds[0]].PW_Status__c);"
                ].join('\n')
            );
            // Then A1's result has success false and errorKey "PW_Error_Int_Already_Decided", A2's success true
            expect(got.results[0]).toMatchObject({ success: false, errorKey: 'PW_Error_Int_Already_Decided' });
            expect(got.results[1]).toMatchObject({ success: true });
            // And Application "A1" still has Status "Approved"
            expect(got.a1).toBe('Approved');
        }
    );

    test(
        'Deciding more than 200 applications at once is refused @card:INT-002',
        { tag: '@api' },
        async ({ guest, asPersona, orgApi }) => {
            // Tags: @card:INT-002 @api @op:Intake.decideApplications @negative
            const admin = orgApi;
            const form = await volunteerWithUs(admin);
            // Given 201 Applications with Status "Submitted": the sample data's, topped up through the form
            const ava = await applicant(guest, admin, form, 'Ava Reed', email('ava.toomany'));
            const others = await query<{ Id: string }>(
                admin,
                `SELECT Id FROM PW_Application__c WHERE Id != '${ava.applicationId}' ORDER BY CreatedDate DESC LIMIT 200`
            );
            const ids = [ava.applicationId, ...others.map((row) => row.Id)];
            // Fewer than 200 others in the org: repeat Ids to reach 201, which the size rule counts the same.
            while (ids.length < 201) {
                ids.push(ids[ids.length % Math.max(1, others.length + 1)]);
            }
            // When "Casey Coordinator" calls decideApplications for all 201 with outcome "Approved"
            const casey = await asPersona('Casey Coordinator');
            const response = await staff(casey, 'decideApplications', {
                decision: { applicationIds: ids, outcome: 'Approved', note: null }
            });
            // Then the call is refused with "PW_Error_Too_Many"
            await expectRefused(response, 400, 'PW_Error_Too_Many');
            // And no Application changes
            const [after] = await applicationsOf(admin, ava.contactId);
            expect(after.PW_Status__c).toBe('Submitted');
        }
    );

    test('Approve 200 applications in one call @card:INT-002', { tag: '@api' }, async ({ orgApi }) => {
        // Tags: @card:INT-002 @api @op:Intake.decideApplications @bulk
        // Rolled back: 200 welcome emails would be far past the scratch org's 15 a day.
        const admin = orgApi;
        await volunteerWithUs(admin);
        const used = await apexRolledBack<{ soql: number; dml: number; cpu: number; ok: number; welcomes: number }>(
            [
                // Given 200 Applications with Status "Submitted"
                apexApplicants(200, 'Bulk'),
                "PW_ReviewDecisionDto d = new PW_ReviewDecisionDto(); d.applicationIds = appIds; d.outcome = 'Approved'; d.note = 'Welcome aboard.';",
                'Integer soql = Limits.getQueries(); Integer dml = Limits.getDmlStatements(); Integer cpu = Limits.getCpuTime();',
                // When decideApplications approves all 200
                'List<PW_RecordResultDto> results = new PW_IntakeApplicationsService().decideApplications(d);',
                "out.put('soql', Limits.getQueries() - soql); out.put('dml', Limits.getDmlStatements() - dml); out.put('cpu', Limits.getCpuTime() - cpu);",
                'Integer ok = 0; for (PW_RecordResultDto r : results) { if (r.success == true) { ok++; } }',
                "out.put('ok', ok);",
                "out.put('welcomes', [SELECT COUNT() FROM PW_Message__c WHERE PW_Related_Record_Id__c IN :appIds AND PW_Template_Name__c = 'PW_Application_Approved']);"
            ].join('\n')
        );
        expect(used.ok).toBe(200);
        // Then the call uses at most 6 SOQL queries, 3 DML statements, and 3000 ms of CPU
        expect(used.soql, 'SOQL').toBeLessThanOrEqual(6);
        expect(used.dml, 'DML').toBeLessThanOrEqual(3);
        expect(used.cpu, 'CPU ms').toBeLessThanOrEqual(3000);
        // And 200 welcome Messages are logged
        expect(used.welcomes).toBe(200);
    });

    test(
        'A question can map only to the Contact fields Portwood fills @card:INT-002',
        { tag: '@api' },
        async ({ asPersona }) => {
            // Tags: @card:INT-002 @api @negative @security
            // Given the form "Volunteer With Us", on its own form so the shared one keeps its three questions
            const andy = (await asPersona('Adrian Admin')).api;
            await volunteerWithUs(andy);
            const formId = await created(andy, 'PW_Intake_Form__c', {
                Name: `Volunteer With Us ${RUN}`,
                PW_Purpose__c: 'Volunteer Application',
                PW_Url_Slug__c: `volunteer-with-us-${RUN}`,
                PW_Active__c: false
            });
            const question = (field: string): Record<string, unknown> => ({
                PW_Intake_Form__c: formId,
                PW_Order__c: 1,
                PW_Question_Text__c: 'Your number',
                PW_Answer_Type__c: 'Phone',
                PW_Maps_To_Field__c: field
            });
            // When "Andy Admin" saves a Form Question straight to the record with Maps To Contact Field "OwnerId"
            const refused = await createRecord(andy, 'PW_Form_Question__c', question('OwnerId'));
            // Then the save is refused with INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST
            expect(refused.status()).toBe(400);
            expect(((await refused.json()) as Array<{ errorCode: string }>)[0].errorCode).toBe(
                'INVALID_OR_NULL_FOR_RESTRICTED_PICKLIST'
            );
            // And the form has no Form Questions
            const count = async (): Promise<number> =>
                (await query(andy, `SELECT Id FROM PW_Form_Question__c WHERE PW_Intake_Form__c = '${formId}'`)).length;
            expect(await count()).toBe(0);
            // When he saves one with Maps To Contact Field "MobilePhone", then the Form Question is saved
            await created(andy, 'PW_Form_Question__c', question('MobilePhone'));
            expect(await count()).toBe(1);
        }
    );
});
