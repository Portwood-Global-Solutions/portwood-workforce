// Helpers for the A41 intake regression scripts (INT-011 to INT-016): the public Apply page's calls,
// made as the site guest through the portal site, and the admin's setup and checks.
//
// - The runner's admin makes each test's form, program, and people with the REST API, under names
//   unique to the run, so a script can run again in the same org.
// - The site guest's calls go to <site>/sf/api/services/apexrest/portwood/v1/intake/<operation> with
//   no session, as the Apply page sends them.
// - Public Forms per Hour (One Address) counts every guest submission from this network. Before a
//   test that sends several, resetNetworkLimit deletes only this network's intake bucket, found the
//   way PW_SourceNetwork finds it, so one run never starves the next.
// No helper prints a session, a key, or an address.

import type { APIResponse } from '@playwright/test';
import { randomBytes } from 'node:crypto';
import { expect } from '../../lib/fixtures.ts';
import type { OrgApi } from '../../../journeys/lib/org-auth.ts';

export interface QuestionSpec {
    text: string;
    type: 'Long Text' | 'Text' | 'Date' | 'File' | 'Multi-Select' | 'Phone';
    required: boolean;
}

export interface FormView {
    formId: string;
    slug: string;
    formStamp: string | null;
    questions: { questionId: string; label: string; questionType: string; required: boolean }[];
}

export interface Answer {
    questionId: string;
    value: string | null;
    file?: { fileName: string; fileBase64: string } | null;
}

export interface Person {
    firstName: string;
    lastName: string;
    email: string;
    phone?: string | null;
}

export interface ApplicationRow {
    Id: string;
    Name: string;
    PW_Contact__c: string;
    PW_Status__c: string;
    PW_Possible_Duplicate__c: boolean;
    PW_Matched_Existing__c: boolean;
}

/** A short value unique to this run, for names, slugs, and emails. */
export function runId(): string {
    return `${Date.now().toString(36)}${randomBytes(2).toString('hex')}`;
}

export async function query<T>(api: OrgApi, soql: string): Promise<T[]> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/query`, { params: { q: soql } });
    const text = await response.text();
    expect(response.status(), `query answered: ${text.slice(0, 300)}`).toBe(200);
    return (JSON.parse(text) as { records: T[] }).records;
}

/** Runs Apex as the runner's admin through the Tooling API; an Apex exception fails the test. */
export async function runApex(api: OrgApi, body: string): Promise<void> {
    const response = await api.request.get(`/services/data/v${api.apiVersion}/tooling/executeAnonymous`, {
        params: { anonymousBody: body }
    });
    expect(response.status(), 'The Apex runs').toBe(200);
    const result = (await response.json()) as { success: boolean; compileProblem?: string; exceptionMessage?: string };
    expect(result.compileProblem ?? result.exceptionMessage ?? '', 'No Apex error').toBe('');
    expect(result.success).toBe(true);
}

/** Saves one record as the admin and answers its Id. */
export async function insert(api: OrgApi, sobject: string, fields: Record<string, unknown>): Promise<string> {
    const response = await api.request.post(`/services/data/v${api.apiVersion}/sobjects/${sobject}`, { data: fields });
    const text = await response.text();
    expect(response.status(), `${sobject} saved: ${text.slice(0, 300)}`).toBe(201);
    return (JSON.parse(text) as { id: string }).id;
}

/** Saves up to 200 records of one type at a time as the admin, all or none, and answers their Ids. */
export async function insertMany(api: OrgApi, sobject: string, rows: Record<string, unknown>[]): Promise<string[]> {
    const ids: string[] = [];
    for (let start = 0; start < rows.length; start += 200) {
        const response = await api.request.post(`/services/data/v${api.apiVersion}/composite/sobjects`, {
            data: {
                allOrNone: true,
                records: rows.slice(start, start + 200).map((row) => ({ attributes: { type: sobject }, ...row }))
            }
        });
        const text = await response.text();
        expect(response.status(), `${sobject} rows saved: ${text.slice(0, 300)}`).toBe(200);
        const results = JSON.parse(text) as { id: string; success: boolean }[];
        expect(results.every((result) => result.success)).toBe(true);
        ids.push(...results.map((result) => result.id));
    }
    return ids;
}

/** Deletes records as the admin, 200 at a time. */
export async function deleteMany(api: OrgApi, ids: string[]): Promise<void> {
    for (let start = 0; start < ids.length; start += 200) {
        const response = await api.request.delete(`/services/data/v${api.apiVersion}/composite/sobjects`, {
            params: { ids: ids.slice(start, start + 200).join(','), allOrNone: 'false' }
        });
        expect(response.status(), 'Records deleted').toBe(200);
    }
}

/** The portal site's address, such as https://<domain>/volunteer, from the org's DomainSite. */
export async function portalSite(api: OrgApi): Promise<string> {
    const [row] = await query<{ Domain: { Domain: string }; PathPrefix: string }>(
        api,
        "SELECT Domain.Domain, PathPrefix FROM DomainSite WHERE Site.Name LIKE 'PW_Volunteer_Portal%' " +
            "AND PathPrefix != null AND (NOT PathPrefix LIKE '%vforcesite') LIMIT 1"
    );
    expect(row, 'The portal site is published').toBeTruthy();
    return `https://${row.Domain.Domain}${row.PathPrefix}`;
}

/** Calls an Intake operation as the site guest, with no session. */
export function guestCall(api: OrgApi, site: string, operation: string, body: object): Promise<APIResponse> {
    return api.anonymous.post(`${site}/sf/api/services/apexrest/portwood/v1/intake/${operation}`, { data: body });
}

/** Makes a program and a form with these questions, active or closed, as the admin. */
export async function makeForm(
    api: OrgApi,
    options: { name: string; slug: string; questions: QuestionSpec[]; active?: boolean; autoApprove?: boolean }
): Promise<{ formId: string; programId: string }> {
    const programId = await insert(api, 'PW_Program__c', { Name: `${options.name} program`, PW_Status__c: 'Active' });
    const formId = await insert(api, 'PW_Intake_Form__c', {
        Name: options.name,
        PW_Url_Slug__c: options.slug,
        PW_Program__c: programId,
        PW_Purpose__c: 'Volunteer Application',
        PW_Auto_Approve__c: options.autoApprove ?? false,
        PW_Active__c: false
    });
    await insertMany(
        api,
        'PW_Form_Question__c',
        options.questions.map((question, index) => ({
            PW_Intake_Form__c: formId,
            PW_Order__c: index + 1,
            PW_Question_Text__c: question.text,
            PW_Answer_Type__c: question.type,
            PW_Required__c: question.required
        }))
    );
    if (options.active ?? true) {
        const response = await api.request.patch(
            `/services/data/v${api.apiVersion}/sobjects/PW_Intake_Form__c/${formId}`,
            {
                data: { PW_Active__c: true }
            }
        );
        expect(response.status(), 'Form opened').toBe(204);
    }
    return { formId, programId };
}

/** A field of the Default Portwood Settings record, which these scripts read but never change. */
export async function setting(api: OrgApi, field: string): Promise<unknown> {
    const [row] = await query<Record<string, unknown>>(
        api,
        `SELECT ${field} FROM PW_Settings__mdt WHERE DeveloperName = 'Default'`
    );
    expect(row, 'The Default Portwood Settings record exists').toBeTruthy();
    return row[field];
}

/** The form as the Apply page reads it, with its formStamp. */
export async function readForm(api: OrgApi, site: string, slug: string): Promise<FormView> {
    const response = await guestCall(api, site, 'getPublicForm', { slug });
    const text = await response.text();
    expect(response.status(), `getPublicForm answered: ${text.slice(0, 200)}`).toBe(200);
    return JSON.parse(text) as FormView;
}

/** A filled-in form: every required question answered with text, unless answers are given. */
export function submissionFor(form: FormView, person: Person, answers?: Answer[]): Record<string, unknown> {
    return {
        formSlug: form.slug,
        firstName: person.firstName,
        lastName: person.lastName,
        email: person.email,
        phone: person.phone ?? null,
        answers:
            answers ??
            form.questions
                .filter((question) => question.required)
                .map((question) => ({ questionId: question.questionId, value: 'I like to help' })),
        honeypot: null,
        startedAt: new Date(Date.now() - 120_000).toISOString(),
        formStamp: form.formStamp
    };
}

/** Sends a filled-in form as the site guest. */
export function send(api: OrgApi, site: string, submission: Record<string, unknown>): Promise<APIResponse> {
    return guestCall(api, site, 'submitApplication', { submission });
}

/** Sends and expects the usual thank-you. */
export async function sendExpectingThanks(
    api: OrgApi,
    site: string,
    submission: Record<string, unknown>
): Promise<void> {
    const response = await send(api, site, submission);
    const text = await response.text();
    expect(response.status(), `submitApplication answered: ${text.slice(0, 200)}`).toBe(200);
    expect(JSON.parse(text)).toEqual({ accepted: true, messageKey: 'apply.received' });
}

/** Sends and answers the label key of the refusal (with its HTTP status). */
export async function sendExpectingRefusal(
    api: OrgApi,
    site: string,
    submission: Record<string, unknown>
): Promise<{ status: number; labelKey: string }> {
    const response = await send(api, site, submission);
    const body = (await response.json()) as { labelKey?: string };
    return { status: response.status(), labelKey: body.labelKey ?? '' };
}

/** The applications whose person has this email, oldest first. */
export function applicationsFor(api: OrgApi, email: string): Promise<ApplicationRow[]> {
    return query<ApplicationRow>(
        api,
        'SELECT Id, Name, PW_Contact__c, PW_Status__c, PW_Possible_Duplicate__c, PW_Matched_Existing__c ' +
            `FROM PW_Application__c WHERE PW_Contact__r.Email = '${email}' ORDER BY CreatedDate, Name`
    );
}

/** How many Contacts have this email. */
export async function contactsWithEmail(api: OrgApi, email: string): Promise<number> {
    return (await query<{ Id: string }>(api, `SELECT Id FROM Contact WHERE Email = '${email}'`)).length;
}

/**
 * Deletes this network's Public Forms per Hour bucket, found as PW_SourceNetwork finds it from the
 * admin's own source address (the runner sends both the admin's and the guest's calls), through
 * PW_RateLimitSystem.readBuckets.
 */
export function resetNetworkLimit(api: OrgApi): Promise<void> {
    return runApex(
        api,
        [
            "String ip = (String) Auth.SessionManagement.getCurrentSession().get('SourceIp');",
            "String digest = PW_Digest.sha256Hex('intake:address:' + PW_SourceNetwork.subject(ip));",
            // The digest field is Apex-only and anonymous Apex may not use SYSTEM_MODE, so the bucket
            // is found through the rate limiter's own system class.
            'delete PW_RateLimitSystem.readBuckets(new Set<String>{ digest });'
        ].join('\n')
    );
}

/** Waits this many milliseconds. */
export function pause(ms: number): Promise<void> {
    return new Promise((resolve) => setTimeout(resolve, ms));
}

let fastestHumanForm: number | undefined;

/** Waits until a person could have filled in the form since its stamp: Fastest Human Form plus a second. */
export async function waitLikeAPerson(api: OrgApi): Promise<void> {
    fastestHumanForm ??= Number(await setting(api, 'PW_Form_Min_Seconds__c'));
    await pause((fastestHumanForm + 1) * 1_000);
}

/** Polls until check answers true, or fails after the time given. */
export async function eventually(what: string, check: () => Promise<boolean>, timeoutMs = 90_000): Promise<void> {
    const until = Date.now() + timeoutMs;
    while (!(await check())) {
        expect(Date.now() < until, `${what} within ${timeoutMs / 1000} seconds`).toBe(true);
        await pause(3_000);
    }
}

/** When the run started, for the lost-application check. */
export const RUN_STARTED = new Date();

/**
 * Fails when the intake service logged any public application it could not save since the run
 * started. The guest still gets the usual thank-you for those (the contract's RT-30 rule), so the
 * error log is the only place a lost application shows.
 */
export async function expectNoLostApplications(api: OrgApi): Promise<void> {
    const since = RUN_STARTED.toISOString().replace(/\.\d+Z$/, 'Z');
    // A58: the entry's Source is PW_IntakeApplicationsService.submitApplication (the plain class name
    // before A58), its Context ID the form, and its message only the step and the failure's type.
    const lost = await query<{ PW_Message__c: string; PW_Context_Id__c: string }>(
        api,
        'SELECT PW_Message__c, PW_Context_Id__c FROM PW_Error_Log__c ' +
            "WHERE PW_Source__c IN ('PW_IntakeApplicationsService.submitApplication', 'PW_IntakeApplicationsService') " +
            `AND CreatedDate >= ${since}`
    );
    expect(
        lost.map((entry) => `${entry.PW_Context_Id__c ?? ''} ${entry.PW_Message__c}`),
        'No public application was lost'
    ).toEqual([]);
}
